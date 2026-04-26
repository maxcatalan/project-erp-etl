enum DocumentIngestionSourceType {
  image,
  pdf,
  xml,
}

enum DocumentIngestionStatus {
  draft,
  uploaded,
  analyzed,
  reviewed,
  imported,
  failed,
}

enum SupplierDocumentMethod {
  image,
  pdf,
  xml,
}

class DocumentIntelligenceReadinessCheck {
  const DocumentIntelligenceReadinessCheck({
    required this.label,
    required this.ok,
    required this.detail,
  });

  final String label;
  final bool ok;
  final String detail;
}

class DocumentIngestion {
  const DocumentIngestion({
    required this.id,
    required this.sourceType,
    required this.status,
    this.supplierId,
    this.erpId,
    this.supplierName,
    this.supplierRut,
    this.documentNumber,
    this.documentDate,
    this.documentTotal,
    this.currency = 'CLP',
    this.lineCount = 0,
    this.sourceFilename,
    this.sourceMimeType,
    this.storagePath,
    this.rawPayload = const <String, dynamic>{},
    this.normalizedPayload = const <String, dynamic>{},
    this.rawText,
    this.analysisModel,
    this.errorMessage,
    this.linkedPurchaseInvoiceId,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final DocumentIngestionSourceType sourceType;
  final DocumentIngestionStatus status;
  final String? supplierId;
  final String? erpId;
  final String? supplierName;
  final String? supplierRut;
  final String? documentNumber;
  final DateTime? documentDate;
  final double? documentTotal;
  final String currency;
  final int lineCount;
  final String? sourceFilename;
  final String? sourceMimeType;
  final String? storagePath;
  final Map<String, dynamic> rawPayload;
  final Map<String, dynamic> normalizedPayload;
  final String? rawText;
  final String? analysisModel;
  final String? errorMessage;
  final String? linkedPurchaseInvoiceId;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  factory DocumentIngestion.fromJson(Map<String, dynamic> json) {
    return DocumentIngestion(
      id: json['id'] as String,
      sourceType: DocumentIngestionSourceType.values.firstWhere(
        (value) => value.name == json['source_type'],
        orElse: () => DocumentIngestionSourceType.image,
      ),
      status: DocumentIngestionStatus.values.firstWhere(
        (value) => value.name == json['status'],
        orElse: () => DocumentIngestionStatus.draft,
      ),
      supplierId: json['supplier_id'] as String?,
      erpId: json['erp_id']?.toString(),
      supplierName: json['supplier_name'] as String?,
      supplierRut: json['supplier_rut'] as String?,
      documentNumber: json['document_number'] as String?,
      documentDate: json['document_date'] != null
          ? DateTime.tryParse(json['document_date'].toString())
          : null,
      documentTotal: (json['document_total'] as num?)?.toDouble(),
      currency: (json['currency'] as String?) ?? 'CLP',
      lineCount: json['line_count'] as int? ?? 0,
      sourceFilename: json['source_filename'] as String?,
      sourceMimeType: json['source_mime_type'] as String?,
      storagePath: json['storage_path'] as String?,
      rawPayload: json['raw_payload'] is Map
          ? Map<String, dynamic>.from(json['raw_payload'] as Map)
          : const <String, dynamic>{},
      normalizedPayload: json['normalized_payload'] is Map
          ? Map<String, dynamic>.from(json['normalized_payload'] as Map)
          : const <String, dynamic>{},
      rawText: json['raw_text'] as String?,
      analysisModel: json['analysis_model'] as String?,
      errorMessage: json['error_message'] as String?,
      linkedPurchaseInvoiceId: json['linked_purchase_invoice_id'] as String?,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString())
          : null,
      updatedAt: json['updated_at'] != null
          ? DateTime.tryParse(json['updated_at'].toString())
          : null,
    );
  }

  Map<String, dynamic> get header {
    final rawHeader = normalizedPayload['header'];
    if (rawHeader is Map) {
      return Map<String, dynamic>.from(rawHeader);
    }
    return const <String, dynamic>{};
  }

  List<Map<String, dynamic>> get lines {
    final rawLines = normalizedPayload['lines'];
    if (rawLines is! List) return const <Map<String, dynamic>>[];
    return rawLines
        .whereType<Map>()
        .map((line) => Map<String, dynamic>.from(line))
        .toList(growable: false);
  }

  String get displaySupplierName {
    final headerName = header['supplier_name']?.toString().trim();
    if (headerName != null && headerName.isNotEmpty) {
      return headerName;
    }
    return supplierName?.trim().isNotEmpty == true
        ? supplierName!.trim()
        : 'Proveedor sin detectar';
  }

  String get displayDocumentNumber {
    final headerNumber = header['document_number']?.toString().trim();
    if (headerNumber != null && headerNumber.isNotEmpty) {
      return headerNumber;
    }
    return documentNumber?.trim().isNotEmpty == true
        ? documentNumber!.trim()
        : 'Sin folio';
  }
}

class DocumentIngestionFile {
  const DocumentIngestionFile({
    required this.id,
    required this.ingestionId,
    required this.fileRole,
    required this.filename,
    required this.mimeType,
    this.storagePath,
    this.sizeBytes,
    this.createdAt,
  });

  final String id;
  final String ingestionId;
  final String fileRole;
  final String filename;
  final String mimeType;
  final String? storagePath;
  final int? sizeBytes;
  final DateTime? createdAt;

  factory DocumentIngestionFile.fromJson(Map<String, dynamic> json) {
    return DocumentIngestionFile(
      id: json['id'] as String,
      ingestionId: json['ingestion_id'] as String,
      fileRole: (json['file_role'] as String?) ?? 'source',
      filename: json['filename'] as String? ?? '',
      mimeType: json['mime_type'] as String? ?? 'application/octet-stream',
      storagePath: json['storage_path'] as String?,
      sizeBytes: json['size_bytes'] as int?,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString())
          : null,
    );
  }
}

class SupplierDocumentConfig {
  const SupplierDocumentConfig({
    required this.id,
    required this.supplierId,
    this.erpId,
    required this.method,
    required this.isActive,
    required this.configJson,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String supplierId;
  final String? erpId;
  final SupplierDocumentMethod method;
  final bool isActive;
  final Map<String, dynamic> configJson;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  factory SupplierDocumentConfig.fromJson(Map<String, dynamic> json) {
    return SupplierDocumentConfig(
      id: json['id'] as String,
      supplierId: json['supplier_id'] as String,
      erpId: json['erp_id']?.toString(),
      method: SupplierDocumentMethod.values.firstWhere(
        (value) => value.name == json['method'],
        orElse: () => SupplierDocumentMethod.image,
      ),
      isActive: json['is_active'] as bool? ?? true,
      configJson: json['config_json'] is Map
          ? Map<String, dynamic>.from(json['config_json'] as Map)
          : const <String, dynamic>{},
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString())
          : null,
      updatedAt: json['updated_at'] != null
          ? DateTime.tryParse(json['updated_at'].toString())
          : null,
    );
  }
}

class DocumentIntelligenceVendorMethod {
  const DocumentIntelligenceVendorMethod({
    this.outputColumns = const <String>[],
  });

  final List<String> outputColumns;

  factory DocumentIntelligenceVendorMethod.fromJson(Map<String, dynamic> json) {
    final rawColumns = json['outputColumns'] ?? json['output_columns'];
    return DocumentIntelligenceVendorMethod(
      outputColumns: rawColumns is List
          ? rawColumns.map((item) => item.toString()).toList(growable: false)
          : const <String>[],
    );
  }

  Map<String, dynamic> toJson() => {
        'outputColumns': outputColumns,
      };
}

class DocumentIntelligenceVendorProfile {
  const DocumentIntelligenceVendorProfile({
    required this.id,
    required this.supplierId,
    required this.name,
    this.invoiceName,
    this.rut,
    this.methods = const <String, DocumentIntelligenceVendorMethod>{},
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String supplierId;
  final String name;
  final String? invoiceName;
  final String? rut;
  final Map<String, DocumentIntelligenceVendorMethod> methods;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  factory DocumentIntelligenceVendorProfile.fromJson(
      Map<String, dynamic> json) {
    final rawMethods = json['methods'];
    return DocumentIntelligenceVendorProfile(
      id: json['id']?.toString() ?? '',
      supplierId: json['supplier_id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      invoiceName: json['invoice_name']?.toString(),
      rut: json['rut']?.toString(),
      methods: rawMethods is Map
          ? Map<String, DocumentIntelligenceVendorMethod>.fromEntries(
              rawMethods.entries.map(
                (entry) => MapEntry(
                  entry.key.toString(),
                  entry.value is Map
                      ? DocumentIntelligenceVendorMethod.fromJson(
                          Map<String, dynamic>.from(entry.value as Map),
                        )
                      : const DocumentIntelligenceVendorMethod(),
                ),
              ),
            )
          : const <String, DocumentIntelligenceVendorMethod>{},
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString())
          : null,
      updatedAt: json['updated_at'] != null
          ? DateTime.tryParse(json['updated_at'].toString())
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
        'supplierId': supplierId,
        'name': name,
        'invoiceName': invoiceName,
        'rut': rut,
        'methods': methods.map((key, value) => MapEntry(key, value.toJson())),
      };
}

class DocumentIntelligenceErpColumn {
  const DocumentIntelligenceErpColumn({
    required this.name,
    required this.order,
  });

  final String name;
  final int order;

  factory DocumentIntelligenceErpColumn.fromJson(Map<String, dynamic> json) {
    return DocumentIntelligenceErpColumn(
      name: json['name']?.toString() ?? '',
      order: (json['order'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'order': order,
      };
}

class DocumentIntelligenceErpProfile {
  const DocumentIntelligenceErpProfile({
    required this.id,
    required this.name,
    this.columns = const <DocumentIntelligenceErpColumn>[],
    this.isDefault = false,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String name;
  final List<DocumentIntelligenceErpColumn> columns;
  final bool isDefault;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  factory DocumentIntelligenceErpProfile.fromJson(Map<String, dynamic> json) {
    final rawColumns = json['columns'];
    return DocumentIntelligenceErpProfile(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      columns: rawColumns is List
          ? rawColumns
              .whereType<Map>()
              .map((item) => DocumentIntelligenceErpColumn.fromJson(
                    Map<String, dynamic>.from(item),
                  ))
              .toList(growable: false)
          : const <DocumentIntelligenceErpColumn>[],
      isDefault: json['is_default'] as bool? ?? false,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString())
          : null,
      updatedAt: json['updated_at'] != null
          ? DateTime.tryParse(json['updated_at'].toString())
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'columns': columns.map((column) => column.toJson()).toList(),
      };
}

class DocumentTemplateField {
  const DocumentTemplateField({
    required this.key,
    required this.label,
  });

  final String key;
  final String label;

  factory DocumentTemplateField.fromJson(Map<String, dynamic> json) {
    final key = (json['key'] ?? json['label'] ?? '').toString();
    return DocumentTemplateField(
      key: key,
      label: (json['label'] ?? key).toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'key': key,
        'label': label,
      };
}

class DocumentColumnRule {
  const DocumentColumnRule({
    required this.originalName,
    required this.newName,
    this.role,
    this.selected = true,
    this.isPrimaryKey = false,
    this.isNew = false,
  });

  final String originalName;
  final String newName;
  final String? role;
  final bool selected;
  final bool isPrimaryKey;
  final bool isNew;

  factory DocumentColumnRule.fromJson(Map<String, dynamic> json) {
    final originalName =
        (json['originalName'] ?? json['original_name'] ?? '').toString();
    return DocumentColumnRule(
      originalName: originalName,
      newName: (json['newName'] ?? json['new_name'] ?? originalName).toString(),
      role: json['role']?.toString(),
      selected: json['selected'] as bool? ?? true,
      isPrimaryKey: json['isPrimaryKey'] as bool? ??
          json['is_primary_key'] as bool? ??
          false,
      isNew: json['isNew'] as bool? ?? json['is_new'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
        'originalName': originalName,
        'newName': newName,
        'role': role,
        'selected': selected,
        'isPrimaryKey': isPrimaryKey,
        'isNew': isNew,
      };
}

class DocumentColumnConfig {
  const DocumentColumnConfig({
    this.columns = const <DocumentColumnRule>[],
    this.primaryKeyColumn = '',
    this.nameColumn = '',
  });

  final List<DocumentColumnRule> columns;
  final String primaryKeyColumn;
  final String nameColumn;

  factory DocumentColumnConfig.fromJson(Map<String, dynamic> json) {
    final rawColumns = json['columns'];
    return DocumentColumnConfig(
      columns: rawColumns is List
          ? rawColumns
              .whereType<Map>()
              .map((item) => DocumentColumnRule.fromJson(
                    Map<String, dynamic>.from(item),
                  ))
              .toList(growable: false)
          : const <DocumentColumnRule>[],
      primaryKeyColumn:
          (json['primaryKeyColumn'] ?? json['primary_key_column'] ?? '')
              .toString(),
      nameColumn: (json['nameColumn'] ?? json['name_column'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'columns': columns.map((column) => column.toJson()).toList(),
        'primaryKeyColumn': primaryKeyColumn,
        'nameColumn': nameColumn,
      };
}

class DocumentRowFilter {
  const DocumentRowFilter({
    required this.column,
    required this.condition,
    required this.value,
  });

  final String column;
  final String condition;
  final String value;

  factory DocumentRowFilter.fromJson(Map<String, dynamic> json) {
    return DocumentRowFilter(
      column: (json['column'] ?? '').toString(),
      condition: (json['condition'] ?? 'equals').toString(),
      value: (json['value'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'column': column,
        'condition': condition,
        'value': value,
      };
}

class DocumentTemplateSourceRef {
  const DocumentTemplateSourceRef({
    this.invoiceColumn,
    this.variable,
  });

  final String? invoiceColumn;
  final String? variable;

  bool get isEmpty =>
      (invoiceColumn == null || invoiceColumn!.trim().isEmpty) &&
      (variable == null || variable!.trim().isEmpty);

  factory DocumentTemplateSourceRef.fromJson(dynamic json) {
    if (json is String) {
      final trimmed = json.trim();
      if (trimmed.isEmpty) {
        return const DocumentTemplateSourceRef();
      }
      return DocumentTemplateSourceRef(invoiceColumn: trimmed);
    }
    if (json is! Map) {
      return const DocumentTemplateSourceRef();
    }
    return DocumentTemplateSourceRef(
      invoiceColumn:
          (json['invoiceColumn'] ?? json['invoice_column'])?.toString(),
      variable: json['variable']?.toString(),
    );
  }

  Map<String, dynamic>? toJsonOrNull() {
    if (isEmpty) return null;
    return {
      'invoiceColumn': invoiceColumn,
      'variable': variable,
    };
  }
}

class DocumentVariableExample {
  const DocumentVariableExample({
    this.input = '',
    this.output = '',
  });

  final String input;
  final String output;

  factory DocumentVariableExample.fromJson(Map<String, dynamic> json) {
    return DocumentVariableExample(
      input: (json['input'] ?? '').toString(),
      output: (json['output'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'input': input,
        'output': output,
      };
}

class DocumentVariableFallback {
  const DocumentVariableFallback({
    this.method = 'ai',
    this.prompt,
    this.regexPattern,
    this.sourceColumn,
    this.examples = const <DocumentVariableExample>[],
  });

  final String method;
  final String? prompt;
  final String? regexPattern;
  final String? sourceColumn;
  final List<DocumentVariableExample> examples;

  bool get isEmpty =>
      (prompt == null || prompt!.trim().isEmpty) &&
      (regexPattern == null || regexPattern!.trim().isEmpty) &&
      (sourceColumn == null || sourceColumn!.trim().isEmpty) &&
      examples.isEmpty;

  factory DocumentVariableFallback.fromJson(Map<String, dynamic> json) {
    final rawExamples = json['examples'];
    return DocumentVariableFallback(
      method: (json['method'] ?? 'ai').toString(),
      prompt: json['prompt']?.toString(),
      regexPattern: (json['regexPattern'] ?? json['regex_pattern'])?.toString(),
      sourceColumn: (json['sourceColumn'] ?? json['source_column'])?.toString(),
      examples: rawExamples is List
          ? rawExamples
              .whereType<Map>()
              .map((item) => DocumentVariableExample.fromJson(
                    Map<String, dynamic>.from(item),
                  ))
              .toList(growable: false)
          : const <DocumentVariableExample>[],
    );
  }

  Map<String, dynamic>? toJsonOrNull() {
    if (isEmpty) return null;
    return {
      'method': method,
      'prompt': prompt,
      'regexPattern': regexPattern,
      'sourceColumn': sourceColumn,
      'examples': examples.map((example) => example.toJson()).toList(),
    };
  }
}

class DocumentValueMapRule {
  const DocumentValueMapRule({
    this.key = '',
    this.value = '',
    this.matchType = 'exact',
  });

  final String key;
  final String value;
  final String matchType;

  factory DocumentValueMapRule.fromJson(Map<String, dynamic> json) {
    return DocumentValueMapRule(
      key: (json['key'] ?? '').toString(),
      value: (json['value'] ?? '').toString(),
      matchType:
          (json['matchType'] ?? json['match_type'] ?? 'exact').toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'key': key,
        'value': value,
        'matchType': matchType,
      };
}

class DocumentExtractionVariable {
  const DocumentExtractionVariable({
    required this.name,
    this.category = 'extracted',
    this.method = 'custom_numeric',
    this.type = 'text',
    this.active = true,
    this.numericValue,
    this.sourceColumn,
    this.regexPattern,
    this.prompt,
    this.formula,
    this.examples = const <DocumentVariableExample>[],
    this.fallback,
    this.valueMap = const <DocumentValueMapRule>[],
  });

  final String name;
  final String category;
  final String method;
  final String type;
  final bool active;
  final num? numericValue;
  final String? sourceColumn;
  final String? regexPattern;
  final String? prompt;
  final String? formula;
  final List<DocumentVariableExample> examples;
  final DocumentVariableFallback? fallback;
  final List<DocumentValueMapRule> valueMap;

  factory DocumentExtractionVariable.fromJson(Map<String, dynamic> json) {
    final rawValueMap = json['valueMap'] ?? json['value_map'];
    final rawExamples = json['examples'];
    return DocumentExtractionVariable(
      name: (json['name'] ?? '').toString(),
      category: (json['category'] ??
              ((json['method'] ?? 'custom_numeric') == 'custom_numeric'
                  ? 'custom_numeric'
                  : 'extracted'))
          .toString(),
      method:
          (json['method'] ?? json['category'] ?? 'custom_numeric').toString(),
      type: (json['type'] ?? 'text').toString(),
      active: json['active'] as bool? ?? true,
      numericValue: _parseNumericValue(
        json['numericValue'] ?? json['numeric_value'],
      ),
      sourceColumn: (json['sourceColumn'] ?? json['source_column'])?.toString(),
      regexPattern: (json['regexPattern'] ?? json['regex_pattern'])?.toString(),
      prompt: json['prompt']?.toString(),
      formula: json['formula']?.toString(),
      examples: rawExamples is List
          ? rawExamples
              .whereType<Map>()
              .map((item) => DocumentVariableExample.fromJson(
                    Map<String, dynamic>.from(item),
                  ))
              .toList(growable: false)
          : const <DocumentVariableExample>[],
      fallback: json['fallback'] is Map
          ? DocumentVariableFallback.fromJson(
              Map<String, dynamic>.from(json['fallback'] as Map),
            )
          : null,
      valueMap: rawValueMap is List
          ? rawValueMap
              .whereType<Map>()
              .map((item) => DocumentValueMapRule.fromJson(
                    Map<String, dynamic>.from(item),
                  ))
              .toList(growable: false)
          : const <DocumentValueMapRule>[],
    );
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'category': category,
        'method': method,
        'type': type,
        'active': active,
        'numericValue': numericValue,
        'sourceColumn': sourceColumn,
        'regexPattern': regexPattern,
        'prompt': prompt,
        'formula': formula,
        'examples': examples.map((example) => example.toJson()).toList(),
        'fallback': fallback?.toJsonOrNull(),
        'valueMap': valueMap.map((rule) => rule.toJson()).toList(),
      };

  static num? _parseNumericValue(dynamic value) {
    if (value == null) return null;
    if (value is num) return value;
    final text = value.toString().trim().replaceAll(',', '.');
    if (text.isEmpty) return null;
    return num.tryParse(text);
  }
}

class DocumentColumnMapping {
  const DocumentColumnMapping({
    required this.erpColumn,
    this.type = 'blank',
    this.invoiceColumn,
    this.mappingColumn,
    this.variableName,
    this.formula,
    this.decimals,
  });

  final String erpColumn;
  final String type;
  final String? invoiceColumn;
  final String? mappingColumn;
  final String? variableName;
  final String? formula;
  final int? decimals;

  factory DocumentColumnMapping.fromJson(Map<String, dynamic> json) {
    return DocumentColumnMapping(
      erpColumn: (json['erpColumn'] ?? json['erp_column'] ?? '').toString(),
      type: (json['type'] ?? 'blank').toString(),
      invoiceColumn:
          (json['invoiceColumn'] ?? json['invoice_column'])?.toString(),
      mappingColumn:
          (json['mappingColumn'] ?? json['mapping_column'])?.toString(),
      variableName: (json['variableName'] ?? json['variable_name'])?.toString(),
      formula: json['formula']?.toString(),
      decimals: (json['decimals'] as num?)?.toInt(),
    );
  }

  Map<String, dynamic> toJson() => {
        'erpColumn': erpColumn,
        'type': type,
        'invoiceColumn': invoiceColumn,
        'mappingColumn': mappingColumn,
        'variableName': variableName,
        'formula': formula,
        'decimals': decimals,
      };
}

class DocumentTemplateConfig {
  const DocumentTemplateConfig({
    this.name = '',
    this.fields = const <DocumentTemplateField>[],
    this.showTable = true,
    this.columnOrder = const <String>[],
    this.postPrompt = '',
    this.columnConfig = const DocumentColumnConfig(),
    this.rowFilters = const <DocumentRowFilter>[],
    this.matchingSource = const DocumentTemplateSourceRef(),
    this.uomSource = const DocumentTemplateSourceRef(),
    this.thousandsSeparator = '.',
    this.decimalSeparator = ',',
    this.variables = const <DocumentExtractionVariable>[],
    this.columnMappings = const <DocumentColumnMapping>[],
    this.totalValueColumns = const <String>[],
    this.matchingConfig = const <String, dynamic>{},
  });

  final String name;
  final List<DocumentTemplateField> fields;
  final bool showTable;
  final List<String> columnOrder;
  final String postPrompt;
  final DocumentColumnConfig columnConfig;
  final List<DocumentRowFilter> rowFilters;
  final DocumentTemplateSourceRef matchingSource;
  final DocumentTemplateSourceRef uomSource;
  final String thousandsSeparator;
  final String decimalSeparator;
  final List<DocumentExtractionVariable> variables;
  final List<DocumentColumnMapping> columnMappings;
  final List<String> totalValueColumns;
  final Map<String, dynamic> matchingConfig;

  String? get matchingColumn =>
      matchingSource.invoiceColumn ?? matchingSource.variable;
  String? get uomColumn => uomSource.invoiceColumn ?? uomSource.variable;

  factory DocumentTemplateConfig.fromJson(Map<String, dynamic> json) {
    final rawFields = json['fields'];
    final rawColumnOrder = json['col_order'] ?? json['column_order'];
    final rawRowFilters = json['row_filters'] ?? json['rowFilters'];
    final rawVariables = json['variables'];
    final rawColumnMappings = json['columnMappings'] ?? json['column_mappings'];
    final rawTotalValueColumns =
        json['totalValueColumns'] ?? json['total_value_columns'];
    return DocumentTemplateConfig(
      name: (json['name'] ?? '').toString(),
      fields: rawFields is List
          ? rawFields
              .whereType<Map>()
              .map((item) => DocumentTemplateField.fromJson(
                    Map<String, dynamic>.from(item),
                  ))
              .toList(growable: false)
          : const <DocumentTemplateField>[],
      showTable:
          json['show_table'] as bool? ?? json['showTable'] as bool? ?? true,
      columnOrder: rawColumnOrder is List
          ? rawColumnOrder
              .map((item) => item.toString())
              .toList(growable: false)
          : const <String>[],
      postPrompt: (json['post_prompt'] ?? json['postPrompt'] ?? '').toString(),
      columnConfig: DocumentColumnConfig.fromJson(
        json['column_config'] is Map
            ? Map<String, dynamic>.from(json['column_config'] as Map)
            : json['columnConfig'] is Map
                ? Map<String, dynamic>.from(json['columnConfig'] as Map)
                : const <String, dynamic>{},
      ),
      rowFilters: rawRowFilters is List
          ? rawRowFilters
              .whereType<Map>()
              .map((item) => DocumentRowFilter.fromJson(
                    Map<String, dynamic>.from(item),
                  ))
              .toList(growable: false)
          : const <DocumentRowFilter>[],
      matchingSource: DocumentTemplateSourceRef.fromJson(
        json['matchingColumn'] ?? json['matching_column'],
      ),
      uomSource: DocumentTemplateSourceRef.fromJson(
        json['uomMatchingColumn'] ??
            json['uom_matching_column'] ??
            json['uomColumn'] ??
            json['uom_column'],
      ),
      thousandsSeparator:
          (json['thousands_sep'] ?? json['thousandsSeparator'] ?? '.')
              .toString(),
      decimalSeparator:
          (json['decimal_sep'] ?? json['decimalSeparator'] ?? ',').toString(),
      variables: rawVariables is List
          ? rawVariables
              .whereType<Map>()
              .map((item) => DocumentExtractionVariable.fromJson(
                    Map<String, dynamic>.from(item),
                  ))
              .toList(growable: false)
          : const <DocumentExtractionVariable>[],
      columnMappings: rawColumnMappings is List
          ? rawColumnMappings
              .whereType<Map>()
              .map((item) => DocumentColumnMapping.fromJson(
                    Map<String, dynamic>.from(item),
                  ))
              .toList(growable: false)
          : const <DocumentColumnMapping>[],
      totalValueColumns: rawTotalValueColumns is List
          ? rawTotalValueColumns
              .map((item) => item.toString())
              .toList(growable: false)
          : const <String>[],
      matchingConfig: json['matchingConfig'] is Map
          ? Map<String, dynamic>.from(json['matchingConfig'] as Map)
          : json['matching_config'] is Map
              ? Map<String, dynamic>.from(json['matching_config'] as Map)
              : const <String, dynamic>{},
    );
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'fields': fields.map((field) => field.toJson()).toList(),
        'showTable': showTable,
        'columnOrder': columnOrder,
        'postPrompt': postPrompt,
        'columnConfig': columnConfig.toJson(),
        'rowFilters': rowFilters.map((filter) => filter.toJson()).toList(),
        'matchingColumn': matchingSource.toJsonOrNull(),
        'uomMatchingColumn': uomSource.toJsonOrNull(),
        'thousandsSeparator': thousandsSeparator,
        'decimalSeparator': decimalSeparator,
        'variables': variables.map((variable) => variable.toJson()).toList(),
        'columnMappings':
            columnMappings.map((mapping) => mapping.toJson()).toList(),
        'totalValueColumns': totalValueColumns,
        'matchingConfig': matchingConfig,
      };
}

class DocumentMatchingConfig {
  const DocumentMatchingConfig({
    this.ignoreCase = true,
    this.removeAccents = true,
    this.removePunctuation = true,
    this.collapseSpaces = true,
    this.normalizeUnits = true,
    this.normalizePackTokens = true,
    this.charSimilarityWeight = 0.6,
    this.tokenSimilarityWeight = 0.3,
    this.prefixSimilarityWeight = 0.1,
    this.exactBoost = 0.05,
    this.autoMatchThreshold = 0.95,
    this.reviewThreshold = 0.85,
    this.minGapToSecondBest = 0.04,
    this.blockAutoIfNumericConflict = true,
    this.blockAutoIfUnitConflict = true,
    this.numericConflictPenalty = 0.2,
    this.unitConflictPenalty = 0.2,
    this.autoSaveAliasOnManualConfirm = true,
    this.requireAdminForAliasSave = false,
    this.includeProductName = true,
    this.includeVendorAliases = true,
  });

  final bool ignoreCase;
  final bool removeAccents;
  final bool removePunctuation;
  final bool collapseSpaces;
  final bool normalizeUnits;
  final bool normalizePackTokens;
  final double charSimilarityWeight;
  final double tokenSimilarityWeight;
  final double prefixSimilarityWeight;
  final double exactBoost;
  final double autoMatchThreshold;
  final double reviewThreshold;
  final double minGapToSecondBest;
  final bool blockAutoIfNumericConflict;
  final bool blockAutoIfUnitConflict;
  final double numericConflictPenalty;
  final double unitConflictPenalty;
  final bool autoSaveAliasOnManualConfirm;
  final bool requireAdminForAliasSave;
  final bool includeProductName;
  final bool includeVendorAliases;

  factory DocumentMatchingConfig.fromJson(Map<String, dynamic>? json) {
    final raw = json ?? const <String, dynamic>{};
    final normalization = raw['normalization'] is Map
        ? Map<String, dynamic>.from(raw['normalization'] as Map)
        : const <String, dynamic>{};
    final scoring = raw['scoring'] is Map
        ? Map<String, dynamic>.from(raw['scoring'] as Map)
        : const <String, dynamic>{};
    final thresholds = raw['thresholds'] is Map
        ? Map<String, dynamic>.from(raw['thresholds'] as Map)
        : const <String, dynamic>{};
    final guardrails = raw['guardrails'] is Map
        ? Map<String, dynamic>.from(raw['guardrails'] as Map)
        : const <String, dynamic>{};
    final learning = raw['learning'] is Map
        ? Map<String, dynamic>.from(raw['learning'] as Map)
        : const <String, dynamic>{};
    final candidateSources = raw['candidateSources'] is Map
        ? Map<String, dynamic>.from(raw['candidateSources'] as Map)
        : raw['candidate_sources'] is Map
            ? Map<String, dynamic>.from(raw['candidate_sources'] as Map)
            : const <String, dynamic>{};

    return DocumentMatchingConfig(
      ignoreCase: normalization['ignoreCase'] as bool? ?? true,
      removeAccents: normalization['removeAccents'] as bool? ?? true,
      removePunctuation: normalization['removePunctuation'] as bool? ?? true,
      collapseSpaces: normalization['collapseSpaces'] as bool? ?? true,
      normalizeUnits: normalization['normalizeUnits'] as bool? ?? true,
      normalizePackTokens:
          normalization['normalizePackTokens'] as bool? ?? true,
      charSimilarityWeight:
          (scoring['charSimilarityWeight'] as num?)?.toDouble() ?? 0.6,
      tokenSimilarityWeight:
          (scoring['tokenSimilarityWeight'] as num?)?.toDouble() ?? 0.3,
      prefixSimilarityWeight:
          (scoring['prefixSimilarityWeight'] as num?)?.toDouble() ?? 0.1,
      exactBoost: (scoring['exactBoost'] as num?)?.toDouble() ?? 0.05,
      autoMatchThreshold:
          (thresholds['autoMatchThreshold'] as num?)?.toDouble() ?? 0.95,
      reviewThreshold:
          (thresholds['reviewThreshold'] as num?)?.toDouble() ?? 0.85,
      minGapToSecondBest:
          (thresholds['minGapToSecondBest'] as num?)?.toDouble() ?? 0.04,
      blockAutoIfNumericConflict:
          guardrails['blockAutoIfNumericConflict'] as bool? ?? true,
      blockAutoIfUnitConflict:
          guardrails['blockAutoIfUnitConflict'] as bool? ?? true,
      numericConflictPenalty:
          (guardrails['numericConflictPenalty'] as num?)?.toDouble() ?? 0.2,
      unitConflictPenalty:
          (guardrails['unitConflictPenalty'] as num?)?.toDouble() ?? 0.2,
      autoSaveAliasOnManualConfirm:
          learning['autoSaveAliasOnManualConfirm'] as bool? ?? true,
      requireAdminForAliasSave:
          learning['requireAdminForAliasSave'] as bool? ?? false,
      includeProductName:
          candidateSources['includeProductName'] as bool? ?? true,
      includeVendorAliases:
          candidateSources['includeVendorAliases'] as bool? ?? true,
    );
  }

  DocumentMatchingConfig copyWith({
    bool? ignoreCase,
    bool? removeAccents,
    bool? removePunctuation,
    bool? collapseSpaces,
    bool? normalizeUnits,
    bool? normalizePackTokens,
    double? charSimilarityWeight,
    double? tokenSimilarityWeight,
    double? prefixSimilarityWeight,
    double? exactBoost,
    double? autoMatchThreshold,
    double? reviewThreshold,
    double? minGapToSecondBest,
    bool? blockAutoIfNumericConflict,
    bool? blockAutoIfUnitConflict,
    double? numericConflictPenalty,
    double? unitConflictPenalty,
    bool? autoSaveAliasOnManualConfirm,
    bool? requireAdminForAliasSave,
    bool? includeProductName,
    bool? includeVendorAliases,
  }) {
    return DocumentMatchingConfig(
      ignoreCase: ignoreCase ?? this.ignoreCase,
      removeAccents: removeAccents ?? this.removeAccents,
      removePunctuation: removePunctuation ?? this.removePunctuation,
      collapseSpaces: collapseSpaces ?? this.collapseSpaces,
      normalizeUnits: normalizeUnits ?? this.normalizeUnits,
      normalizePackTokens: normalizePackTokens ?? this.normalizePackTokens,
      charSimilarityWeight: charSimilarityWeight ?? this.charSimilarityWeight,
      tokenSimilarityWeight:
          tokenSimilarityWeight ?? this.tokenSimilarityWeight,
      prefixSimilarityWeight:
          prefixSimilarityWeight ?? this.prefixSimilarityWeight,
      exactBoost: exactBoost ?? this.exactBoost,
      autoMatchThreshold: autoMatchThreshold ?? this.autoMatchThreshold,
      reviewThreshold: reviewThreshold ?? this.reviewThreshold,
      minGapToSecondBest: minGapToSecondBest ?? this.minGapToSecondBest,
      blockAutoIfNumericConflict:
          blockAutoIfNumericConflict ?? this.blockAutoIfNumericConflict,
      blockAutoIfUnitConflict:
          blockAutoIfUnitConflict ?? this.blockAutoIfUnitConflict,
      numericConflictPenalty:
          numericConflictPenalty ?? this.numericConflictPenalty,
      unitConflictPenalty: unitConflictPenalty ?? this.unitConflictPenalty,
      autoSaveAliasOnManualConfirm:
          autoSaveAliasOnManualConfirm ?? this.autoSaveAliasOnManualConfirm,
      requireAdminForAliasSave:
          requireAdminForAliasSave ?? this.requireAdminForAliasSave,
      includeProductName: includeProductName ?? this.includeProductName,
      includeVendorAliases: includeVendorAliases ?? this.includeVendorAliases,
    );
  }

  Map<String, dynamic> toJson() => {
        'normalization': {
          'ignoreCase': ignoreCase,
          'removeAccents': removeAccents,
          'removePunctuation': removePunctuation,
          'collapseSpaces': collapseSpaces,
          'normalizeUnits': normalizeUnits,
          'normalizePackTokens': normalizePackTokens,
        },
        'scoring': {
          'charSimilarityWeight': charSimilarityWeight,
          'tokenSimilarityWeight': tokenSimilarityWeight,
          'prefixSimilarityWeight': prefixSimilarityWeight,
          'exactBoost': exactBoost,
        },
        'thresholds': {
          'autoMatchThreshold': autoMatchThreshold,
          'reviewThreshold': reviewThreshold,
          'minGapToSecondBest': minGapToSecondBest,
        },
        'guardrails': {
          'blockAutoIfNumericConflict': blockAutoIfNumericConflict,
          'blockAutoIfUnitConflict': blockAutoIfUnitConflict,
          'numericConflictPenalty': numericConflictPenalty,
          'unitConflictPenalty': unitConflictPenalty,
        },
        'learning': {
          'autoSaveAliasOnManualConfirm': autoSaveAliasOnManualConfirm,
          'requireAdminForAliasSave': requireAdminForAliasSave,
        },
        'candidateSources': {
          'includeProductName': includeProductName,
          'includeVendorAliases': includeVendorAliases,
        },
      };
}

class DocumentIntelligenceWorkspaceSummary {
  const DocumentIntelligenceWorkspaceSummary({
    required this.supplierCount,
    required this.productCount,
    required this.configCount,
    required this.ingestionCount,
    required this.lineMatchCount,
    required this.unmatchedLineCount,
  });

  final int supplierCount;
  final int productCount;
  final int configCount;
  final int ingestionCount;
  final int lineMatchCount;
  final int unmatchedLineCount;
}

class DocumentIntelligenceSupplierOverview {
  const DocumentIntelligenceSupplierOverview({
    required this.id,
    required this.name,
    this.rut,
    this.configuredMethods = const <SupplierDocumentMethod>[],
    this.configCount = 0,
  });

  final String id;
  final String name;
  final String? rut;
  final List<SupplierDocumentMethod> configuredMethods;
  final int configCount;
}

class DocumentLineMatch {
  const DocumentLineMatch({
    required this.id,
    required this.ingestionId,
    required this.lineIndex,
    required this.rawDescription,
    required this.resolutionStatus,
    this.rawLine = const <String, dynamic>{},
    this.normalizedLine = const <String, dynamic>{},
    this.candidateProductIds = const <String>[],
    this.matchedProductId,
    this.matchScore,
    this.resolutionNotes,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String ingestionId;
  final int lineIndex;
  final String rawDescription;
  final String resolutionStatus;
  final Map<String, dynamic> rawLine;
  final Map<String, dynamic> normalizedLine;
  final List<String> candidateProductIds;
  final String? matchedProductId;
  final double? matchScore;
  final String? resolutionNotes;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  factory DocumentLineMatch.fromJson(Map<String, dynamic> json) {
    return DocumentLineMatch(
      id: json['id'] as String,
      ingestionId: json['ingestion_id'] as String,
      lineIndex: (json['line_index'] as num?)?.toInt() ?? 0,
      rawDescription: (json['raw_description'] as String?) ?? '',
      resolutionStatus: (json['resolution_status'] as String?) ?? 'unmatched',
      rawLine: json['raw_line'] is Map
          ? Map<String, dynamic>.from(json['raw_line'] as Map)
          : const <String, dynamic>{},
      normalizedLine: json['normalized_line'] is Map
          ? Map<String, dynamic>.from(json['normalized_line'] as Map)
          : const <String, dynamic>{},
      candidateProductIds: json['candidate_product_ids'] is List
          ? (json['candidate_product_ids'] as List)
              .map((item) => item.toString())
              .where((item) => item.trim().isNotEmpty)
              .toList(growable: false)
          : const <String>[],
      matchedProductId: json['matched_product_id'] as String?,
      matchScore: (json['match_score'] as num?)?.toDouble(),
      resolutionNotes: json['resolution_notes'] as String?,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString())
          : null,
      updatedAt: json['updated_at'] != null
          ? DateTime.tryParse(json['updated_at'].toString())
          : null,
    );
  }
}

class DocumentProductOtherCost {
  const DocumentProductOtherCost({
    this.name = '',
    this.rate = 0,
  });

  final String name;
  final double rate;

  factory DocumentProductOtherCost.fromJson(Map<String, dynamic> json) {
    final rawRate = json['rate'];
    return DocumentProductOtherCost(
      name: json['name']?.toString() ?? '',
      rate: rawRate is num
          ? rawRate.toDouble()
          : double.tryParse('$rawRate') ?? 0,
    );
  }
}

class DocumentProductTaxRule {
  const DocumentProductTaxRule({
    this.tipoImp = 0,
  });

  final int tipoImp;

  factory DocumentProductTaxRule.fromJson(Map<String, dynamic> json) {
    final rawTipoImp = json['tipoImp'] ?? json['tipo_imp'];
    return DocumentProductTaxRule(
      tipoImp: rawTipoImp is num
          ? rawTipoImp.toInt()
          : int.tryParse('$rawTipoImp') ?? 0,
    );
  }
}

class DocumentProductPackSize {
  const DocumentProductPackSize({
    this.unitType = '',
    this.quantity,
    this.otrosCostos = const <DocumentProductOtherCost>[],
  });

  final String unitType;
  final double? quantity;
  final List<DocumentProductOtherCost> otrosCostos;

  factory DocumentProductPackSize.fromJson(Map<String, dynamic> json) {
    final rawOtrosCostos = json['otrosCostos'] ?? json['otros_costos'];
    final rawQuantity = json['quantity'];
    return DocumentProductPackSize(
      unitType: (json['unitType'] ?? json['unit_type'] ?? '').toString(),
      quantity: rawQuantity is num
          ? rawQuantity.toDouble()
          : double.tryParse('$rawQuantity'),
      otrosCostos: rawOtrosCostos is List
          ? rawOtrosCostos
              .whereType<Map>()
              .map((item) => DocumentProductOtherCost.fromJson(
                    Map<String, dynamic>.from(item),
                  ))
              .toList(growable: false)
          : const <DocumentProductOtherCost>[],
    );
  }
}

class DocumentProductVendorAlias {
  const DocumentProductVendorAlias({
    this.id,
    this.name = '',
    this.supplier = '',
    this.supplierId,
    this.supplierCode,
    this.method = '',
    this.isPrimary = false,
    this.impuestosAdicionales = const <DocumentProductTaxRule>[],
    this.packSizes = const <DocumentProductPackSize>[],
    this.otrosCostos = const <DocumentProductOtherCost>[],
  });

  final String? id;
  final String name;
  final String supplier;
  final String? supplierId;
  final String? supplierCode;
  final String method;
  final bool isPrimary;
  final List<DocumentProductTaxRule> impuestosAdicionales;
  final List<DocumentProductPackSize> packSizes;
  final List<DocumentProductOtherCost> otrosCostos;

  factory DocumentProductVendorAlias.fromJson(Map<String, dynamic> json) {
    final rawTaxes =
        json['impuestosAdicionales'] ?? json['impuestos_adicionales'];
    final rawPackSizes = json['packSizes'] ?? json['pack_sizes'];
    final rawOtrosCostos = json['otrosCostos'] ?? json['otros_costos'];
    return DocumentProductVendorAlias(
      id: json['id']?.toString(),
      name: json['name']?.toString() ?? '',
      supplier: json['supplier']?.toString() ?? '',
      supplierId:
          json['supplierId']?.toString() ?? json['supplier_id']?.toString(),
      supplierCode:
          json['supplierCode']?.toString() ?? json['supplier_code']?.toString(),
      method: json['method']?.toString() ?? '',
      isPrimary:
          json['isPrimary'] as bool? ?? json['is_primary'] as bool? ?? false,
      impuestosAdicionales: rawTaxes is List
          ? rawTaxes
              .whereType<Map>()
              .map((item) => DocumentProductTaxRule.fromJson(
                    Map<String, dynamic>.from(item),
                  ))
              .toList(growable: false)
          : const <DocumentProductTaxRule>[],
      packSizes: rawPackSizes is List
          ? rawPackSizes
              .whereType<Map>()
              .map((item) => DocumentProductPackSize.fromJson(
                    Map<String, dynamic>.from(item),
                  ))
              .toList(growable: false)
          : const <DocumentProductPackSize>[],
      otrosCostos: rawOtrosCostos is List
          ? rawOtrosCostos
              .whereType<Map>()
              .map((item) => DocumentProductOtherCost.fromJson(
                    Map<String, dynamic>.from(item),
                  ))
              .toList(growable: false)
          : const <DocumentProductOtherCost>[],
    );
  }
}

class DocumentMappingProductRecord {
  const DocumentMappingProductRecord({
    required this.product,
    this.aliases = const <DocumentProductVendorAlias>[],
  });

  final DocumentProductCandidate product;
  final List<DocumentProductVendorAlias> aliases;
}

class DocumentProductCandidate {
  const DocumentProductCandidate({
    required this.id,
    required this.name,
    required this.sku,
    this.cost = 0,
    this.supplierCode,
    this.supplierName,
    this.purchaseTreatment = 'inventory',
    this.dteMappingEnabled = true,
    this.vendorNames = const <DocumentProductVendorAlias>[],
    this.impuestosAdicionales = const <DocumentProductTaxRule>[],
    this.otrosCostos = const <DocumentProductOtherCost>[],
    this.matchLabel,
    this.matchSource,
  });

  final String id;
  final String name;
  final String sku;
  final double cost;
  final String? supplierCode;
  final String? supplierName;
  final String purchaseTreatment;
  final bool dteMappingEnabled;
  final List<DocumentProductVendorAlias> vendorNames;
  final List<DocumentProductTaxRule> impuestosAdicionales;
  final List<DocumentProductOtherCost> otrosCostos;
  final String? matchLabel;
  final String? matchSource;

  DocumentProductCandidate copyWith({
    String? id,
    String? name,
    String? sku,
    double? cost,
    String? supplierCode,
    String? supplierName,
    String? purchaseTreatment,
    bool? dteMappingEnabled,
    List<DocumentProductVendorAlias>? vendorNames,
    List<DocumentProductTaxRule>? impuestosAdicionales,
    List<DocumentProductOtherCost>? otrosCostos,
    String? matchLabel,
    String? matchSource,
  }) {
    return DocumentProductCandidate(
      id: id ?? this.id,
      name: name ?? this.name,
      sku: sku ?? this.sku,
      cost: cost ?? this.cost,
      supplierCode: supplierCode ?? this.supplierCode,
      supplierName: supplierName ?? this.supplierName,
      purchaseTreatment: purchaseTreatment ?? this.purchaseTreatment,
      dteMappingEnabled: dteMappingEnabled ?? this.dteMappingEnabled,
      vendorNames: vendorNames ?? this.vendorNames,
      impuestosAdicionales: impuestosAdicionales ?? this.impuestosAdicionales,
      otrosCostos: otrosCostos ?? this.otrosCostos,
      matchLabel: matchLabel ?? this.matchLabel,
      matchSource: matchSource ?? this.matchSource,
    );
  }

  factory DocumentProductCandidate.fromJson(Map<String, dynamic> json) {
    final rawVendorNames = json['vendorNames'] ?? json['vendor_names'];
    final rawDteAliases = json['dteAliases'] ?? json['dte_aliases'];
    final rawDtePackSizes = json['dtePackSizes'] ?? json['dte_pack_sizes'];
    final rawTaxes =
        json['impuestosAdicionales'] ?? json['impuestos_adicionales'];
    final rawOtrosCostos = json['otrosCostos'] ?? json['otros_costos'];
    final vendorAliases = _parseVendorAliases(rawVendorNames);
    final dteAliases = _parseVendorAliases(rawDteAliases);
    final dtePackSizes = _parsePackSizesByAlias(rawDtePackSizes);
    final aliases = _mergeVendorAliases(
      vendorAliases,
      dteAliases.map((alias) {
        final packSizes = alias.packSizes.isNotEmpty
            ? alias.packSizes
            : dtePackSizes[_aliasKey(alias.name)] ??
                const <DocumentProductPackSize>[];
        return DocumentProductVendorAlias(
          id: alias.id,
          name: alias.name,
          supplier: alias.supplier,
          supplierId: alias.supplierId,
          supplierCode: alias.supplierCode,
          method: alias.method,
          isPrimary: alias.isPrimary,
          impuestosAdicionales: alias.impuestosAdicionales,
          packSizes: packSizes,
          otrosCostos: alias.otrosCostos,
        );
      }).toList(growable: false),
    );
    return DocumentProductCandidate(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? 'Producto sin nombre',
      sku: json['sku']?.toString() ?? '',
      cost: (json['cost'] as num?)?.toDouble() ?? 0,
      supplierCode: json['supplier_code']?.toString(),
      supplierName: json['supplier_name']?.toString(),
      purchaseTreatment: json['purchase_treatment']?.toString() ?? 'inventory',
      dteMappingEnabled: json['dte_mapping_enabled'] as bool? ?? true,
      vendorNames: aliases,
      impuestosAdicionales: rawTaxes is List
          ? rawTaxes
              .whereType<Map>()
              .map((item) => DocumentProductTaxRule.fromJson(
                    Map<String, dynamic>.from(item),
                  ))
              .toList(growable: false)
          : const <DocumentProductTaxRule>[],
      otrosCostos: rawOtrosCostos is List
          ? rawOtrosCostos
              .whereType<Map>()
              .map((item) => DocumentProductOtherCost.fromJson(
                    Map<String, dynamic>.from(item),
                  ))
              .toList(growable: false)
          : const <DocumentProductOtherCost>[],
      matchLabel: json['match_label']?.toString(),
      matchSource: json['match_source']?.toString(),
    );
  }

  static List<DocumentProductVendorAlias> _parseVendorAliases(dynamic value) {
    if (value is! List) return const <DocumentProductVendorAlias>[];
    return value
        .whereType<Map>()
        .map((item) => DocumentProductVendorAlias.fromJson(
            Map<String, dynamic>.from(item)))
        .where((alias) => alias.name.trim().isNotEmpty)
        .toList(growable: false);
  }

  static Map<String, List<DocumentProductPackSize>> _parsePackSizesByAlias(
    dynamic value,
  ) {
    if (value is! List) return const <String, List<DocumentProductPackSize>>{};
    final byAlias = <String, List<DocumentProductPackSize>>{};
    for (final item in value.whereType<Map>()) {
      final json = Map<String, dynamic>.from(item);
      final alias = (json['alias'] ?? json['name'] ?? '').toString();
      final key = _aliasKey(alias);
      if (key.isEmpty) continue;
      byAlias.putIfAbsent(key, () => <DocumentProductPackSize>[]);
      byAlias[key]!.add(DocumentProductPackSize.fromJson(json));
    }
    return byAlias;
  }

  static List<DocumentProductVendorAlias> _mergeVendorAliases(
    List<DocumentProductVendorAlias> primary,
    List<DocumentProductVendorAlias> secondary,
  ) {
    final merged = <DocumentProductVendorAlias>[];
    final seen = <String>{};
    for (final alias in [...primary, ...secondary]) {
      final key = [
        _aliasKey(alias.name),
        alias.supplierId ?? '',
        alias.supplier.toLowerCase(),
        alias.method.toLowerCase(),
      ].join('|');
      if (seen.add(key)) merged.add(alias);
    }
    return merged;
  }

  static String _aliasKey(String value) =>
      value.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();
}

class DocumentMatchCandidate {
  const DocumentMatchCandidate({
    required this.product,
    required this.score,
    required this.sourceLabel,
    this.exact = false,
    this.numericConflict = false,
    this.unitConflict = false,
    this.autoBlocked = false,
  });

  final DocumentProductCandidate product;
  final double score;
  final String sourceLabel;
  final bool exact;
  final bool numericConflict;
  final bool unitConflict;
  final bool autoBlocked;
}

class DocumentLineMatchReview {
  const DocumentLineMatchReview({
    required this.match,
    required this.candidates,
    required this.decision,
    required this.gap,
    this.matchedProduct,
  });

  final DocumentLineMatch match;
  final List<DocumentMatchCandidate> candidates;
  final String decision;
  final double gap;
  final DocumentProductCandidate? matchedProduct;

  DocumentMatchCandidate? get bestCandidate =>
      candidates.isEmpty ? null : candidates.first;
}

class DocumentPurchaseDraftResult {
  const DocumentPurchaseDraftResult({
    required this.invoiceId,
    required this.invoiceNumber,
    required this.itemCount,
    required this.unmatchedCount,
  });

  final String invoiceId;
  final String invoiceNumber;
  final int itemCount;
  final int unmatchedCount;
}
