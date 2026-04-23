import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../shared/config/supabase_config.dart';
import '../../../shared/services/database_service.dart';
import '../../../shared/services/gemini_proxy_service.dart';
import '../../../shared/services/tenant_service.dart';
import '../models/document_intelligence_models.dart';

class DocumentIntelligenceService {
  DocumentIntelligenceService({
    DatabaseService? databaseService,
    TenantService? tenantService,
    GeminiProxyService? geminiProxyService,
    SupabaseClient? client,
  })  : _databaseService = databaseService ?? DatabaseService(),
        _tenantService = tenantService ?? TenantService(),
        _geminiProxyService = geminiProxyService ?? GeminiProxyService(),
        _client = client ?? Supabase.instance.client;

  static const String geminiModel = 'gemini-3.1-flash-lite-preview';
  static const String storageBucket = 'document-intelligence';

  final DatabaseService _databaseService;
  final TenantService _tenantService;
  final GeminiProxyService _geminiProxyService;
  final SupabaseClient _client;

  Future<List<DocumentIngestion>> listIngestions({int limit = 25}) async {
    try {
      final rows = await _databaseService.select(
        'document_ingestions',
        orderBy: 'created_at',
        descending: true,
        limit: limit,
      );

      return rows.map(DocumentIngestion.fromJson).toList(growable: false);
    } on PostgrestException catch (error) {
      throw StateError(_friendlySchemaError(error));
    }
  }

  Future<DocumentIngestion?> getIngestionById(String id) async {
    try {
      final row = await _databaseService.selectById('document_ingestions', id);
      if (row == null) return null;
      return DocumentIngestion.fromJson(row);
    } on PostgrestException catch (error) {
      throw StateError(_friendlySchemaError(error));
    }
  }

  Future<List<SupplierDocumentConfig>> listSupplierConfigs({
    String? supplierId,
  }) async {
    final rows = await _databaseService.select(
      'supplier_document_configs',
      where: supplierId != null ? 'supplier_id=$supplierId' : null,
      orderBy: 'updated_at',
      descending: true,
    );

    return rows.map(SupplierDocumentConfig.fromJson).toList(growable: false);
  }

  Future<SupplierDocumentConfig?> getActiveSupplierConfig({
    required String supplierId,
    required SupplierDocumentMethod method,
  }) async {
    final rows = await _databaseService.select(
      'supplier_document_configs',
      where: 'supplier_id=$supplierId',
      orderBy: 'updated_at',
      descending: true,
    );

    for (final row in rows) {
      if (row['method'] == method.name && row['is_active'] != false) {
        return SupplierDocumentConfig.fromJson(row);
      }
    }
    return null;
  }

  Future<SupplierDocumentConfig> saveSupplierConfig({
    String? id,
    required String supplierId,
    required SupplierDocumentMethod method,
    required DocumentTemplateConfig template,
    bool isActive = true,
  }) async {
    final payload = {
      'supplier_id': supplierId,
      'method': method.name,
      'is_active': isActive,
      'config_json': template.toJson(),
    };

    try {
      if (id != null && id.isNotEmpty) {
        final row = await _databaseService.update(
          'supplier_document_configs',
          id,
          payload,
        );
        return SupplierDocumentConfig.fromJson(row);
      }

      final existing = await getActiveSupplierConfig(
        supplierId: supplierId,
        method: method,
      );
      if (existing != null) {
        final row = await _databaseService.update(
          'supplier_document_configs',
          existing.id,
          payload,
        );
        return SupplierDocumentConfig.fromJson(row);
      }

      final row = await _databaseService.insert(
        'supplier_document_configs',
        payload,
      );
      return SupplierDocumentConfig.fromJson(row);
    } on PostgrestException catch (error) {
      throw StateError(_friendlySchemaError(error));
    }
  }

  Future<void> deleteSupplierConfig(String id) async {
    try {
      await _databaseService.delete('supplier_document_configs', id);
    } on PostgrestException catch (error) {
      throw StateError(_friendlySchemaError(error));
    }
  }

  Future<DocumentIntelligenceWorkspaceSummary> getWorkspaceSummary() async {
    final results = await Future.wait([
      _databaseService.select('suppliers', fetchAll: true),
      _databaseService.select('products', fetchAll: true),
      _databaseService.select('supplier_document_configs', fetchAll: true),
      _databaseService.select('document_ingestions', fetchAll: true),
      _databaseService.select('document_line_matches', fetchAll: true),
    ]);

    final lineMatches = results[4];
    final unmatchedLineCount = lineMatches
        .where(
          (row) =>
              (row['resolution_status'] as String?)?.toLowerCase() ==
              'unmatched',
        )
        .length;

    return DocumentIntelligenceWorkspaceSummary(
      supplierCount: results[0].length,
      productCount: results[1].length,
      configCount: results[2].length,
      ingestionCount: results[3].length,
      lineMatchCount: lineMatches.length,
      unmatchedLineCount: unmatchedLineCount,
    );
  }

  Future<List<DocumentIntelligenceSupplierOverview>> listSupplierOverviews({
    int limit = 50,
  }) async {
    final suppliers = await _databaseService.select(
      'suppliers',
      orderBy: 'name',
      limit: limit,
    );
    final configs = await listSupplierConfigs();

    final methodsBySupplier = <String, List<SupplierDocumentMethod>>{};
    for (final config in configs) {
      methodsBySupplier.putIfAbsent(
          config.supplierId, () => <SupplierDocumentMethod>[]);
      methodsBySupplier[config.supplierId]!.add(config.method);
    }

    return suppliers.map((row) {
      final id = row['id'] as String;
      final methods = methodsBySupplier[id] ?? const <SupplierDocumentMethod>[];
      return DocumentIntelligenceSupplierOverview(
        id: id,
        name: (row['name'] as String?) ?? 'Proveedor sin nombre',
        rut: row['rut'] as String?,
        configuredMethods: methods,
        configCount: methods.length,
      );
    }).toList(growable: false);
  }

  Future<List<DocumentLineMatch>> listLineMatches({int limit = 50}) async {
    final rows = await _databaseService.select(
      'document_line_matches',
      orderBy: 'updated_at',
      descending: true,
      limit: limit,
    );

    return rows.map(DocumentLineMatch.fromJson).toList(growable: false);
  }

  Future<DocumentIngestion> createAndAnalyzeDocument({
    required Uint8List bytes,
    required String filename,
    required String mimeType,
    String? supplierId,
    String? supplierName,
  }) async {
    try {
      final sourceType = _resolveSourceType(filename, mimeType);
      final method = _methodForSourceType(sourceType);
      final supplierConfig = supplierId == null
          ? null
          : await getActiveSupplierConfig(
              supplierId: supplierId,
              method: method,
            );
      final template = supplierConfig == null
          ? null
          : DocumentTemplateConfig.fromJson(supplierConfig.configJson);

      final draftRow = await _databaseService.insert('document_ingestions', {
        'source_type': sourceType.name,
        'status': DocumentIngestionStatus.draft.name,
        'supplier_id': supplierId,
        'supplier_name': supplierName,
        'source_filename': filename,
        'source_mime_type': mimeType,
        'analysis_model': geminiModel,
      });

      final ingestionId = draftRow['id'] as String;

      String? storagePath;
      try {
        storagePath = await _uploadSourceFile(
          ingestionId: ingestionId,
          filename: filename,
          mimeType: mimeType,
          bytes: bytes,
        );

        await _databaseService.update('document_ingestions', ingestionId, {
          'status': DocumentIngestionStatus.uploaded.name,
          'storage_path': storagePath,
        });

        await _databaseService.insert('document_ingestion_files', {
          'ingestion_id': ingestionId,
          'file_role': 'source',
          'filename': filename,
          'mime_type': mimeType,
          'storage_path': storagePath,
          'size_bytes': bytes.length,
        });
      } catch (error) {
        debugPrint(
          '⚠️ [DocumentIntelligence] Failed to upload source file: $error',
        );
      }

      try {
        final analysis = await _analyzeWithGemini(
          bytes: bytes,
          filename: filename,
          mimeType: mimeType,
          sourceType: sourceType,
          template: template,
        );

        final normalized = _applyTemplateToAnalysis(analysis, template);
        final header = _coerceMap(normalized['header']);
        final lines = _coerceListOfMaps(normalized['lines']);
        final supplierNameFromAnalysis =
            _cleanText(header['supplier_name']) ?? supplierName;
        final supplierRut = _cleanText(header['supplier_rut']);
        final documentNumber = _cleanText(header['document_number']);
        final documentDate = _normalizeDate(header['document_date']);
        final documentTotal = _normalizeDouble(header['document_total']);
        final currency = _cleanText(header['currency']) ?? 'CLP';

        final updatedRow = await _databaseService.update(
          'document_ingestions',
          ingestionId,
          {
            'status': DocumentIngestionStatus.analyzed.name,
            'supplier_name': supplierNameFromAnalysis,
            'supplier_rut': supplierRut,
            'document_number': documentNumber,
            'document_date': documentDate,
            'document_total': documentTotal,
            'currency': currency,
            'line_count': lines.length,
            'storage_path': storagePath,
            'raw_payload': analysis['raw_payload'] ?? const <String, dynamic>{},
            'normalized_payload': normalized,
            'raw_text': analysis['raw_text'],
            'analysis_model': geminiModel,
            'error_message': null,
          },
        );

        await _replaceLineMatches(
          ingestionId: ingestionId,
          lines: lines,
          matchingColumn: template?.matchingColumn,
        );

        return DocumentIngestion.fromJson(updatedRow);
      } catch (error) {
        final failedRow = await _databaseService.update(
          'document_ingestions',
          ingestionId,
          {
            'status': DocumentIngestionStatus.failed.name,
            'error_message': error.toString(),
            'storage_path': storagePath,
          },
        );
        return DocumentIngestion.fromJson(failedRow);
      }
    } on PostgrestException catch (error) {
      throw StateError(_friendlySchemaError(error));
    }
  }

  Future<String> _uploadSourceFile({
    required String ingestionId,
    required String filename,
    required String mimeType,
    required Uint8List bytes,
  }) async {
    final tenantId = await _tenantService.getTenantId();
    final objectPath =
        '${tenantId ?? 'unknown-tenant'}/$ingestionId/source/${_sanitizeFileName(filename)}';

    await _client.storage.from(storageBucket).uploadBinary(
          objectPath,
          bytes,
          fileOptions: FileOptions(
            contentType: mimeType,
            upsert: true,
          ),
        );

    return objectPath;
  }

  Future<Map<String, dynamic>> _analyzeWithGemini({
    required Uint8List bytes,
    required String filename,
    required String mimeType,
    required DocumentIngestionSourceType sourceType,
    DocumentTemplateConfig? template,
  }) async {
    final prompt = _buildAnalysisPrompt(sourceType, template);
    final parts = <Map<String, dynamic>>[
      {'text': prompt},
    ];

    if (sourceType == DocumentIngestionSourceType.xml ||
        mimeType == 'text/xml' ||
        mimeType == 'application/xml') {
      final xmlText = utf8.decode(bytes, allowMalformed: true);
      parts.add({
        'text': 'Documento XML original:\n```xml\n$xmlText\n```',
      });
    } else {
      parts.add({
        'inlineData': {
          'mimeType': mimeType,
          'data': base64Encode(bytes),
        },
      });
    }

    final response = await _geminiProxyService.generateContent(
      model: geminiModel,
      contents: [
        {
          'role': 'user',
          'parts': parts,
        },
      ],
      generationConfig: const {
        'temperature': 0.1,
        'responseMimeType': 'application/json',
      },
    );

    final responseText = response.text.trim();
    if (responseText.isEmpty) {
      throw StateError('Gemini no devolvio contenido para el analisis.');
    }

    final jsonText = _extractJsonObject(responseText);
    if (jsonText == null) {
      throw StateError('Gemini devolvio una respuesta no JSON.');
    }

    final decoded = jsonDecode(jsonText);
    if (decoded is! Map<String, dynamic>) {
      throw StateError('Gemini devolvio un formato inesperado.');
    }

    return {
      'raw_payload': {
        'filename': filename,
        'mime_type': mimeType,
        'source_type': sourceType.name,
        'response_text': responseText,
        'parsed_response': decoded,
      },
      'raw_text': responseText,
      'header': _coerceMap(decoded['header']),
      'lines': _coerceListOfMaps(decoded['lines']),
    };
  }

  Future<DocumentIngestion> verifyColumns(String ingestionId) async {
    final ingestion = await getIngestionById(ingestionId);
    if (ingestion == null) {
      throw StateError('No se encontro la ingesta.');
    }

    final normalized = Map<String, dynamic>.from(ingestion.normalizedPayload);
    final lines = _coerceListOfMaps(normalized['lines']);
    if (lines.isEmpty) {
      throw StateError('No hay lineas para verificar.');
    }

    final response = await _geminiProxyService.generateContent(
      model: geminiModel,
      contents: [
        {
          'role': 'user',
          'parts': [
            {
              'text': '''
Verifica de nuevo las columnas de esta tabla OCR.

Objetivo:
- detectar columnas partidas o mezcladas
- conservar todas las filas
- no inventar productos
- devolver SOLO JSON valido con forma {"lines":[...]}

Tabla actual:
${jsonEncode(lines)}
''',
            },
          ],
        },
      ],
      generationConfig: const {
        'temperature': 0.1,
        'responseMimeType': 'application/json',
      },
    );

    final jsonText = _extractJsonObject(response.text.trim());
    if (jsonText == null) {
      throw StateError('Gemini devolvio una verificacion no JSON.');
    }
    final decoded = jsonDecode(jsonText);
    if (decoded is! Map<String, dynamic>) {
      throw StateError('Gemini devolvio un formato inesperado.');
    }
    final verifiedLines = _coerceListOfMaps(decoded['lines']);
    if (verifiedLines.isEmpty) {
      throw StateError('Gemini no devolvio lineas verificadas.');
    }

    normalized['lines'] = verifiedLines;
    normalized['verified_columns_at'] =
        DateTime.now().toUtc().toIso8601String();
    normalized['verified_columns_model'] = geminiModel;

    final row = await _databaseService.update(
      'document_ingestions',
      ingestionId,
      {
        'normalized_payload': normalized,
        'line_count': verifiedLines.length,
      },
    );

    await _replaceLineMatches(
      ingestionId: ingestionId,
      lines: verifiedLines,
      matchingColumn: null,
    );

    return DocumentIngestion.fromJson(row);
  }

  String _buildAnalysisPrompt(
    DocumentIngestionSourceType sourceType,
    DocumentTemplateConfig? template,
  ) {
    final sourceLabel = switch (sourceType) {
      DocumentIngestionSourceType.image => 'imagen de factura',
      DocumentIngestionSourceType.pdf => 'PDF de factura',
      DocumentIngestionSourceType.xml => 'XML/DTE chileno',
    };
    final templateText = template == null
        ? 'No hay plantilla guardada. Descubre encabezado y tabla dinamicamente.'
        : '''
Plantilla guardada:
${jsonEncode(template.toJson())}

Reglas de plantilla:
- extrae los campos de "fields" al objeto header usando key/label
- si "show_table" es true, extrae la tabla principal de items
- si "column_config.columns" existe, usa originalName/newName como guia pero descubre columnas nuevas si aparecen
- aplica "post_prompt" como instruccion extra
- para variables con method "ai", extrae el valor por linea si corresponde y agregalo a la linea con el nombre de variable
- no apliques row_filters; el ERP los aplicara despues para evitar perder datos antes de guardar raw_payload
''';

    return '''
Analiza este $sourceLabel y devuelve SOLO JSON valido.

Objetivo:
- extraer encabezado del documento
- extraer lineas de detalle
- normalizar todo para compras del ERP

Reglas:
- responde SOLO JSON, sin markdown, sin comentario extra
- usa null cuando un dato no exista
- no inventes SKU ni proveedores
- para montos usa numeros, no strings
- para fecha usa formato YYYY-MM-DD cuando exista
- para currency usa "CLP" si el documento es chileno y no indica otra moneda
- si hay varias tablas, usa la tabla de items comprados
- si es XML DTE chileno, prioriza campos estructurados del XML sobre inferencias
- conserva columnas nuevas no previstas por la plantilla
- si una columna parece partida en dos, intenta unirla de forma coherente

$templateText

Forma exacta:
{
  "header": {
    "supplier_name": "Proveedor SA",
    "supplier_rut": "76.123.456-7",
    "document_type": "factura_electronica",
    "document_number": "12345",
    "document_date": "2026-04-22",
    "currency": "CLP",
    "document_total": 12345.67,
    "notes": "texto libre opcional"
  },
  "lines": [
    {
      "line_number": 1,
      "description": "Producto de ejemplo",
      "sku": null,
      "quantity": 2,
      "unit_price": 1000,
      "line_total": 2000,
      "discount_amount": null,
      "discount_rate": null
    }
  ]
}
''';
  }

  Map<String, dynamic> _applyTemplateToAnalysis(
    Map<String, dynamic> analysis,
    DocumentTemplateConfig? template,
  ) {
    final header = _coerceMap(analysis['header']);
    var lines = _coerceListOfMaps(analysis['lines']);

    if (template != null) {
      lines = _applyRowFilters(lines, template.rowFilters);
      lines = _applyVariables(lines, template.variables, template);
      lines = _applyColumnConfig(lines, template.columnConfig);
    }

    final discoveredColumns = _collectColumns(lines);

    return {
      'header': header,
      'lines': lines,
      'table': {
        'headers': discoveredColumns,
        'rows': lines
            .map(
              (line) => discoveredColumns
                  .map((column) => line[column])
                  .toList(growable: false),
            )
            .toList(growable: false),
      },
      if (template != null) 'template': template.toJson(),
    };
  }

  List<Map<String, dynamic>> _applyRowFilters(
    List<Map<String, dynamic>> rows,
    List<DocumentRowFilter> rowFilters,
  ) {
    if (rowFilters.isEmpty) return rows;
    return rows.where((row) {
      for (final filter in rowFilters) {
        final cell = (row[filter.column] ?? '').toString().toLowerCase();
        final value = filter.value.toLowerCase();
        final matches = switch (filter.condition) {
          'contains' => cell.contains(value),
          _ => cell == value,
        };
        if (matches) return false;
      }
      return true;
    }).toList(growable: false);
  }

  List<Map<String, dynamic>> _applyVariables(
    List<Map<String, dynamic>> rows,
    List<DocumentExtractionVariable> variables,
    DocumentTemplateConfig template,
  ) {
    if (variables.isEmpty) return rows;
    final next = rows
        .map((row) => Map<String, dynamic>.from(row))
        .toList(growable: false);

    for (final variable in variables.where((item) => item.active)) {
      if (variable.name.trim().isEmpty) continue;
      for (var index = 0; index < next.length; index++) {
        final row = next[index];
        final value = _evaluateVariable(variable, row, template);
        if (value != null) row[variable.name] = value;
      }
    }

    return next;
  }

  dynamic _evaluateVariable(
    DocumentExtractionVariable variable,
    Map<String, dynamic> row,
    DocumentTemplateConfig template,
  ) {
    switch (variable.method) {
      case 'custom_numeric':
        return variable.numericValue ?? 0;
      case 'value_map':
        final source = _sourceValue(row, variable.sourceColumn).toLowerCase();
        for (final entry in variable.valueMap) {
          final key = (entry['key'] ?? '').toString().toLowerCase();
          if (key.isEmpty) continue;
          final matchType =
              (entry['matchType'] ?? entry['match_type'] ?? 'exact').toString();
          final matches =
              matchType == 'contains' ? source.contains(key) : source == key;
          if (matches) {
            return _coerceVariableValue(
                entry['value'], variable.type, template);
          }
        }
        return '';
      case 'regex':
        final pattern = variable.regexPattern;
        if (pattern == null || pattern.isEmpty) return '';
        try {
          final source = _sourceValue(row, variable.sourceColumn);
          final regex = _parseRegex(pattern);
          final match = regex.firstMatch(source);
          if (match == null) return '';
          final raw = match.groupCount >= 1 ? match.group(1) : match.group(0);
          return _coerceVariableValue(raw, variable.type, template);
        } catch (_) {
          return '#ERROR: Invalid Regex';
        }
      case 'formula':
        final formula = variable.formula;
        if (formula == null || formula.trim().isEmpty) return '';
        final expression = formula.replaceAllMapped(
          RegExp(r'\{invoice\.([^}]+)\}'),
          (match) {
            final raw = row[match.group(1)];
            final number = _normalizeDoubleWithSeparators(
              raw,
              template.thousandsSeparator,
              template.decimalSeparator,
            );
            return (number ?? 0).toString();
          },
        );
        return _safeEvaluateMath(expression);
      default:
        return row[variable.name];
    }
  }

  List<Map<String, dynamic>> _applyColumnConfig(
    List<Map<String, dynamic>> rows,
    DocumentColumnConfig columnConfig,
  ) {
    if (columnConfig.columns.isEmpty || rows.isEmpty) return rows;

    final selectedColumns = columnConfig.columns
        .where(
            (column) => column.selected || (column.role?.isNotEmpty ?? false))
        .toList(growable: false);
    if (selectedColumns.isEmpty) return rows;

    final configuredNames =
        selectedColumns.map((column) => column.originalName).toSet();
    final discovered = _collectColumns(rows)
        .where((column) => !configuredNames.contains(column))
        .toList(growable: false);

    return rows.map((row) {
      final mapped = <String, dynamic>{};
      for (final column in selectedColumns) {
        mapped[column.newName.isEmpty ? column.originalName : column.newName] =
            row[column.originalName];
      }
      for (final column in discovered) {
        mapped[column] = row[column];
      }
      return mapped;
    }).toList(growable: false);
  }

  List<String> _collectColumns(List<Map<String, dynamic>> rows) {
    final seen = <String>{};
    final columns = <String>[];
    for (final row in rows) {
      for (final key in row.keys) {
        if (seen.add(key)) columns.add(key);
      }
    }
    return columns;
  }

  Future<void> _replaceLineMatches({
    required String ingestionId,
    required List<Map<String, dynamic>> lines,
    String? matchingColumn,
  }) async {
    try {
      await _databaseService.deleteWhere(
        'document_line_matches',
        'ingestion_id',
        ingestionId,
      );
      for (var i = 0; i < lines.length; i++) {
        final row = lines[i];
        final description = _bestLineDescription(row, matchingColumn);
        if (description.trim().isEmpty) continue;
        await _databaseService.insert('document_line_matches', {
          'ingestion_id': ingestionId,
          'line_index': i,
          'raw_description': description,
          'resolution_status': 'unmatched',
        });
      }
    } catch (error) {
      debugPrint('⚠️ [DocumentIntelligence] Failed to refresh matches: $error');
    }
  }

  String _bestLineDescription(
      Map<String, dynamic> row, String? matchingColumn) {
    if (matchingColumn != null && row[matchingColumn] != null) {
      return row[matchingColumn].toString();
    }
    for (final key in const [
      'description',
      'Descripcion',
      'descripcion',
      'name',
      'Nombre',
      'product',
      'Producto',
      'item_name',
    ]) {
      final value = row[key]?.toString().trim();
      if (value != null && value.isNotEmpty) return value;
    }
    return row.values.map((value) => value.toString()).join(' ');
  }

  DocumentIngestionSourceType _resolveSourceType(
    String filename,
    String mimeType,
  ) {
    final lowerName = filename.toLowerCase();
    if (mimeType == 'application/pdf' || lowerName.endsWith('.pdf')) {
      return DocumentIngestionSourceType.pdf;
    }
    if (mimeType == 'text/xml' ||
        mimeType == 'application/xml' ||
        lowerName.endsWith('.xml')) {
      return DocumentIngestionSourceType.xml;
    }
    return DocumentIngestionSourceType.image;
  }

  SupplierDocumentMethod _methodForSourceType(
    DocumentIngestionSourceType sourceType,
  ) {
    return switch (sourceType) {
      DocumentIngestionSourceType.image => SupplierDocumentMethod.image,
      DocumentIngestionSourceType.pdf => SupplierDocumentMethod.pdf,
      DocumentIngestionSourceType.xml => SupplierDocumentMethod.xml,
    };
  }

  Map<String, dynamic> _coerceMap(dynamic value) {
    if (value is Map) {
      return Map<String, dynamic>.from(value);
    }
    return <String, dynamic>{};
  }

  List<Map<String, dynamic>> _coerceListOfMaps(dynamic value) {
    if (value is! List) return const <Map<String, dynamic>>[];
    return value
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList(growable: false);
  }

  String? _extractJsonObject(String input) {
    final trimmed = input.trim();
    if (trimmed.startsWith('{') && trimmed.endsWith('}')) {
      return trimmed;
    }

    final start = trimmed.indexOf('{');
    final end = trimmed.lastIndexOf('}');
    if (start == -1 || end == -1 || end <= start) {
      return null;
    }
    return trimmed.substring(start, end + 1);
  }

  String _sanitizeFileName(String filename) {
    return filename
        .replaceAll(RegExp(r'[^\w.\-]+'), '_')
        .replaceAll(RegExp(r'_+'), '_');
  }

  String? _cleanText(dynamic value) {
    final text = value?.toString().trim();
    if (text == null || text.isEmpty) return null;
    return text;
  }

  String? _normalizeDate(dynamic value) {
    final text = _cleanText(value);
    if (text == null) return null;

    DateTime? parsed = DateTime.tryParse(text);

    if (parsed == null) {
      final slashMatch =
          RegExp(r'^(\d{1,2})/(\d{1,2})/(\d{4})$').firstMatch(text);
      if (slashMatch != null) {
        parsed = DateTime.tryParse(
          '${slashMatch.group(3)}-${slashMatch.group(2)!.padLeft(2, '0')}-${slashMatch.group(1)!.padLeft(2, '0')}',
        );
      }
    }

    if (parsed == null) {
      final dashMatch =
          RegExp(r'^(\d{1,2})-(\d{1,2})-(\d{4})$').firstMatch(text);
      if (dashMatch != null) {
        parsed = DateTime.tryParse(
          '${dashMatch.group(3)}-${dashMatch.group(2)!.padLeft(2, '0')}-${dashMatch.group(1)!.padLeft(2, '0')}',
        );
      }
    }

    if (parsed == null) return null;
    return parsed.toIso8601String().split('T').first;
  }

  double? _normalizeDouble(dynamic value) {
    if (value is num) return value.toDouble();
    final text = _cleanText(value);
    if (text == null) return null;

    final compact = text.replaceAll(RegExp(r'\s+'), '');
    final hasComma = compact.contains(',');
    final hasDot = compact.contains('.');

    if (hasComma && hasDot) {
      final normalized = compact.replaceAll('.', '').replaceAll(',', '.');
      return double.tryParse(normalized);
    }

    if (hasComma) {
      return double.tryParse(compact.replaceAll(',', '.'));
    }

    return double.tryParse(compact);
  }

  double? _normalizeDoubleWithSeparators(
    dynamic value,
    String thousandsSeparator,
    String decimalSeparator,
  ) {
    if (value is num) return value.toDouble();
    final text = _cleanText(value);
    if (text == null) return null;

    final compact = text.replaceAll(RegExp(r'\s+'), '');
    var normalized = compact;
    if (thousandsSeparator.isNotEmpty) {
      normalized = normalized.replaceAll(thousandsSeparator, '');
    }
    if (decimalSeparator.isNotEmpty && decimalSeparator != '.') {
      normalized = normalized.replaceAll(decimalSeparator, '.');
    }

    return double.tryParse(normalized);
  }

  String _sourceValue(Map<String, dynamic> row, String? sourceColumn) {
    if (sourceColumn == null || sourceColumn.isEmpty) {
      return jsonEncode(row);
    }
    return (row[sourceColumn] ?? '').toString();
  }

  RegExp _parseRegex(String pattern) {
    final wrapped = RegExp(r'^/(.*)/([gimuy]*)$').firstMatch(pattern);
    if (wrapped == null) return RegExp(pattern);
    final flags = wrapped.group(2) ?? '';
    return RegExp(
      wrapped.group(1) ?? '',
      caseSensitive: !flags.contains('i'),
      multiLine: flags.contains('m'),
      unicode: flags.contains('u'),
      dotAll: flags.contains('s'),
    );
  }

  dynamic _coerceVariableValue(
    dynamic value,
    String type,
    DocumentTemplateConfig template,
  ) {
    if (type == 'integer') {
      return _normalizeDoubleWithSeparators(
        value,
        template.thousandsSeparator,
        template.decimalSeparator,
      )?.truncate();
    }
    if (type == 'float') {
      return _normalizeDoubleWithSeparators(
        value,
        template.thousandsSeparator,
        template.decimalSeparator,
      );
    }
    if (type == 'boolean') {
      return value.toString().toLowerCase() == 'true' ||
          value.toString().toLowerCase() == 'si' ||
          value.toString().toLowerCase() == 'sí';
    }
    return value?.toString() ?? '';
  }

  double _safeEvaluateMath(String expression) {
    final parser = _MathExpressionParser(expression);
    return parser.parse();
  }

  String _friendlySchemaError(PostgrestException error) {
    final rawMessage = error.message.toLowerCase();
    final missingDocumentSchema = error.code == 'PGRST205' &&
        (rawMessage.contains('document_ingestions') ||
            rawMessage.contains('document_ingestion_files') ||
            rawMessage.contains('supplier_document_configs') ||
            rawMessage.contains('document_line_matches'));

    if (!missingDocumentSchema) {
      return error.message;
    }

    final projectUri = Uri.tryParse(SupabaseConfig.url);
    final projectRef = projectUri?.host.split('.').firstWhere(
            (part) => part.isNotEmpty,
            orElse: () => 'desconocido') ??
        'desconocido';

    return 'El módulo DTE + OCR Inteligente todavía no está desplegado en la base remota. '
        'Falta aplicar la migración `supabase/migrations/20260422_add_document_intelligence_module.sql` '
        'al proyecto Supabase `$projectRef`.';
  }
}

class _MathExpressionParser {
  _MathExpressionParser(this.input);

  final String input;
  int _pos = 0;

  double parse() {
    final value = _parseExpression();
    _skipSpaces();
    if (_pos != input.length) {
      throw FormatException(
          'Formula invalida cerca de "${input.substring(_pos)}"');
    }
    return value;
  }

  double _parseExpression() {
    var value = _parseTerm();
    while (true) {
      _skipSpaces();
      if (_consume('+')) {
        value += _parseTerm();
      } else if (_consume('-')) {
        value -= _parseTerm();
      } else {
        return value;
      }
    }
  }

  double _parseTerm() {
    var value = _parseFactor();
    while (true) {
      _skipSpaces();
      if (_consume('*')) {
        value *= _parseFactor();
      } else if (_consume('/')) {
        value /= _parseFactor();
      } else {
        return value;
      }
    }
  }

  double _parseFactor() {
    _skipSpaces();
    if (_consume('+')) return _parseFactor();
    if (_consume('-')) return -_parseFactor();
    if (_consume('(')) {
      final value = _parseExpression();
      if (!_consume(')')) {
        throw const FormatException('Falta cerrar parentesis');
      }
      return value;
    }
    return _parseNumber();
  }

  double _parseNumber() {
    _skipSpaces();
    final start = _pos;
    while (_pos < input.length &&
        RegExp(r'[0-9.]').hasMatch(input.substring(_pos, _pos + 1))) {
      _pos++;
    }
    if (start == _pos) {
      throw const FormatException('Numero esperado');
    }
    return double.parse(input.substring(start, _pos));
  }

  bool _consume(String char) {
    _skipSpaces();
    if (_pos < input.length && input[_pos] == char) {
      _pos++;
      return true;
    }
    return false;
  }

  void _skipSpaces() {
    while (_pos < input.length && input[_pos].trim().isEmpty) {
      _pos++;
    }
  }
}
