import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../shared/config/supabase_config.dart';
import '../../../shared/services/database_service.dart';
import '../../../shared/services/gemini_proxy_service.dart';
import '../../../shared/services/number_generation_service.dart';
import '../../../shared/services/tenant_service.dart';
import '../models/document_intelligence_models.dart';
import 'document_extraction_engine.dart';
import 'document_matching_engine.dart';

class DocumentIntelligenceService {
  DocumentIntelligenceService({
    DatabaseService? databaseService,
    TenantService? tenantService,
    GeminiProxyService? geminiProxyService,
    SupabaseClient? client,
  })  : _databaseService = databaseService ?? DatabaseService(),
        _tenantService = tenantService ?? TenantService(),
        _geminiProxyService = geminiProxyService ?? GeminiProxyService(),
        _numberGenerationService = NumberGenerationService(),
        _client = client ?? Supabase.instance.client;

  static const String geminiModel = 'gemini-3.1-flash-lite-preview';
  static const String storageBucket = 'document-intelligence';

  final DatabaseService _databaseService;
  final TenantService _tenantService;
  final GeminiProxyService _geminiProxyService;
  final NumberGenerationService _numberGenerationService;
  final SupabaseClient _client;
  final DocumentExtractionEngine _extractionEngine = DocumentExtractionEngine();
  final DocumentMatchingEngine _matchingEngine = const DocumentMatchingEngine();

  Future<List<DocumentIntelligenceReadinessCheck>> runReadinessChecks() async {
    final checks = <DocumentIntelligenceReadinessCheck>[];
    final requiredTables = <String>[
      'document_ingestions',
      'document_ingestion_files',
      'supplier_document_configs',
      'document_line_matches',
      'document_product_aliases',
      'document_intelligence_erps',
      'document_intelligence_vendor_profiles',
    ];

    for (final table in requiredTables) {
      try {
        await _databaseService.select(table, limit: 1);
        checks.add(DocumentIntelligenceReadinessCheck(
          label: 'Tabla $table',
          ok: true,
          detail: 'OK',
        ));
      } catch (error) {
        checks.add(DocumentIntelligenceReadinessCheck(
          label: 'Tabla $table',
          ok: false,
          detail: error.toString(),
        ));
      }
    }

    try {
      final tenantId = await _tenantService.getTenantId();
      if (tenantId == null || tenantId.isEmpty) {
        checks.add(const DocumentIntelligenceReadinessCheck(
          label: 'Tenant',
          ok: false,
          detail: 'Usuario sin tenant activo.',
        ));
      } else {
        checks.add(DocumentIntelligenceReadinessCheck(
          label: 'Tenant',
          ok: true,
          detail: tenantId,
        ));
        await _client.storage.from(storageBucket).list(path: tenantId);
        checks.add(const DocumentIntelligenceReadinessCheck(
          label: 'Storage document-intelligence',
          ok: true,
          detail: 'Bucket accesible.',
        ));
      }
    } catch (error) {
      checks.add(DocumentIntelligenceReadinessCheck(
        label: 'Storage document-intelligence',
        ok: false,
        detail: error.toString(),
      ));
    }

    try {
      final result = await _geminiProxyService.generateContent(
        model: geminiModel,
        contents: const [
          {
            'role': 'user',
            'parts': [
              {'text': 'Return only {"ok":true}.'},
            ],
          },
        ],
        generationConfig: const {
          'temperature': 0,
          'responseMimeType': 'application/json',
        },
      );
      checks.add(DocumentIntelligenceReadinessCheck(
        label: 'Gemini proxy',
        ok: result.text.trim().isNotEmpty,
        detail: result.text.trim().isEmpty ? 'Respuesta vacia.' : 'OK',
      ));
    } catch (error) {
      checks.add(DocumentIntelligenceReadinessCheck(
        label: 'Gemini proxy',
        ok: false,
        detail: error.toString(),
      ));
    }

    return checks;
  }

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
    String? erpId,
  }) async {
    dynamic query = _client
        .from('supplier_document_configs')
        .select()
        .order('updated_at', ascending: false);
    if (supplierId != null && supplierId.isNotEmpty) {
      query = query.eq('supplier_id', supplierId);
    }
    if (erpId != null && erpId.isNotEmpty) {
      query = query.eq('erp_id', erpId);
    }
    final rows = await query;
    return List<Map<String, dynamic>>.from(rows as List)
        .map(SupplierDocumentConfig.fromJson)
        .toList(growable: false);
  }

  Future<SupplierDocumentConfig?> getActiveSupplierConfig({
    required String supplierId,
    String? erpId,
    required SupplierDocumentMethod method,
  }) async {
    Future<SupplierDocumentConfig?> load({String? targetErpId}) async {
      dynamic query = _client
          .from('supplier_document_configs')
          .select()
          .eq('supplier_id', supplierId)
          .order('updated_at', ascending: false);
      if (targetErpId != null && targetErpId.isNotEmpty) {
        query = query.eq('erp_id', targetErpId);
      } else {
        query = query.filter('erp_id', 'is', null);
      }
      final rows = await query;

      for (final row in List<Map<String, dynamic>>.from(rows as List)) {
        if (row['method'] == method.name && row['is_active'] != false) {
          return SupplierDocumentConfig.fromJson(row);
        }
      }
      return null;
    }

    if (erpId != null && erpId.isNotEmpty) {
      final exact = await load(targetErpId: erpId);
      if (exact != null) return exact;
    }
    return load();
  }

  Future<SupplierDocumentConfig> saveSupplierConfig({
    String? id,
    required String supplierId,
    String? erpId,
    required SupplierDocumentMethod method,
    required DocumentTemplateConfig template,
    bool isActive = true,
  }) async {
    final compatibilityJson = {
      'vendorId': supplierId,
      'erpId': erpId,
      'method': method.name,
      ...template.toJson(),
    };
    final payload = {
      'supplier_id': supplierId,
      'erp_id': erpId,
      'method': method.name,
      'is_active': isActive,
      'config_json': compatibilityJson,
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
        erpId: erpId,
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

  Future<SupplierDocumentConfig> createConfigFromIngestion(
    String ingestionId,
  ) async {
    final ingestion = await getIngestionById(ingestionId);
    if (ingestion == null) throw StateError('No se encontro la ingesta.');
    if (ingestion.supplierId == null || ingestion.supplierId!.isEmpty) {
      throw StateError('La ingesta no tiene proveedor asignado.');
    }
    final headerFields = ingestion.header.keys
        .where((key) => key.trim().isNotEmpty)
        .map((key) => DocumentTemplateField(key: key, label: _formatLabel(key)))
        .toList(growable: false);
    final columns = _collectColumns(ingestion.lines);
    final primary = _inferPrimaryColumn(columns);
    final name = _inferNameColumn(columns, primary);
    final template = DocumentTemplateConfig(
      name: 'Plantilla ${ingestion.displaySupplierName}',
      fields: headerFields,
      showTable: true,
      columnConfig: DocumentColumnConfig(
        primaryKeyColumn: primary,
        nameColumn: name,
        columns: columns
            .map(
              (column) => DocumentColumnRule(
                originalName: column,
                newName: _formatLabel(column),
                role: column == primary
                    ? 'sku'
                    : column == name
                        ? 'name'
                        : null,
                selected: true,
                isPrimaryKey: column == primary,
              ),
            )
            .toList(growable: false),
      ),
      matchingSource: name.isEmpty
          ? const DocumentTemplateSourceRef()
          : DocumentTemplateSourceRef(invoiceColumn: name),
      columnMappings: _canonicalErpColumns
          .map(
            (column) => DocumentColumnMapping(
              erpColumn: column,
              type: 'blank',
            ),
          )
          .toList(growable: false),
    );

    return saveSupplierConfig(
      supplierId: ingestion.supplierId!,
      erpId: ingestion.erpId,
      method: _methodForSourceType(ingestion.sourceType),
      template: template,
    );
  }

  Future<List<DocumentIntelligenceErpProfile>> listErpProfiles() async {
    final rows = await _databaseService.select(
      'document_intelligence_erps',
      orderBy: 'name',
      fetchAll: true,
    );

    final defaultErpId = await getDefaultErpId();
    return rows.map((row) {
      final withDefault = Map<String, dynamic>.from(row);
      withDefault['is_default'] = row['id']?.toString() == defaultErpId;
      return DocumentIntelligenceErpProfile.fromJson(withDefault);
    }).toList(growable: false);
  }

  Future<DocumentIntelligenceErpProfile> saveErpProfile({
    String? id,
    required String name,
    required List<DocumentIntelligenceErpColumn> columns,
  }) async {
    final payload = {
      'name': name,
      'columns': columns.map((column) => column.toJson()).toList(),
    };
    final row = id != null && id.isNotEmpty
        ? await _databaseService.update(
            'document_intelligence_erps',
            id,
            payload,
          )
        : await _databaseService.insert(
            'document_intelligence_erps',
            payload,
          );
    final defaultErpId = await getDefaultErpId();
    final withDefault = Map<String, dynamic>.from(row);
    withDefault['is_default'] = row['id']?.toString() == defaultErpId;
    return DocumentIntelligenceErpProfile.fromJson(withDefault);
  }

  Future<void> deleteErpProfile(String id) async {
    await _databaseService.delete('document_intelligence_erps', id);
    final currentDefault = await getDefaultErpId();
    if (currentDefault == id) {
      await saveDocumentSetting('document_intelligence_default_erp_id', '');
    }
  }

  Future<List<DocumentIntelligenceVendorProfile>> listVendorProfiles() async {
    final suppliers = await _databaseService.select(
      'suppliers',
      orderBy: 'name',
      fetchAll: true,
    );
    final profiles = await _databaseService.select(
      'document_intelligence_vendor_profiles',
      fetchAll: true,
    );
    final profileBySupplierId = {
      for (final profile in profiles)
        if (profile['supplier_id'] != null)
          profile['supplier_id'].toString(): profile,
    };

    return suppliers.map((supplier) {
      final supplierId = supplier['id']?.toString() ?? '';
      final profile = profileBySupplierId[supplierId];
      return DocumentIntelligenceVendorProfile.fromJson({
        'id': profile?['id'] ?? '',
        'supplier_id': supplierId,
        'name': supplier['name'],
        'invoice_name': profile?['invoice_name'] ?? supplier['name'],
        'rut': profile?['rut'] ?? supplier['rut'],
        'methods': profile?['methods'] ?? const <String, dynamic>{},
        'created_at': profile?['created_at'],
        'updated_at': profile?['updated_at'],
      });
    }).toList(growable: false);
  }

  Future<DocumentIntelligenceVendorProfile?> getVendorProfile(
    String supplierId,
  ) async {
    final suppliers = await _databaseService.select(
      'suppliers',
      where: 'id=$supplierId',
      limit: 1,
    );
    if (suppliers.isEmpty) return null;
    final profileRows = await _databaseService.select(
      'document_intelligence_vendor_profiles',
      where: 'supplier_id=$supplierId',
      limit: 1,
    );
    final profile = profileRows.isEmpty ? null : profileRows.first;
    return DocumentIntelligenceVendorProfile.fromJson({
      'id': profile?['id'] ?? '',
      'supplier_id': supplierId,
      'name': suppliers.first['name'],
      'invoice_name': profile?['invoice_name'] ?? suppliers.first['name'],
      'rut': profile?['rut'] ?? suppliers.first['rut'],
      'methods': profile?['methods'] ?? const <String, dynamic>{},
      'created_at': profile?['created_at'],
      'updated_at': profile?['updated_at'],
    });
  }

  Future<DocumentIntelligenceVendorProfile> saveVendorProfile({
    String? id,
    required String supplierId,
    required String name,
    String? invoiceName,
    String? rut,
    required Map<String, DocumentIntelligenceVendorMethod> methods,
  }) async {
    await _databaseService.update(
      'suppliers',
      supplierId,
      {
        'name': name,
        'rut': rut,
      },
    );

    final payload = {
      'supplier_id': supplierId,
      'name': name,
      'invoice_name': invoiceName,
      'rut': rut,
      'methods': methods.map((key, value) => MapEntry(key, value.toJson())),
    };
    String? existing = id;
    if (existing == null || existing.isEmpty) {
      final existingRows = await _databaseService.select(
        'document_intelligence_vendor_profiles',
        where: 'supplier_id=$supplierId',
        limit: 1,
      );
      if (existingRows.isNotEmpty) {
        existing = existingRows.first['id']?.toString();
      }
    }

    final row = existing != null && existing.isNotEmpty
        ? await _databaseService.update(
            'document_intelligence_vendor_profiles',
            existing,
            payload,
          )
        : await _databaseService.insert(
            'document_intelligence_vendor_profiles',
            payload,
          );
    return DocumentIntelligenceVendorProfile.fromJson(row);
  }

  Future<void> deleteVendorProfile(String id) async {
    await _databaseService.delete('document_intelligence_vendor_profiles', id);
  }

  Future<String?> getDocumentSetting(String key) async {
    final rows = await _databaseService.select(
      'company_settings',
      where: 'key=$key',
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first['value']?.toString();
  }

  Future<void> saveDocumentSetting(String key, String value) async {
    final rows = await _databaseService.select(
      'company_settings',
      where: 'key=$key',
      limit: 1,
    );
    if (rows.isEmpty) {
      await _databaseService.insert(
        'company_settings',
        {
          'key': key,
          'value': value,
        },
      );
      return;
    }
    await _databaseService.update(
      'company_settings',
      rows.first['id'].toString(),
      {
        'value': value,
      },
    );
  }

  Future<String?> getDefaultErpId() async {
    final value =
        await getDocumentSetting('document_intelligence_default_erp_id');
    return value == null || value.trim().isEmpty ? null : value;
  }

  Future<void> saveDefaultErpId(String? erpId) async {
    await saveDocumentSetting(
      'document_intelligence_default_erp_id',
      erpId?.trim() ?? '',
    );
  }

  Future<String?> getMyCompanyRut() async {
    final value =
        await getDocumentSetting('document_intelligence_my_company_rut');
    return value == null || value.trim().isEmpty ? null : value;
  }

  Future<void> saveMyCompanyRut(String? rut) async {
    await saveDocumentSetting(
      'document_intelligence_my_company_rut',
      rut?.trim() ?? '',
    );
  }

  Future<DocumentMatchingConfig> getMatchingConfig({
    Map<String, dynamic>? overrides,
  }) async {
    final raw =
        await getDocumentSetting('document_intelligence_matching_config');
    Map<String, dynamic> saved = const <String, dynamic>{};
    if (raw != null && raw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          saved = Map<String, dynamic>.from(decoded);
        }
      } catch (_) {
        saved = const <String, dynamic>{};
      }
    }
    final merged =
        _mergeConfigMaps(saved, overrides ?? const <String, dynamic>{});
    return DocumentMatchingConfig.fromJson(merged);
  }

  Future<void> saveMatchingConfig(DocumentMatchingConfig config) async {
    await saveDocumentSetting(
      'document_intelligence_matching_config',
      jsonEncode(config.toJson()),
    );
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
    final profiles = await _databaseService.select(
      'document_intelligence_vendor_profiles',
      fetchAll: true,
    );
    final configs = await listSupplierConfigs();

    final methodsBySupplier = <String, List<SupplierDocumentMethod>>{};
    for (final config in configs) {
      methodsBySupplier.putIfAbsent(
          config.supplierId, () => <SupplierDocumentMethod>[]);
      if (!methodsBySupplier[config.supplierId]!.contains(config.method)) {
        methodsBySupplier[config.supplierId]!.add(config.method);
      }
    }

    final overviewsById = <String, DocumentIntelligenceSupplierOverview>{};
    for (final row in suppliers) {
      final id = row['id'] as String;
      final methods = methodsBySupplier[id] ?? const <SupplierDocumentMethod>[];
      overviewsById[id] = DocumentIntelligenceSupplierOverview(
        id: id,
        name: (row['name'] as String?) ?? 'Proveedor sin nombre',
        rut: row['rut'] as String?,
        configuredMethods: methods,
        configCount: methods.length,
      );
    }

    for (final profile in profiles) {
      final id = profile['supplier_id']?.toString();
      if (id == null || id.isEmpty || overviewsById.containsKey(id)) continue;
      final methods = methodsBySupplier[id] ?? const <SupplierDocumentMethod>[];
      overviewsById[id] = DocumentIntelligenceSupplierOverview(
        id: id,
        name: profile['name']?.toString().trim().isNotEmpty == true
            ? profile['name'].toString()
            : 'Proveedor sin nombre',
        rut: profile['rut']?.toString(),
        configuredMethods: methods,
        configCount: methods.length,
      );
    }

    for (final config in configs) {
      if (overviewsById.containsKey(config.supplierId)) continue;
      final name = config.configJson['name']?.toString();
      final methods = methodsBySupplier[config.supplierId] ??
          const <SupplierDocumentMethod>[];
      overviewsById[config.supplierId] = DocumentIntelligenceSupplierOverview(
        id: config.supplierId,
        name: name?.trim().isNotEmpty == true
            ? name!
            : 'Proveedor ${config.supplierId}',
        configuredMethods: methods,
        configCount: methods.length,
      );
    }

    final overviews = overviewsById.values.toList(growable: false)
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return overviews.take(limit).toList(growable: false);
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

  Future<List<DocumentLineMatchReview>> listLineMatchReviews({
    int limit = 50,
  }) async {
    final matches = await listLineMatches(limit: limit);
    return _buildLineMatchReviews(matches);
  }

  Future<Map<String, int>> refreshLineMatching({
    int limit = 500,
    bool onlyUnresolved = true,
  }) async {
    final matches = await listLineMatches(limit: limit);
    final targets = matches.where((match) {
      final status = match.resolutionStatus.toLowerCase();
      if (status == 'ignored') return false;
      return onlyUnresolved ? status == 'unmatched' : true;
    }).toList(growable: false);
    final reviews = await _buildLineMatchReviews(targets);
    var matchedCount = 0;
    var unmatchedCount = 0;

    for (final review in reviews) {
      final best = review.bestCandidate;
      final shouldMatch = best != null && review.decision == 'auto';
      if (shouldMatch) {
        matchedCount++;
      } else {
        unmatchedCount++;
      }
      await _databaseService.update('document_line_matches', review.match.id, {
        'candidate_product_ids': review.candidates
            .map((candidate) => candidate.product.id)
            .toList(growable: false),
        'matched_product_id': shouldMatch ? best.product.id : null,
        'match_score': shouldMatch ? best.score : null,
        'resolution_status': shouldMatch ? 'matched' : 'unmatched',
        'resolution_notes': shouldMatch
            ? 'Re-run matching: auto-match por reglas OCR'
            : review.candidates.isEmpty
                ? 'Re-run matching: sin candidatos'
                : 'Re-run matching: pendiente de revision',
        'resolved_by': shouldMatch ? _client.auth.currentUser?.id : null,
        'resolved_at':
            shouldMatch ? DateTime.now().toUtc().toIso8601String() : null,
      });
    }

    return {
      'scanned': targets.length,
      'matched': matchedCount,
      'unmatched': unmatchedCount,
      'skipped': matches.length - targets.length,
    };
  }

  Future<DocumentLineMatchReview> getLineMatchReview(
    DocumentLineMatch match,
  ) async {
    final reviews = await _buildLineMatchReviews(<DocumentLineMatch>[match]);
    return reviews.isEmpty
        ? DocumentLineMatchReview(
            match: match,
            candidates: const <DocumentMatchCandidate>[],
            decision: 'reject',
            gap: 0,
            matchedProduct: null,
          )
        : reviews.first;
  }

  Future<List<DocumentLineMatch>> listLineMatchesForIngestion(
    String ingestionId,
  ) async {
    final rows = await _databaseService.select(
      'document_line_matches',
      where: 'ingestion_id=$ingestionId',
      orderBy: 'line_index',
    );

    return rows.map(DocumentLineMatch.fromJson).toList(growable: false);
  }

  Future<List<DocumentProductCandidate>> searchProducts(
    String query, {
    int limit = 12,
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const <DocumentProductCandidate>[];
    final records = await listMappingProducts(
      search: trimmed,
      limit: limit * 3,
    );
    return records
        .take(limit)
        .map(
          (record) => record.product.copyWith(
            vendorNames: record.aliases,
          ),
        )
        .toList(growable: false);
  }

  Future<List<DocumentMappingProductRecord>> listMappingProducts({
    String search = '',
    int limit = 200,
  }) async {
    final trimmed = search.trim();
    List<Map<String, dynamic>> productRows;
    if (trimmed.isEmpty) {
      productRows = await _databaseService.select(
        'products',
        orderBy: 'updated_at',
        descending: true,
        limit: limit,
      );
    } else {
      final tokens = trimmed
          .split(RegExp(r'\s+'))
          .where((token) => token.trim().isNotEmpty)
          .take(5)
          .toList(growable: false);
      final matchedRows = await _databaseService.searchRecordsMultiToken(
        'products',
        [
          'name',
          'sku',
          'barcode',
          'supplier_code',
          'manufacturer_sku',
          'dte_match_key',
        ],
        tokens,
        limit: limit,
      );
      final productById = <String, Map<String, dynamic>>{
        for (final row in matchedRows)
          if (row['id'] != null) row['id'].toString(): row,
      };
      final escaped = trimmed.replaceAll(',', ' ').trim();
      if (escaped.isNotEmpty) {
        final aliasRows = List<Map<String, dynamic>>.from(
          (await _client
              .from('document_product_aliases')
              .select('product_id')
              .or(
                'alias.ilike.%$escaped%,supplier_name.ilike.%$escaped%,supplier_code.ilike.%$escaped%,method.ilike.%$escaped%',
              )
              .limit(limit * 3)) as List,
        );
        final missingIds = aliasRows
            .map((row) => row['product_id']?.toString())
            .where((id) => id != null && id.isNotEmpty)
            .cast<String>()
            .where((id) => !productById.containsKey(id))
            .toSet()
            .toList(growable: false);
        if (missingIds.isNotEmpty) {
          final extraRows = await _databaseService.select(
            'products',
            where: 'id',
            whereIn: missingIds,
            fetchAll: true,
          );
          for (final row in extraRows) {
            if (row['id'] != null) {
              productById[row['id'].toString()] = row;
            }
          }
        }
      }
      productRows = productById.values.toList(growable: false);
    }

    final products = productRows
        .map(DocumentProductCandidate.fromJson)
        .where((product) => product.id.isNotEmpty && product.dteMappingEnabled)
        .toList(growable: false);
    if (products.isEmpty) return const <DocumentMappingProductRecord>[];

    final productIds =
        products.map((product) => product.id).toList(growable: false);
    final aliasRows = List<Map<String, dynamic>>.from(
      (await _client
          .from('document_product_aliases')
          .select()
          .inFilter('product_id', productIds)
          .order('is_primary', ascending: false)
          .order('updated_at', ascending: false)) as List,
    );

    final aliasesByProduct = <String, List<DocumentProductVendorAlias>>{};
    for (final row in aliasRows) {
      final productId = row['product_id']?.toString();
      if (productId == null || productId.isEmpty) continue;
      aliasesByProduct.putIfAbsent(
          productId, () => <DocumentProductVendorAlias>[]);
      aliasesByProduct[productId]!.add(
        DocumentProductVendorAlias.fromJson({
          'id': row['id'],
          'name': row['alias'],
          'supplierId': row['supplier_id'],
          'supplier': row['supplier_name'],
          'supplierCode': row['supplier_code'],
          'method': row['method'],
          'isPrimary': row['is_primary'],
          'impuestosAdicionales': row['impuestos_adicionales'],
          'packSizes': row['pack_sizes'],
          'otrosCostos': row['otros_costos'],
        }),
      );
    }

    final records = products
        .map(
          (product) => DocumentMappingProductRecord(
            product: product,
            aliases: aliasesByProduct[product.id] ?? product.vendorNames,
          ),
        )
        .toList(growable: false);

    if (trimmed.isEmpty) return records;
    final queryLower = trimmed.toLowerCase();
    return records.where((record) {
      final product = record.product;
      final productMatches = [
        product.name,
        product.sku,
        product.supplierCode ?? '',
        product.supplierName ?? '',
      ].any((value) => value.toLowerCase().contains(queryLower));
      if (productMatches) return true;
      return record.aliases.any((alias) {
        return [
          alias.name,
          alias.supplier,
          alias.supplierCode ?? '',
          alias.method,
        ].any((value) => value.toLowerCase().contains(queryLower));
      });
    }).toList(growable: false);
  }

  Future<void> saveMappingAlias({
    String? id,
    required String productId,
    String? supplierId,
    String? supplierName,
    required String alias,
    String? supplierCode,
    String? method,
    bool isPrimary = false,
    List<DocumentProductPackSize> packSizes = const <DocumentProductPackSize>[],
    List<DocumentProductTaxRule> impuestosAdicionales =
        const <DocumentProductTaxRule>[],
    List<DocumentProductOtherCost> otrosCostos =
        const <DocumentProductOtherCost>[],
  }) async {
    final tenantId = await _tenantService.getTenantId();
    if (tenantId == null) {
      throw StateError('No se pudo obtener tenant_id.');
    }

    final normalizedAlias = alias.trim();
    if (normalizedAlias.isEmpty) {
      throw StateError('El alias no puede quedar vacío.');
    }

    final normalizedPackSizes = packSizes.isEmpty
        ? const <DocumentProductPackSize>[
            DocumentProductPackSize(unitType: '', quantity: null),
          ]
        : packSizes;

    final payload = {
      'tenant_id': tenantId,
      'product_id': productId,
      'supplier_id': supplierId,
      'supplier_name': supplierName,
      'alias': normalizedAlias,
      'supplier_code': supplierCode,
      'method': method?.trim().isEmpty == true ? null : method,
      'alias_type': 'vendor_name',
      'is_primary': isPrimary,
      'pack_sizes': normalizedPackSizes
          .map(
            (packSize) => {
              'unitType': packSize.unitType,
              'quantity': packSize.quantity,
              'otrosCostos': packSize.otrosCostos
                  .map((cost) => {
                        'name': cost.name,
                        'rate': cost.rate,
                      })
                  .toList(growable: false),
            },
          )
          .toList(growable: false),
      'impuestos_adicionales': impuestosAdicionales
          .map((tax) => {'tipoImp': tax.tipoImp})
          .toList(growable: false),
      'otros_costos': otrosCostos
          .map((cost) => {'name': cost.name, 'rate': cost.rate})
          .toList(growable: false),
      'alias_payload': {
        'id': id,
        'name': normalizedAlias,
        'supplierId': supplierId,
        'supplier': supplierName ?? '',
        'supplierCode': supplierCode,
        'method': method ?? '',
        'isPrimary': isPrimary,
        'impuestosAdicionales': impuestosAdicionales
            .map((tax) => {'tipoImp': tax.tipoImp})
            .toList(growable: false),
        'packSizes': normalizedPackSizes
            .map(
              (packSize) => {
                'unitType': packSize.unitType,
                'quantity': packSize.quantity,
                'otrosCostos': packSize.otrosCostos
                    .map((cost) => {
                          'name': cost.name,
                          'rate': cost.rate,
                        })
                    .toList(growable: false),
              },
            )
            .toList(growable: false),
        'otrosCostos': otrosCostos
            .map((cost) => {'name': cost.name, 'rate': cost.rate})
            .toList(growable: false),
      },
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };

    if (isPrimary) {
      await _client
          .from('document_product_aliases')
          .update({'is_primary': false})
          .eq('product_id', productId)
          .eq('alias_type', 'vendor_name');
    }

    if (id != null && id.isNotEmpty) {
      await _client
          .from('document_product_aliases')
          .update(payload)
          .eq('id', id);
    } else {
      await _client.from('document_product_aliases').insert(payload);
    }

    await _syncProductDteMappingCache(productId);
  }

  Future<void> saveLineMatchAlias({
    required DocumentLineMatch match,
    required DocumentProductCandidate product,
    required String alias,
    String? supplierId,
    String? supplierName,
    String? supplierCode,
    String? method,
    bool isPrimary = false,
    List<DocumentProductPackSize> packSizes = const <DocumentProductPackSize>[],
    List<DocumentProductTaxRule> impuestosAdicionales =
        const <DocumentProductTaxRule>[],
    List<DocumentProductOtherCost> otrosCostos =
        const <DocumentProductOtherCost>[],
  }) async {
    final normalizedAlias = alias.trim();
    if (normalizedAlias.isEmpty) {
      throw StateError('El alias no puede quedar vacío.');
    }
    final ingestion = await getIngestionById(match.ingestionId);
    final tenantId = await _tenantService.getTenantId();
    if (tenantId == null) {
      throw StateError('No se pudo obtener tenant_id.');
    }
    final effectiveSupplierId = supplierId ?? ingestion?.supplierId;
    final effectiveSupplierName =
        supplierName ?? ingestion?.displaySupplierName ?? product.supplierName;
    final effectiveMethod = method?.trim().isNotEmpty == true
        ? method!.trim()
        : ingestion?.sourceType.name;

    dynamic existingQuery = _client
        .from('document_product_aliases')
        .select()
        .eq('tenant_id', tenantId)
        .eq('product_id', product.id)
        .eq('alias', normalizedAlias);
    if (effectiveSupplierId != null && effectiveSupplierId.isNotEmpty) {
      existingQuery = existingQuery.eq('supplier_id', effectiveSupplierId);
    }
    final existingRows = List<Map<String, dynamic>>.from(
      (await existingQuery.limit(1)) as List,
    );
    final existing = existingRows.isEmpty ? null : existingRows.first;

    await saveMappingAlias(
      id: existing?['id']?.toString(),
      productId: product.id,
      supplierId: effectiveSupplierId,
      supplierName:
          existing?['supplier_name']?.toString() ?? effectiveSupplierName,
      alias: normalizedAlias,
      supplierCode: existing?['supplier_code']?.toString() ??
          supplierCode ??
          product.supplierCode,
      method: existing?['method']?.toString() ?? effectiveMethod,
      isPrimary: existing?['is_primary'] as bool? ?? isPrimary,
      packSizes: packSizes,
      impuestosAdicionales: impuestosAdicionales,
      otrosCostos: otrosCostos,
    );
  }

  Future<void> deleteMappingAlias(String id) async {
    final existingRows = List<Map<String, dynamic>>.from(
      (await _client
          .from('document_product_aliases')
          .select('product_id')
          .eq('id', id)
          .limit(1)) as List,
    );
    final productId = existingRows.isEmpty
        ? null
        : existingRows.first['product_id']?.toString();
    await _client.from('document_product_aliases').delete().eq('id', id);
    if (productId != null && productId.isNotEmpty) {
      await _syncProductDteMappingCache(productId);
    }
  }

  Future<void> updateMappingProductCompat({
    required String productId,
    List<DocumentProductTaxRule> impuestosAdicionales =
        const <DocumentProductTaxRule>[],
    List<DocumentProductOtherCost> otrosCostos =
        const <DocumentProductOtherCost>[],
  }) async {
    await _databaseService.update('products', productId, {
      'impuestos_adicionales': impuestosAdicionales
          .map((tax) => {'tipoImp': tax.tipoImp})
          .toList(growable: false),
      'otros_costos': otrosCostos
          .map((cost) => {'name': cost.name, 'rate': cost.rate})
          .toList(growable: false),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    });
  }

  Future<DocumentLineMatch> resolveLineMatch({
    required String matchId,
    required DocumentProductCandidate product,
    double score = 1,
    String? notes,
  }) async {
    final now = DateTime.now().toUtc().toIso8601String();
    final row =
        await _databaseService.update('document_line_matches', matchId, {
      'matched_product_id': product.id,
      'match_score': score,
      'resolution_status': 'matched',
      'resolution_notes': notes ?? 'Resuelto manualmente',
      'resolved_by': _client.auth.currentUser?.id,
      'resolved_at': now,
    });
    final match = DocumentLineMatch.fromJson(row);
    final shouldSaveAlias = await _shouldAutoSaveAlias(match);
    if (shouldSaveAlias) {
      await _upsertProductAliasFromMatch(match: match, product: product);
    }
    return match;
  }

  Future<DocumentLineMatch> ignoreLineMatch(String matchId) async {
    final row =
        await _databaseService.update('document_line_matches', matchId, {
      'matched_product_id': null,
      'match_score': null,
      'resolution_status': 'ignored',
      'resolution_notes': 'Ignorado manualmente',
      'resolved_by': _client.auth.currentUser?.id,
      'resolved_at': DateTime.now().toUtc().toIso8601String(),
    });
    return DocumentLineMatch.fromJson(row);
  }

  Future<DocumentLineMatch> reopenLineMatch(String matchId) async {
    final row =
        await _databaseService.update('document_line_matches', matchId, {
      'matched_product_id': null,
      'match_score': null,
      'resolution_status': 'unmatched',
      'resolution_notes': 'Match revertido manualmente',
      'resolved_by': _client.auth.currentUser?.id,
      'resolved_at': DateTime.now().toUtc().toIso8601String(),
    });
    return DocumentLineMatch.fromJson(row);
  }

  Future<DocumentLineMatch> createProductFromLineMatch(
    String matchId, {
    String? name,
    String? sku,
    String? supplierCode,
  }) async {
    final rawMatch = await _databaseService.selectById(
      'document_line_matches',
      matchId,
    );
    if (rawMatch == null) throw StateError('No se encontro la linea.');

    final match = DocumentLineMatch.fromJson(rawMatch);
    final ingestion = await getIngestionById(match.ingestionId);
    final tenantId = await _tenantService.getTenantId();
    if (tenantId == null) throw StateError('No se pudo obtener tenant_id.');

    final line =
        match.normalizedLine.isNotEmpty ? match.normalizedLine : match.rawLine;
    final cost = _lineUnitCostFromTotal(
            line,
            _firstNumber(line, const [
                  'quantity',
                  'Cantidad',
                  'cantidad',
                  'qty',
                ]) ??
                1) ??
        _firstNumber(line, const [
          'unit_price',
          'precio_unitario',
          'cost',
          'price',
        ]) ??
        0;
    final resolvedName = (name ?? match.rawDescription).trim();
    final resolvedSku = sku?.trim().isNotEmpty == true
        ? sku!.trim()
        : 'OCR-${DateTime.now().millisecondsSinceEpoch.toString().substring(5)}';
    final inserted = await _databaseService.insert('products', {
      'tenant_id': tenantId,
      'name': resolvedName,
      'sku': resolvedSku,
      'description':
          'Creado desde DTE + OCR: ${ingestion?.sourceFilename ?? match.ingestionId}',
      'price': cost,
      'cost': cost,
      'inventory_qty': 0,
      'stock_quantity': 0,
      'supplier_id': ingestion?.supplierId,
      'supplier_name': ingestion?.displaySupplierName,
      'supplier_code': supplierCode?.trim(),
      'purchase_treatment': 'inventory',
      'product_type': 'product',
      'is_active': true,
      'dte_aliases': [
        {
          'name': match.rawDescription.trim(),
          'supplierId': ingestion?.supplierId,
          'supplier': ingestion?.displaySupplierName ?? '',
          'supplierCode': supplierCode?.trim(),
          'method': ingestion == null
              ? ''
              : _methodForSourceType(ingestion.sourceType).name,
          'packSizes': const [
            {'unitType': '', 'quantity': null, 'otrosCostos': []},
          ],
        },
      ],
      'dte_pack_sizes': const <Map<String, dynamic>>[],
      'dte_match_key': _buildDteMatchKey([
        resolvedName,
        resolvedSku,
        supplierCode,
        ingestion?.displaySupplierName,
        match.rawDescription,
      ]),
      'dte_mapping_enabled': true,
    });

    final product = DocumentProductCandidate.fromJson(inserted);
    await resolveLineMatch(
      matchId: matchId,
      product: product,
      notes: 'Producto creado desde OCR',
    );
    final createdRow =
        await _databaseService.update('document_line_matches', matchId, {
      'resolution_status': 'created',
    });
    return DocumentLineMatch.fromJson(createdRow);
  }

  Future<void> saveMatchAliasPackSizes({
    required DocumentLineMatch match,
    required DocumentProductCandidate product,
    required List<DocumentProductPackSize> packSizes,
  }) async {
    final aliasName = match.rawDescription.trim();
    if (aliasName.isEmpty) {
      throw StateError('La linea no tiene alias para guardar UOM.');
    }
    final ingestion = await getIngestionById(match.ingestionId);
    final tenantId = await _tenantService.getTenantId();
    if (tenantId == null) {
      throw StateError('No se pudo obtener tenant_id.');
    }

    dynamic existingQuery = _client
        .from('document_product_aliases')
        .select()
        .eq('tenant_id', tenantId)
        .eq('product_id', product.id)
        .eq('alias', aliasName);
    if (ingestion?.supplierId != null && ingestion!.supplierId!.isNotEmpty) {
      existingQuery = existingQuery.eq('supplier_id', ingestion.supplierId!);
    }
    final existingRows = List<Map<String, dynamic>>.from(
      (await existingQuery.limit(1)) as List,
    );
    final existing = existingRows.isEmpty ? null : existingRows.first;

    final existingAlias = product.vendorNames
        .where(
          (alias) => alias.name.trim().toLowerCase() == aliasName.toLowerCase(),
        )
        .cast<DocumentProductVendorAlias?>()
        .firstWhere(
          (alias) => alias != null,
          orElse: () => null,
        );

    await saveMappingAlias(
      id: existing?['id']?.toString(),
      productId: product.id,
      supplierId: ingestion?.supplierId,
      supplierName: existing?['supplier_name']?.toString() ??
          existingAlias?.supplier ??
          ingestion?.displaySupplierName,
      alias: aliasName,
      supplierCode: existing?['supplier_code']?.toString() ??
          existingAlias?.supplierCode ??
          product.supplierCode,
      method: existing?['method']?.toString() ??
          existingAlias?.method ??
          (ingestion == null
              ? null
              : _methodForSourceType(ingestion.sourceType).name),
      isPrimary:
          existing?['is_primary'] as bool? ?? existingAlias?.isPrimary ?? false,
      packSizes: packSizes,
      impuestosAdicionales: existingAlias?.impuestosAdicionales ??
          const <DocumentProductTaxRule>[],
      otrosCostos:
          existingAlias?.otrosCostos ?? const <DocumentProductOtherCost>[],
    );
  }

  Future<DocumentPurchaseDraftResult> createPurchaseDraftFromIngestion(
    String ingestionId,
  ) async {
    await buildErpOutputForIngestion(ingestionId);
    final ingestion = await getIngestionById(ingestionId);
    if (ingestion == null) throw StateError('No se encontro la ingesta.');
    if (ingestion.linkedPurchaseInvoiceId != null) {
      return DocumentPurchaseDraftResult(
        invoiceId: ingestion.linkedPurchaseInvoiceId!,
        invoiceNumber:
            ingestion.documentNumber ?? ingestion.displayDocumentNumber,
        itemCount: ingestion.lineCount,
        unmatchedCount: 0,
      );
    }

    final tenantId = await _tenantService.getTenantId();
    if (tenantId == null) throw StateError('No se pudo obtener tenant_id.');

    final matches = await listLineMatchesForIngestion(ingestionId);
    final matchesByLine = {
      for (final match in matches) match.lineIndex: match,
    };
    final matchedProductIds = matches
        .map((match) => match.matchedProductId)
        .whereType<String>()
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList(growable: false);
    final productsById = await _loadProductsById(matchedProductIds);

    final lines = ingestion.lines;
    final items = <Map<String, dynamic>>[];
    var unmatchedCount = 0;
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final match = matchesByLine[i];
      final product = match?.matchedProductId == null
          ? null
          : productsById[match!.matchedProductId];
      if (product == null) unmatchedCount++;

      final quantity = _firstNumber(line, const [
            'quantity',
            'Cantidad',
            'cantidad',
            'qty',
          ]) ??
          1;
      final unitCost = _firstNumber(line, const [
            'unit_price',
            'Unit Price',
            'precio_unitario',
            'Precio Unitario',
            'price',
            'cost',
          ]) ??
          _lineUnitCostFromTotal(line, quantity) ??
          (product?['cost'] as num?)?.toDouble() ??
          0;
      final description = _bestLineDescription(line, null);

      items.add({
        'product_id': product?['id']?.toString() ?? '',
        'product_name': product?['name']?.toString() ?? description,
        'product_sku': product?['sku']?.toString() ?? _cleanText(line['sku']),
        'description': description,
        'purchase_treatment':
            product?['purchase_treatment']?.toString() ?? 'inventory',
        'quantity': quantity,
        'unit_cost': unitCost,
        'discount': _firstNumber(line, const [
              'discount_amount',
              'Descuento',
              'descuento',
            ]) ??
            0,
        'iva_rate': 0.19,
        'created_at': DateTime.now().toUtc().toIso8601String(),
      });
    }

    final total = ingestion.documentTotal ?? _sumLineTotals(lines, items);
    final net = total > 0 ? total / 1.19 : _sumItemSubtotal(items);
    final tax = total > 0 ? total - net : 0;
    final invoiceNumber =
        await _numberGenerationService.nextPurchaseInvoiceNumber();

    final inserted = await _databaseService.insert('purchase_invoices', {
      'tenant_id': tenantId,
      'invoice_number': invoiceNumber,
      'supplier_id': ingestion.supplierId,
      'supplier_name': ingestion.displaySupplierName,
      'supplier_rut': ingestion.supplierRut,
      'date':
          (ingestion.documentDate ?? DateTime.now()).toUtc().toIso8601String(),
      'reference': 'Documento OCR ${ingestion.displayDocumentNumber}',
      'notes':
          'Borrador creado desde DTE + OCR (${ingestion.sourceFilename ?? ingestion.id}).',
      'status': 'draft',
      'subtotal': net,
      'tax': tax,
      'total': total > 0 ? total : net + tax,
      'tax_treatment': 'tax_included',
      'net_amount': net,
      'balance': total > 0 ? total : net + tax,
      'supplier_invoice_number': ingestion.documentNumber,
      'supplier_invoice_date':
          ingestion.documentDate?.toUtc().toIso8601String(),
      'items': items,
      'additional_costs': const <Map<String, dynamic>>[],
    });

    final invoiceId = inserted['id']?.toString();
    if (invoiceId == null || invoiceId.isEmpty) {
      throw StateError('No se pudo crear la factura de compra.');
    }

    await _databaseService.update('document_ingestions', ingestionId, {
      'status': DocumentIngestionStatus.imported.name,
      'linked_purchase_invoice_id': invoiceId,
    });

    return DocumentPurchaseDraftResult(
      invoiceId: invoiceId,
      invoiceNumber: invoiceNumber,
      itemCount: items.length,
      unmatchedCount: unmatchedCount,
    );
  }

  Future<DocumentIngestion> buildErpOutputForIngestion(
    String ingestionId,
  ) async {
    final ingestion = await getIngestionById(ingestionId);
    if (ingestion == null) throw StateError('No se encontro la ingesta.');

    if (ingestion.supplierId == null) {
      return ingestion;
    }

    final supplierConfig = await getActiveSupplierConfig(
      supplierId: ingestion.supplierId!,
      erpId: ingestion.erpId,
      method: _methodForSourceType(ingestion.sourceType),
    );
    if (supplierConfig == null) return ingestion;

    final template = DocumentTemplateConfig.fromJson(
      supplierConfig.configJson,
    );

    var invoiceRows = ingestion.lines
        .map((row) => Map<String, dynamic>.from(row))
        .toList(growable: false);
    invoiceRows = _applyRowFilters(invoiceRows, template.rowFilters);
    final variableRows = await _applyVariables(
      invoiceRows,
      template.variables,
      template,
    );

    final matches = await listLineMatchesForIngestion(ingestionId);
    final matchesByLine = {
      for (final match in matches) match.lineIndex: match,
    };
    final matchedProductIds = matches
        .map((match) => match.matchedProductId)
        .whereType<String>()
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList(growable: false);
    final productsById = await _loadProductsById(matchedProductIds);

    final mappingRows = <Map<String, dynamic>>[];
    for (var index = 0; index < invoiceRows.length; index++) {
      final match = matchesByLine[index];
      final product = match?.matchedProductId == null
          ? null
          : productsById[match!.matchedProductId];
      mappingRows.add(
        _buildMappingProductContext(
          product: product,
          match: match,
          invoiceRow: invoiceRows[index],
          variableRow: index < variableRows.length
              ? variableRows[index]
              : invoiceRows[index],
          template: template,
          defaultSupplierName: ingestion.displaySupplierName,
          defaultMethod: _methodForSourceType(ingestion.sourceType).name,
        ),
      );
    }

    final erpOutput = _buildCanonicalErpOutputRows(
      invoiceRows: invoiceRows,
      mappingRows: mappingRows,
      variableRows: variableRows,
      template: template,
    );

    final normalized = Map<String, dynamic>.from(ingestion.normalizedPayload);
    normalized['erp_output'] = erpOutput;
    normalized['erp_output_built_at'] =
        DateTime.now().toUtc().toIso8601String();
    normalized['erp_output_source'] = 'post_matching';

    final row = await _databaseService.update(
      'document_ingestions',
      ingestionId,
      {
        'normalized_payload': normalized,
        'status': DocumentIngestionStatus.reviewed.name,
      },
    );
    return DocumentIngestion.fromJson(row);
  }

  List<Map<String, dynamic>> _buildCanonicalErpOutputRows({
    required List<Map<String, dynamic>> invoiceRows,
    required List<Map<String, dynamic>> mappingRows,
    required List<Map<String, dynamic>> variableRows,
    required DocumentTemplateConfig template,
  }) {
    final defaultRows = <Map<String, dynamic>>[];
    for (var index = 0; index < invoiceRows.length; index++) {
      final mappingRow =
          index < mappingRows.length ? mappingRows[index] : const {};

      defaultRows.add({
        'SKU': _cleanText(mappingRow['sku'] ?? mappingRow['SKU']),
        'Nombre Interno': _cleanText(
          mappingRow['name'] ??
              mappingRow['Nombre Interno'] ??
              mappingRow['nombre_interno'],
        ),
        'Cantidad': null,
        'Costo Unitario': null,
      });
    }

    final canonicalMappings = <DocumentColumnMapping>[];
    final seen = <String>{};
    for (final mapping in template.columnMappings) {
      final canonical = _canonicalErpColumn(mapping.erpColumn);
      if (canonical == null || !seen.add(canonical)) continue;
      canonicalMappings.add(DocumentColumnMapping(
        erpColumn: canonical,
        type: mapping.type,
        invoiceColumn: mapping.invoiceColumn,
        mappingColumn: mapping.mappingColumn,
        variableName: mapping.variableName,
        formula: mapping.formula,
        decimals: mapping.decimals,
      ));
    }
    if (canonicalMappings.isEmpty) return defaultRows;

    final overrideRows = _extractionEngine.buildOutputRows(
      rows: invoiceRows,
      template: DocumentTemplateConfig(
        name: template.name,
        fields: template.fields,
        showTable: template.showTable,
        columnOrder: template.columnOrder,
        postPrompt: template.postPrompt,
        columnConfig: template.columnConfig,
        rowFilters: const <DocumentRowFilter>[],
        matchingSource: template.matchingSource,
        uomSource: template.uomSource,
        thousandsSeparator: template.thousandsSeparator,
        decimalSeparator: template.decimalSeparator,
        variables: template.variables,
        columnMappings: canonicalMappings,
        totalValueColumns: template.totalValueColumns,
        matchingConfig: template.matchingConfig,
      ),
      mappingRows: mappingRows,
      variableRows: variableRows,
    );

    return defaultRows.asMap().entries.map((entry) {
      final index = entry.key;
      final row = Map<String, dynamic>.from(entry.value);
      final overrides =
          index < overrideRows.length ? overrideRows[index] : const {};
      for (final column in _canonicalErpColumns) {
        final value = overrides[column];
        if (_hasUsableOutputValue(value)) row[column] = value;
      }
      return row;
    }).toList(growable: false);
  }

  static const List<String> _canonicalErpColumns = [
    'SKU',
    'Nombre Interno',
    'Cantidad',
    'Costo Unitario',
  ];

  String? _canonicalErpColumn(String value) {
    final normalized = _normalizeOutputColumnKey(value);
    if (normalized == 'sku' ||
        normalized == 'codigo' ||
        normalized == 'productsku') {
      return 'SKU';
    }
    if (normalized == 'nombreinterno' ||
        normalized == 'internalname' ||
        normalized == 'itemname' ||
        normalized == 'name' ||
        normalized == 'nombre' ||
        normalized == 'productname' ||
        normalized == 'producto') {
      return 'Nombre Interno';
    }
    if (normalized == 'cantidad' ||
        normalized == 'quantity' ||
        normalized == 'qty') {
      return 'Cantidad';
    }
    if (normalized == 'costounitario' ||
        normalized == 'unitcost' ||
        normalized == 'unitprice' ||
        normalized == 'purchasecost' ||
        normalized == 'preciounitario' ||
        normalized == 'precio') {
      return 'Costo Unitario';
    }
    return null;
  }

  String _normalizeOutputColumnKey(String value) {
    const accents = {
      'á': 'a',
      'é': 'e',
      'í': 'i',
      'ó': 'o',
      'ú': 'u',
      'ñ': 'n',
    };
    var text = value.trim().toLowerCase();
    accents.forEach((from, to) {
      text = text.replaceAll(from, to);
    });
    return text.replaceAll(RegExp(r'[^a-z0-9]'), '');
  }

  bool _hasUsableOutputValue(dynamic value) {
    if (value == null) return false;
    if (value is String) {
      final trimmed = value.trim();
      return trimmed.isNotEmpty && !trimmed.startsWith('#');
    }
    if (value is num) return !value.isNaN && value.isFinite;
    return true;
  }

  Future<DocumentIngestion> createAndAnalyzeDocument({
    required Uint8List bytes,
    required String filename,
    required String mimeType,
    String? supplierId,
    String? erpId,
    String? supplierName,
    bool refreshMatches = false,
  }) async {
    try {
      final stopwatch = Stopwatch()..start();
      final sourceType = _resolveSourceType(filename, mimeType);
      final method = _methodForSourceType(sourceType);
      final supplierConfig = supplierId == null
          ? null
          : await getActiveSupplierConfig(
              supplierId: supplierId,
              erpId: erpId,
              method: method,
            );
      final template = supplierConfig == null
          ? null
          : DocumentTemplateConfig.fromJson(supplierConfig.configJson);

      final draftPayload = <String, dynamic>{
        'source_type': sourceType.name,
        'status': DocumentIngestionStatus.draft.name,
        'supplier_id': supplierId,
        'supplier_name': supplierName,
        'source_filename': filename,
        'source_mime_type': mimeType,
        'analysis_model': geminiModel,
      };
      if (erpId != null && erpId.isNotEmpty) {
        draftPayload['erp_id'] = erpId;
      }
      if (supplierConfig?.id != null) {
        draftPayload['extraction_config_id'] = supplierConfig!.id;
      }
      final draftRow = await _databaseService.insert(
        'document_ingestions',
        draftPayload,
      );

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
        final geminiStopwatch = Stopwatch()..start();
        final analysis = await _analyzeWithGemini(
          bytes: bytes,
          filename: filename,
          mimeType: mimeType,
          sourceType: sourceType,
          template: template,
        );
        debugPrint(
          '[DocumentIntelligence] Gemini OCR ${geminiStopwatch.elapsedMilliseconds}ms',
        );

        final templateStopwatch = Stopwatch()..start();
        final normalized = await _applyTemplateToAnalysis(analysis, template);
        debugPrint(
          '[DocumentIntelligence] Template transform ${templateStopwatch.elapsedMilliseconds}ms',
        );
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

        if (refreshMatches) {
          final matchingStopwatch = Stopwatch()..start();
          await _replaceLineMatches(
            ingestionId: ingestionId,
            lines: lines,
            supplierId: supplierId,
            method: method,
            template: template,
          );
          debugPrint(
            '[DocumentIntelligence] Initial matching ${matchingStopwatch.elapsedMilliseconds}ms',
          );
        }

        debugPrint(
          '[DocumentIntelligence] Full analyze ${stopwatch.elapsedMilliseconds}ms',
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

  Future<void> refreshLineMatchesForIngestion(String ingestionId) async {
    final ingestion = await getIngestionById(ingestionId);
    if (ingestion == null) throw StateError('No se encontro la ingesta.');

    SupplierDocumentConfig? supplierConfig;
    if (ingestion.supplierId != null) {
      supplierConfig = await getActiveSupplierConfig(
        supplierId: ingestion.supplierId!,
        erpId: ingestion.erpId,
        method: _methodForSourceType(ingestion.sourceType),
      );
    }
    final template = supplierConfig == null
        ? null
        : DocumentTemplateConfig.fromJson(supplierConfig.configJson);
    final stopwatch = Stopwatch()..start();
    await _replaceLineMatches(
      ingestionId: ingestionId,
      lines: ingestion.lines,
      supplierId: ingestion.supplierId,
      method: _methodForSourceType(ingestion.sourceType),
      template: template,
    );
    debugPrint(
      '[DocumentIntelligence] Deferred matching ${stopwatch.elapsedMilliseconds}ms',
    );
  }

  Future<DocumentIngestion> updateIngestionLines({
    required String ingestionId,
    required List<Map<String, dynamic>> lines,
  }) async {
    final ingestion = await getIngestionById(ingestionId);
    if (ingestion == null) throw StateError('No se encontro la ingesta.');

    final normalized = Map<String, dynamic>.from(ingestion.normalizedPayload);
    final columns = _collectColumns(lines);
    normalized['lines'] = lines;
    normalized['table'] = {
      'headers': columns,
      'rows': lines
          .map(
            (line) =>
                columns.map((column) => line[column]).toList(growable: false),
          )
          .toList(growable: false),
    };
    normalized['erp_output'] = const <Map<String, dynamic>>[];
    normalized['erp_output_source'] = 'pending_matching';

    final row = await _databaseService.update(
      'document_ingestions',
      ingestionId,
      {
        'normalized_payload': normalized,
        'line_count': lines.length,
      },
    );
    try {
      await _databaseService.deleteWhere(
        'document_line_matches',
        'ingestion_id',
        ingestionId,
      );
    } catch (error) {
      debugPrint(
        '[DocumentIntelligence] Could not clear stale matches: $error',
      );
    }
    return DocumentIngestion.fromJson(row);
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

  Future<String?> createSourceFileSignedUrl(DocumentIngestion ingestion) async {
    final path = ingestion.storagePath?.trim();
    if (path == null || path.isEmpty) return null;
    return _client.storage.from(storageBucket).createSignedUrl(path, 3600);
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

  Future<List<dynamic>> _extractVariableWithGemini(
    DocumentExtractionVariable variable,
    List<Map<String, dynamic>> rows,
  ) async {
    if (rows.isEmpty) return const <dynamic>[];

    final payloadRows = rows.asMap().entries.map((entry) {
      final index = entry.key;
      final row = entry.value;
      final sourceColumn = variable.sourceColumn;
      final sourceValue = sourceColumn == null || sourceColumn.trim().isEmpty
          ? row
          : row[sourceColumn];
      return {
        'index': index,
        'source': sourceValue,
        'row': row,
      };
    }).toList(growable: false);

    final examplesText = variable.examples.isEmpty
        ? ''
        : '\nEjemplos:\n${variable.examples.map((example) => '- input: ${example.input}\n  output: ${example.output}').join('\n')}';

    final response = await _geminiProxyService.generateContent(
      model: geminiModel,
      contents: [
        {
          'role': 'user',
          'parts': [
            {
              'text': '''
Extrae una variable por fila y responde SOLO JSON valido.

Variable:
- nombre: ${variable.name}
- tipo: ${variable.type}
- metodo: ${variable.method}
- prompt: ${variable.prompt ?? ''}
- sourceColumn: ${variable.sourceColumn ?? '(fila completa)'}$examplesText

Responde exactamente con esta forma:
{
  "values": [
    { "index": 0, "value": "..." }
  ]
}

Si una fila no tiene valor, usa string vacio.
No inventes datos.

Filas:
${jsonEncode(payloadRows)}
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
      throw StateError('Gemini devolvio una variable no JSON.');
    }

    final decoded = jsonDecode(jsonText);
    if (decoded is! Map<String, dynamic>) {
      throw StateError('Gemini devolvio un formato inesperado para variable.');
    }

    final rawValues = decoded['values'];
    final values = List<dynamic>.filled(rows.length, '');
    if (rawValues is List) {
      for (final entry in rawValues.whereType<Map>()) {
        final index = (entry['index'] as num?)?.toInt();
        if (index == null || index < 0 || index >= values.length) continue;
        values[index] = entry['value'];
      }
    }
    return values;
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

    SupplierDocumentConfig? supplierConfig;
    if (ingestion.supplierId != null) {
      supplierConfig = await getActiveSupplierConfig(
        supplierId: ingestion.supplierId!,
        erpId: ingestion.erpId,
        method: _methodForSourceType(ingestion.sourceType),
      );
    }
    final template = supplierConfig == null
        ? null
        : DocumentTemplateConfig.fromJson(supplierConfig.configJson);

    await _replaceLineMatches(
      ingestionId: ingestionId,
      lines: verifiedLines,
      supplierId: ingestion.supplierId,
      method: _methodForSourceType(ingestion.sourceType),
      template: template,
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
        ? 'No hay plantilla guardada. Descubre encabezado y tabla de items dinamicamente.'
        : '''
Plantilla guardada:
${jsonEncode(template.toJson())}

Reglas de plantilla:
- extrae los campos de "fields" al objeto header usando key/label
- si "show_table" es true, extrae la tabla principal de items como columnas visibles
- columnas esperadas para "lines": ${_configuredInvoiceColumns(template).join(', ')}
- usa esas columnas EXACTAS y en ese orden cuando sea posible
- si una columna no tiene valor para una fila, usa string vacio; no muevas valores a otra columna
- si aparece una columna nueva importante, agregala al final
- aplica "post_prompt" como instruccion extra
- para variables con method "ai", extrae el valor por linea si corresponde y agregalo a la linea con el nombre de variable
- no apliques row_filters; el ERP los aplicara despues para evitar perder datos antes de guardar raw_payload
''';

    return '''
Analiza este $sourceLabel y devuelve SOLO JSON valido.

Objetivo:
- extraer encabezado del documento
- extraer la tabla visible de lineas de detalle
- dejar la tabla lista para revisar como en Test-2

Reglas:
- responde SOLO JSON, sin markdown, sin comentario extra
- usa null cuando un dato no exista
- no inventes SKU ni proveedores
- conserva los nombres de columnas visibles/configuradas
- cada objeto dentro de "lines" es UNA FILA de la tabla visible
- no devuelvas un JSON anidado confuso dentro de cada fila
- no mezcles encabezado con lineas
- no saltes, unas, ni reordenes columnas; si no hay valor, usa string vacio
- lee cada columna de arriba hacia abajo y luego arma las filas
- para montos puedes usar numeros o texto tal como aparece si contiene separadores chilenos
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

  List<String> _configuredInvoiceColumns(DocumentTemplateConfig? template) {
    if (template == null) return const <String>[];
    final fromOrder = template.columnOrder
        .where((column) => column.trim().isNotEmpty)
        .toList(growable: false);
    if (fromOrder.isNotEmpty) return fromOrder;

    final fromColumnConfig = template.columnConfig.columns
        .where((column) => column.selected)
        .map((column) => column.newName.trim().isNotEmpty
            ? column.newName
            : column.originalName)
        .where((column) => column.trim().isNotEmpty)
        .toList(growable: false);
    if (fromColumnConfig.isNotEmpty) return fromColumnConfig;

    final fromMappings = template.columnMappings
        .where((mapping) => mapping.type == 'invoice')
        .map((mapping) => mapping.invoiceColumn ?? '')
        .where((column) => column.trim().isNotEmpty)
        .toSet()
        .toList(growable: false);
    return fromMappings;
  }

  Future<Map<String, dynamic>> _applyTemplateToAnalysis(
    Map<String, dynamic> analysis,
    DocumentTemplateConfig? template,
  ) async {
    final header = _coerceMap(analysis['header']);
    var lines = _coerceListOfMaps(analysis['lines']);

    if (template != null) {
      lines = _applyRowFilters(lines, template.rowFilters);
      lines = await _applyVariables(lines, template.variables, template);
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
      'erp_output': const <Map<String, dynamic>>[],
      'erp_output_source': 'pending_matching',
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

  Future<List<Map<String, dynamic>>> _applyVariables(
    List<Map<String, dynamic>> rows,
    List<DocumentExtractionVariable> variables,
    DocumentTemplateConfig template,
  ) async {
    if (variables.isEmpty) return rows;
    return _extractionEngine.applyVariables(
      rows: rows,
      template: template,
      aiExtractor: _extractVariableWithGemini,
    );
  }

  List<Map<String, dynamic>> _applyColumnConfig(
    List<Map<String, dynamic>> rows,
    DocumentColumnConfig columnConfig,
  ) {
    return _extractionEngine.applyColumnConfig(rows, columnConfig);
  }

  List<String> _collectColumns(List<Map<String, dynamic>> rows) {
    return _extractionEngine.collectColumns(rows);
  }

  Future<void> _replaceLineMatches({
    required String ingestionId,
    required List<Map<String, dynamic>> lines,
    required SupplierDocumentMethod method,
    String? supplierId,
    DocumentTemplateConfig? template,
  }) async {
    try {
      final matchingConfig = await getMatchingConfig(
        overrides: template?.matchingConfig,
      );
      final productContext = await _loadMatchContext(
        supplierId: supplierId,
        method: method,
      );
      await _databaseService.deleteWhere(
        'document_line_matches',
        'ingestion_id',
        ingestionId,
      );
      for (var i = 0; i < lines.length; i++) {
        final row = lines[i];
        final description = _bestLineDescription(row, template?.matchingColumn);
        if (description.trim().isEmpty) continue;
        final review = _scoreLineMatch(
          description: description,
          context: productContext,
          config: matchingConfig,
        );
        final best = review.bestCandidate;
        await _databaseService.insert('document_line_matches', {
          'ingestion_id': ingestionId,
          'line_index': i,
          'raw_description': description,
          'raw_line': row,
          'normalized_line': row,
          'candidate_product_ids': review.candidates
              .map((candidate) => candidate.product.id)
              .toList(growable: false),
          'matched_product_id':
              review.decision == 'auto' ? best?.product.id : null,
          'match_score': review.decision == 'auto' ? best?.score : null,
          'resolution_status':
              review.decision == 'auto' ? 'matched' : 'unmatched',
          'resolution_notes': review.decision == 'auto'
              ? 'Auto-match por reglas OCR'
              : review.candidates.isEmpty
                  ? 'Sin candidatos'
                  : 'Pendiente de revision',
          'resolved_at': review.decision == 'auto'
              ? DateTime.now().toUtc().toIso8601String()
              : null,
        });
      }
    } catch (error) {
      debugPrint('⚠️ [DocumentIntelligence] Failed to refresh matches: $error');
    }
  }

  Future<bool> _shouldAutoSaveAlias(DocumentLineMatch match) async {
    final ingestion = await getIngestionById(match.ingestionId);
    if (ingestion == null || ingestion.supplierId == null) {
      final config = await getMatchingConfig();
      return config.autoSaveAliasOnManualConfirm;
    }
    final supplierConfig = await getActiveSupplierConfig(
      supplierId: ingestion.supplierId!,
      erpId: ingestion.erpId,
      method: _methodForSourceType(ingestion.sourceType),
    );
    final template = supplierConfig == null
        ? const DocumentTemplateConfig()
        : DocumentTemplateConfig.fromJson(supplierConfig.configJson);
    final config = await getMatchingConfig(overrides: template.matchingConfig);
    return config.autoSaveAliasOnManualConfirm;
  }

  Future<List<DocumentLineMatchReview>> _buildLineMatchReviews(
    List<DocumentLineMatch> matches,
  ) async {
    if (matches.isEmpty) return const <DocumentLineMatchReview>[];

    final ingestionIds = matches
        .map((match) => match.ingestionId)
        .toSet()
        .toList(growable: false);
    final ingestions = <String, DocumentIngestion>{};
    for (final ingestionId in ingestionIds) {
      final ingestion = await getIngestionById(ingestionId);
      if (ingestion != null) {
        ingestions[ingestionId] = ingestion;
      }
    }

    final contexts = <String, _DocumentMatchContext>{};
    final configs = <String, DocumentMatchingConfig>{};
    final reviews = <DocumentLineMatchReview>[];

    for (final match in matches) {
      final ingestion = ingestions[match.ingestionId];
      final contextKey =
          '${ingestion?.supplierId ?? ''}|${ingestion?.sourceType.name ?? 'image'}';
      final context = contexts.putIfAbsent(
        contextKey,
        () => _DocumentMatchContext.empty(),
      );
      if (context.isEmpty && ingestion != null) {
        contexts[contextKey] = await _loadMatchContext(
          supplierId: ingestion.supplierId,
          method: _methodForSourceType(ingestion.sourceType),
        );
      }

      final configKey =
          '${ingestion?.supplierId ?? ''}|${ingestion?.erpId ?? ''}|${ingestion?.sourceType.name ?? 'image'}';
      if (!configs.containsKey(configKey)) {
        Map<String, dynamic>? overrides;
        if (ingestion?.supplierId != null &&
            ingestion?.erpId != null &&
            ingestion!.erpId!.isNotEmpty) {
          final supplierConfig = await getActiveSupplierConfig(
            supplierId: ingestion.supplierId!,
            erpId: ingestion.erpId,
            method: _methodForSourceType(ingestion.sourceType),
          );
          if (supplierConfig != null) {
            overrides =
                DocumentTemplateConfig.fromJson(supplierConfig.configJson)
                    .matchingConfig;
          }
        }
        configs[configKey] = await getMatchingConfig(overrides: overrides);
      }

      reviews.add(
        _scoreLineMatch(
          description: match.rawDescription,
          context: contexts[contextKey] ?? _DocumentMatchContext.empty(),
          config: configs[configKey] ?? const DocumentMatchingConfig(),
          persistedMatch: match,
        ),
      );
    }

    return reviews;
  }

  Future<_DocumentMatchContext> _loadMatchContext({
    String? supplierId,
    required SupplierDocumentMethod method,
  }) async {
    final productRows =
        await _databaseService.select('products', fetchAll: true);
    final products = productRows
        .map(DocumentProductCandidate.fromJson)
        .where((product) => product.id.isNotEmpty && product.dteMappingEnabled)
        .toList(growable: false);

    dynamic aliasQuery = _client.from('document_product_aliases').select();
    if (supplierId != null && supplierId.isNotEmpty) {
      aliasQuery = aliasQuery.eq('supplier_id', supplierId);
    }
    final aliasRows = List<Map<String, dynamic>>.from(
      (await aliasQuery) as List,
    ).where((row) {
      final aliasMethod = row['method']?.toString();
      return aliasMethod == null ||
          aliasMethod.isEmpty ||
          aliasMethod == method.name;
    }).toList(growable: false);

    final aliasesByProduct = <String, List<_DocumentProductAlias>>{};
    void addAlias(
      String productId,
      String aliasValue, {
      String? supplierCode,
    }) {
      final normalized = aliasValue.trim();
      if (productId.isEmpty || normalized.isEmpty) return;
      final entries = aliasesByProduct.putIfAbsent(
          productId, () => <_DocumentProductAlias>[]);
      final exists = entries.any(
        (entry) => entry.alias.toLowerCase() == normalized.toLowerCase(),
      );
      if (exists) return;
      entries.add(
        _DocumentProductAlias(
          alias: normalized,
          supplierCode: supplierCode,
        ),
      );
    }

    for (final product in products) {
      for (final alias in product.vendorNames) {
        final aliasMethod = alias.method.trim().toLowerCase();
        if (aliasMethod.isNotEmpty && aliasMethod != method.name) continue;
        addAlias(
          product.id,
          alias.name,
          supplierCode: product.supplierCode,
        );
      }
    }

    for (final row in aliasRows) {
      final productId = row['product_id']?.toString();
      final alias = row['alias']?.toString().trim() ?? '';
      if (productId == null || productId.isEmpty || alias.isEmpty) continue;
      addAlias(
        productId,
        alias,
        supplierCode: row['supplier_code']?.toString(),
      );
    }

    return _DocumentMatchContext(
      products: products,
      aliasesByProduct: aliasesByProduct,
    );
  }

  DocumentLineMatchReview _scoreLineMatch({
    required String description,
    required _DocumentMatchContext context,
    required DocumentMatchingConfig config,
    DocumentLineMatch? persistedMatch,
  }) {
    final candidates = <DocumentMatchCandidate>[];
    final productsById = <String, DocumentProductCandidate>{
      for (final product in context.products) product.id: product,
    };

    for (final product in context.products) {
      DocumentMatchCandidate? best;

      if (config.includeProductName) {
        final score = _matchingEngine.score(
          invoiceName: description,
          candidateName: product.name,
          config: config,
        );
        best = DocumentMatchCandidate(
          product: product.copyWith(
            matchLabel: product.name,
            matchSource: 'product_name',
          ),
          score: score.score,
          sourceLabel: 'Nombre producto',
          exact: score.exact,
          numericConflict: score.numericConflict,
          unitConflict: score.unitConflict,
          autoBlocked: score.autoBlocked,
        );
      }

      if (config.includeVendorAliases) {
        for (final alias in context.aliasesByProduct[product.id] ??
            const <_DocumentProductAlias>[]) {
          final score = _matchingEngine.score(
            invoiceName: description,
            candidateName: alias.alias,
            config: config,
          );
          if (best == null || score.score > best.score) {
            best = DocumentMatchCandidate(
              product: product.copyWith(
                matchLabel: alias.alias,
                matchSource: 'vendor_alias',
              ),
              score: score.score,
              sourceLabel: 'Alias vendor',
              exact: score.exact,
              numericConflict: score.numericConflict,
              unitConflict: score.unitConflict,
              autoBlocked: score.autoBlocked,
            );
          }
        }
      }

      if (best != null && best.score > 0) {
        candidates.add(best);
      }
    }

    candidates.sort((left, right) {
      final scoreCompare = right.score.compareTo(left.score);
      if (scoreCompare != 0) return scoreCompare;
      return left.product.name.compareTo(right.product.name);
    });

    final limited = candidates.take(5).toList(growable: false);
    final best = limited.isEmpty ? null : limited.first;
    final second = limited.length > 1 ? limited[1] : null;
    final decision = best == null
        ? const DocumentMatchingDecision(decision: 'reject', gap: 0)
        : _matchingEngine.decide(
            bestScore: best.score,
            secondBestScore: second?.score ?? 0,
            autoBlocked: best.autoBlocked,
            config: config,
          );

    final match = persistedMatch ??
        DocumentLineMatch(
          id: '',
          ingestionId: '',
          lineIndex: 0,
          rawDescription: description,
          resolutionStatus:
              decision.decision == 'auto' ? 'matched' : 'unmatched',
          candidateProductIds:
              limited.map((candidate) => candidate.product.id).toList(),
          matchedProductId:
              decision.decision == 'auto' ? best?.product.id : null,
          matchScore: decision.decision == 'auto' ? best?.score : null,
        );

    return DocumentLineMatchReview(
      match: match,
      candidates: limited,
      decision: decision.decision,
      gap: decision.gap,
      matchedProduct: match.matchedProductId == null
          ? null
          : productsById[match.matchedProductId!],
    );
  }

  Map<String, dynamic> _mergeConfigMaps(
    Map<String, dynamic> base,
    Map<String, dynamic> overrides,
  ) {
    final merged = Map<String, dynamic>.from(base);
    overrides.forEach((key, value) {
      if (value is Map && merged[key] is Map) {
        merged[key] = _mergeConfigMaps(
          Map<String, dynamic>.from(merged[key] as Map),
          Map<String, dynamic>.from(value),
        );
      } else {
        merged[key] = value;
      }
    });
    return merged;
  }

  Future<void> _upsertProductAliasFromMatch({
    required DocumentLineMatch match,
    required DocumentProductCandidate product,
  }) async {
    final alias = match.rawDescription.trim();
    if (alias.isEmpty) return;
    try {
      final ingestion = await getIngestionById(match.ingestionId);
      final tenantId = await _tenantService.getTenantId();
      if (tenantId == null) return;
      dynamic existingQuery = _client
          .from('document_product_aliases')
          .select()
          .eq('tenant_id', tenantId)
          .eq('product_id', product.id)
          .eq('alias', alias);
      if (ingestion?.supplierId != null && ingestion!.supplierId!.isNotEmpty) {
        existingQuery = existingQuery.eq('supplier_id', ingestion.supplierId!);
      }
      final existingRows = List<Map<String, dynamic>>.from(
          (await existingQuery.limit(1)) as List);
      final existing = existingRows.isEmpty ? null : existingRows.first;

      await _client.from('document_product_aliases').upsert({
        'tenant_id': tenantId,
        'supplier_id': ingestion?.supplierId,
        'supplier_name': ingestion?.displaySupplierName,
        'product_id': product.id,
        'alias': alias,
        'supplier_code': product.supplierCode ?? product.sku,
        'method': ingestion == null
            ? null
            : _methodForSourceType(ingestion.sourceType).name,
        'pack_sizes': existing?['pack_sizes'] ??
            const <Map<String, dynamic>>[
              <String, dynamic>{
                'unitType': '',
                'quantity': null,
                'otrosCostos': <Map<String, dynamic>>[],
              },
            ],
        'impuestos_adicionales': existing?['impuestos_adicionales'] ??
            const <Map<String, dynamic>>[],
        'otros_costos':
            existing?['otros_costos'] ?? const <Map<String, dynamic>>[],
        'alias_payload': {
          'name': alias,
          'supplier': ingestion?.displaySupplierName ?? '',
          'method': ingestion == null
              ? ''
              : _methodForSourceType(ingestion.sourceType).name,
          'impuestosAdicionales': existing?['impuestos_adicionales'] ??
              const <Map<String, dynamic>>[],
          'packSizes': existing?['pack_sizes'] ??
              const <Map<String, dynamic>>[
                <String, dynamic>{
                  'unitType': '',
                  'quantity': null,
                  'otrosCostos': <Map<String, dynamic>>[],
                },
              ],
          'otrosCostos':
              existing?['otros_costos'] ?? const <Map<String, dynamic>>[],
        },
        'confidence': match.matchScore ?? 1,
        'source': 'manual_match',
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'tenant_id,supplier_id,product_id,alias');
      await _syncProductDteMappingCache(product.id);
    } catch (error) {
      debugPrint('⚠️ [DocumentIntelligence] Alias save skipped: $error');
    }
  }

  Future<void> _syncProductDteMappingCache(String productId) async {
    if (productId.isEmpty) return;
    final product = await _databaseService.selectById('products', productId);
    if (product == null) return;

    final aliasRows = List<Map<String, dynamic>>.from(
      (await _client
          .from('document_product_aliases')
          .select()
          .eq('product_id', productId)
          .eq('alias_type', 'vendor_name')) as List,
    );

    final existingAliases = product['dte_aliases'] is List
        ? List<Map<String, dynamic>>.from(
            (product['dte_aliases'] as List)
                .whereType<Map>()
                .map((item) => Map<String, dynamic>.from(item)),
          )
        : <Map<String, dynamic>>[];

    final dteAliases = <Map<String, dynamic>>[];
    final aliasKeys = <String>{};
    void addAlias(Map<String, dynamic> alias) {
      final name = alias['name']?.toString().trim() ??
          alias['alias']?.toString().trim() ??
          '';
      if (name.isEmpty) return;
      final key = [
        _normalizeDteKey(name),
        alias['supplierId']?.toString() ??
            alias['supplier_id']?.toString() ??
            '',
        alias['supplier']?.toString().toLowerCase() ??
            alias['supplier_name']?.toString().toLowerCase() ??
            '',
        alias['method']?.toString().toLowerCase() ?? '',
      ].join('|');
      if (!aliasKeys.add(key)) return;
      dteAliases.add({
        'id': alias['id']?.toString(),
        'name': name,
        'supplierId':
            alias['supplierId']?.toString() ?? alias['supplier_id']?.toString(),
        'supplier':
            alias['supplier']?.toString() ?? alias['supplier_name']?.toString(),
        'supplierCode': alias['supplierCode']?.toString() ??
            alias['supplier_code']?.toString(),
        'method': alias['method']?.toString() ?? '',
        'isPrimary': alias['isPrimary'] as bool? ??
            alias['is_primary'] as bool? ??
            false,
        'packSizes': alias['packSizes'] ?? alias['pack_sizes'] ?? const [],
      }..removeWhere((_, value) => value == null));
    }

    for (final alias in existingAliases) {
      addAlias(alias);
    }
    for (final row in aliasRows) {
      final payload = row['alias_payload'];
      if (payload is Map) {
        addAlias(Map<String, dynamic>.from(payload));
      } else {
        addAlias(row);
      }
    }

    final dtePackSizes = <Map<String, dynamic>>[];
    for (final alias in dteAliases) {
      final name = alias['name']?.toString() ?? '';
      final packSizes = alias['packSizes'];
      if (packSizes is! List) continue;
      for (final packSize in packSizes.whereType<Map>()) {
        dtePackSizes.add({
          'alias': name,
          ...Map<String, dynamic>.from(packSize),
        });
      }
    }

    await _databaseService.update('products', productId, {
      'dte_aliases': dteAliases,
      'dte_pack_sizes': dtePackSizes,
      'dte_match_key': _buildDteMatchKey([
        product['name'],
        product['sku'],
        product['barcode'],
        product['supplier_code'],
        product['supplier_name'],
        ...dteAliases.map((alias) => alias['name']),
      ]),
    });
  }

  static String _buildDteMatchKey(Iterable<Object?> values) {
    return values
        .where((value) => value != null)
        .map((value) => _normalizeDteKey(value.toString()))
        .where((value) => value.isNotEmpty)
        .join(' ');
  }

  static String _normalizeDteKey(String value) =>
      value.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();

  Map<String, dynamic> _buildMappingProductContext({
    required Map<String, dynamic>? product,
    required DocumentLineMatch? match,
    required Map<String, dynamic> invoiceRow,
    required Map<String, dynamic> variableRow,
    required DocumentTemplateConfig template,
    required String defaultSupplierName,
    required String defaultMethod,
  }) {
    final mapping = <String, dynamic>{
      'vendorSupplier': defaultSupplierName,
      'vendorMethod': defaultMethod,
    };
    if (product == null) return mapping;

    mapping.addAll(product);

    final configuredColumns = template.columnConfig.columns
        .where((column) => column.selected)
        .toList(growable: false);
    for (final column in configuredColumns) {
      final key = column.newName.trim().isNotEmpty
          ? column.newName
          : column.originalName;
      if (product.containsKey(column.originalName)) {
        mapping[key] = product[column.originalName];
      } else if (product.containsKey(key)) {
        mapping[key] = product[key];
      }
    }

    final aliases = _parseProductAliases(product);
    final matchedAlias = _findMatchedAlias(
      aliases,
      match?.rawDescription ?? '',
    );
    if (matchedAlias != null) {
      mapping['vendorName'] = matchedAlias.name;
      mapping['vendorSupplier'] = matchedAlias.supplier.trim().isEmpty
          ? defaultSupplierName
          : matchedAlias.supplier;
      mapping['vendorMethod'] = matchedAlias.method.trim().isEmpty
          ? defaultMethod
          : matchedAlias.method;
      mapping['vendorUoM'] = _resolveUomValue(
        invoiceRow: invoiceRow,
        variableRow: variableRow,
        template: template,
      );
      mapping['vendorPackSize'] = _resolveVendorPackSize(
        alias: matchedAlias,
        uomValue: mapping['vendorUoM']?.toString() ?? '',
        hasConfiguredUom: template.uomSource.invoiceColumn != null ||
            template.uomSource.variable != null,
      );
      for (final packSize in matchedAlias.packSizes) {
        if (packSize.unitType.trim().isNotEmpty) {
          mapping['vendorPackSize_${packSize.unitType}'] = packSize.quantity;
        }
      }
    }

    return mapping;
  }

  List<DocumentProductVendorAlias> _parseProductAliases(
    Map<String, dynamic> product,
  ) {
    final candidate = DocumentProductCandidate.fromJson(product);
    return candidate.vendorNames;
  }

  DocumentProductVendorAlias? _findMatchedAlias(
    List<DocumentProductVendorAlias> aliases,
    String invoiceName,
  ) {
    final target = _normalizeDteKey(invoiceName);
    if (target.isEmpty) return null;
    for (final alias in aliases) {
      if (_normalizeDteKey(alias.name) == target) return alias;
    }
    return aliases.isEmpty ? null : aliases.first;
  }

  String _resolveUomValue({
    required Map<String, dynamic> invoiceRow,
    required Map<String, dynamic> variableRow,
    required DocumentTemplateConfig template,
  }) {
    final invoiceColumn = template.uomSource.invoiceColumn;
    if (invoiceColumn != null && invoiceColumn.trim().isNotEmpty) {
      return invoiceRow[invoiceColumn]?.toString() ?? '';
    }
    final variable = template.uomSource.variable;
    if (variable != null && variable.trim().isNotEmpty) {
      return variableRow[variable]?.toString() ?? '';
    }
    return '';
  }

  double? _resolveVendorPackSize({
    required DocumentProductVendorAlias alias,
    required String uomValue,
    required bool hasConfiguredUom,
  }) {
    if (alias.packSizes.isEmpty) return hasConfiguredUom ? null : 1;
    if (hasConfiguredUom && uomValue.trim().isNotEmpty) {
      final target = uomValue.trim().toLowerCase();
      for (final packSize in alias.packSizes) {
        if (packSize.unitType.trim().toLowerCase() == target) {
          return packSize.quantity;
        }
      }
      return null;
    }
    return alias.packSizes.first.quantity ?? 1;
  }

  Future<Map<String, Map<String, dynamic>>> _loadProductsById(
    List<String> ids,
  ) async {
    if (ids.isEmpty) return const <String, Map<String, dynamic>>{};
    final rows = await _databaseService.select(
      'products',
      where: 'id',
      whereIn: ids,
      fetchAll: true,
    );
    return {
      for (final row in rows)
        if (row['id'] != null) row['id'].toString(): row,
    };
  }

  double? _firstNumber(Map<String, dynamic> row, List<String> keys) {
    for (final key in keys) {
      if (!row.containsKey(key)) continue;
      final value = _normalizeDouble(row[key]);
      if (value != null) return value;
    }
    return null;
  }

  double? _lineUnitCostFromTotal(Map<String, dynamic> row, double quantity) {
    if (quantity == 0) return null;
    final total = _firstNumber(row, const [
      'line_total',
      'Line Total',
      'total_linea',
      'Total',
      'total',
    ]);
    if (total == null) return null;
    return total / quantity;
  }

  double _sumLineTotals(
    List<Map<String, dynamic>> lines,
    List<Map<String, dynamic>> items,
  ) {
    var total = 0.0;
    for (var i = 0; i < lines.length; i++) {
      final explicit = _firstNumber(lines[i], const [
        'line_total',
        'Line Total',
        'total_linea',
        'Total',
        'total',
      ]);
      if (explicit != null) {
        total += explicit;
        continue;
      }
      final item = items[i];
      final quantity = (item['quantity'] as num?)?.toDouble() ?? 0;
      final unitCost = (item['unit_cost'] as num?)?.toDouble() ?? 0;
      final discount = (item['discount'] as num?)?.toDouble() ?? 0;
      total += (quantity * unitCost) - discount;
    }
    return total;
  }

  double _sumItemSubtotal(List<Map<String, dynamic>> items) {
    return items.fold<double>(0, (sum, item) {
      final quantity = (item['quantity'] as num?)?.toDouble() ?? 0;
      final unitCost = (item['unit_cost'] as num?)?.toDouble() ?? 0;
      final discount = (item['discount'] as num?)?.toDouble() ?? 0;
      return sum + (quantity * unitCost) - discount;
    });
  }

  String _formatLabel(String key) {
    return key
        .replaceAll('_', ' ')
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .map((part) => part[0].toUpperCase() + part.substring(1))
        .join(' ');
  }

  String _inferPrimaryColumn(List<String> columns) {
    final exact = columns.where(
      (column) => RegExp(r'^(sku|codigo|code|id)$', caseSensitive: false)
          .hasMatch(column),
    );
    return exact.isEmpty ? '' : exact.first;
  }

  String _inferNameColumn(List<String> columns, String primaryColumn) {
    final skip = {primaryColumn};
    final nameLike = columns.where(
      (column) =>
          !skip.contains(column) &&
          RegExp(r'name|nombre|descr|producto|product|item',
                  caseSensitive: false)
              .hasMatch(column),
    );
    if (nameLike.isNotEmpty) return nameLike.first;
    for (final column in columns) {
      if (!skip.contains(column)) return column;
    }
    return '';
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

  String _friendlySchemaError(PostgrestException error) {
    final rawMessage = error.message.toLowerCase();
    final missingDocumentSchema = error.code == 'PGRST205' &&
        (rawMessage.contains('document_ingestions') ||
            rawMessage.contains('document_ingestion_files') ||
            rawMessage.contains('supplier_document_configs') ||
            rawMessage.contains('document_line_matches') ||
            rawMessage.contains('document_intelligence_erps') ||
            rawMessage.contains('document_intelligence_vendor_profiles'));

    if (!missingDocumentSchema) {
      return error.message;
    }

    final projectUri = Uri.tryParse(SupabaseConfig.url);
    final projectRef = projectUri?.host.split('.').firstWhere(
            (part) => part.isNotEmpty,
            orElse: () => 'desconocido') ??
        'desconocido';

    return 'El módulo DTE + OCR Inteligente todavía no está desplegado en la base remota. '
        'Falta aplicar las migraciones `supabase/migrations/20260422_add_document_intelligence_module.sql` '
        'y `supabase/migrations/20260423113000_document_intelligence_test2_compat.sql` '
        'al proyecto Supabase `$projectRef`.';
  }
}

class _DocumentProductAlias {
  const _DocumentProductAlias({
    required this.alias,
    this.supplierCode,
  });

  final String alias;
  final String? supplierCode;
}

class _DocumentMatchContext {
  const _DocumentMatchContext({
    required this.products,
    required this.aliasesByProduct,
  });

  factory _DocumentMatchContext.empty() {
    return const _DocumentMatchContext(
      products: <DocumentProductCandidate>[],
      aliasesByProduct: <String, List<_DocumentProductAlias>>{},
    );
  }

  final List<DocumentProductCandidate> products;
  final Map<String, List<_DocumentProductAlias>> aliasesByProduct;

  bool get isEmpty => products.isEmpty && aliasesByProduct.isEmpty;
}
