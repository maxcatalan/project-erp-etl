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

class DocumentIngestion {
  const DocumentIngestion({
    required this.id,
    required this.sourceType,
    required this.status,
    this.supplierId,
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
    required this.method,
    required this.isActive,
    required this.configJson,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String supplierId;
  final SupplierDocumentMethod method;
  final bool isActive;
  final Map<String, dynamic> configJson;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  factory SupplierDocumentConfig.fromJson(Map<String, dynamic> json) {
    return SupplierDocumentConfig(
      id: json['id'] as String,
      supplierId: json['supplier_id'] as String,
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
      matchType: (json['matchType'] ?? json['match_type'] ?? 'exact')
          .toString(),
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
      numericValue:
          json['numericValue'] as num? ?? json['numeric_value'] as num?,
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
      variableName:
          (json['variableName'] ?? json['variable_name'])?.toString(),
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

  String? get matchingColumn => matchingSource.invoiceColumn ?? matchingSource.variable;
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
        'show_table': showTable,
        'col_order': columnOrder,
        'post_prompt': postPrompt,
        'column_config': columnConfig.toJson(),
        'row_filters': rowFilters.map((filter) => filter.toJson()).toList(),
        'matching_column': matchingSource.toJsonOrNull(),
        'uom_matching_column': uomSource.toJsonOrNull(),
        'thousands_sep': thousandsSeparator,
        'decimal_sep': decimalSeparator,
        'variables': variables.map((variable) => variable.toJson()).toList(),
        'column_mappings':
            columnMappings.map((mapping) => mapping.toJson()).toList(),
        'total_value_columns': totalValueColumns,
        'matching_config': matchingConfig,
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

class DocumentProductCandidate {
  const DocumentProductCandidate({
    required this.id,
    required this.name,
    required this.sku,
    this.cost = 0,
    this.supplierName,
    this.purchaseTreatment = 'inventory',
  });

  final String id;
  final String name;
  final String sku;
  final double cost;
  final String? supplierName;
  final String purchaseTreatment;

  factory DocumentProductCandidate.fromJson(Map<String, dynamic> json) {
    return DocumentProductCandidate(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? 'Producto sin nombre',
      sku: json['sku']?.toString() ?? '',
      cost: (json['cost'] as num?)?.toDouble() ?? 0,
      supplierName: json['supplier_name']?.toString(),
      purchaseTreatment: json['purchase_treatment']?.toString() ?? 'inventory',
    );
  }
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
