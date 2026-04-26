import '../models/document_intelligence_models.dart';

typedef DocumentAiVariableExtractor = Future<List<dynamic>> Function(
  DocumentExtractionVariable variable,
  List<Map<String, dynamic>> rows,
);

class DocumentExtractionEngine {
  static const Map<String, num> builtInVariables = <String, num>{
    'IVA': 0.19,
  };

  Future<List<Map<String, dynamic>>> applyTemplate({
    required List<Map<String, dynamic>> rows,
    required DocumentTemplateConfig template,
    required DocumentAiVariableExtractor aiExtractor,
  }) async {
    var next = rows
        .map((row) => Map<String, dynamic>.from(row))
        .toList(growable: false);

    if (template.rowFilters.isNotEmpty) {
      next = applyRowFilters(next, template.rowFilters);
    }

    if (template.variables.isNotEmpty) {
      next = await applyVariables(
        rows: next,
        template: template,
        aiExtractor: aiExtractor,
      );
    }

    if (template.columnConfig.columns.isNotEmpty) {
      next = applyColumnConfig(next, template.columnConfig);
    }

    return next;
  }

  Future<List<Map<String, dynamic>>> applyVariables({
    required List<Map<String, dynamic>> rows,
    required DocumentTemplateConfig template,
    required DocumentAiVariableExtractor aiExtractor,
  }) async {
    if (rows.isEmpty) return rows;

    final next = rows
        .map((row) => Map<String, dynamic>.from(row))
        .toList(growable: false);

    for (final variable in template.variables.where((item) => item.active)) {
      if (variable.name.trim().isEmpty) continue;

      List<dynamic> values;
      switch (variable.method) {
        case 'custom_numeric':
          values = List<dynamic>.filled(
            next.length,
            _coerceVariableValue(
              variable.numericValue ?? 0,
              variable.type,
              template,
            ),
          );
          break;
        case 'value_map':
          values = next.map((row) {
            final source = _resolveVariableSource(row, variable).toLowerCase();
            for (final entry in variable.valueMap) {
              final key = entry.key.trim().toLowerCase();
              if (key.isEmpty) continue;
              final matchType = entry.matchType.trim().toLowerCase();
              final matches = matchType == 'contains'
                  ? source.contains(key)
                  : source == key;
              if (matches) {
                return _coerceVariableValue(
                    entry.value, variable.type, template);
              }
            }
            return '';
          }).toList(growable: false);
          break;
        case 'regex':
          values = next
              .map((row) => _evaluateRegexVariable(variable, row, template))
              .toList(growable: false);
          break;
        case 'formula':
          values = next.map((row) {
            final context = _FormulaContext(
              invoiceRow: row,
              vars: row,
              mappingRow: row,
            );
            return _evaluateFormula(
              variable.formula ?? '',
              context,
              thousandsSep: template.thousandsSeparator,
              decimalSep: template.decimalSeparator,
            );
          }).toList(growable: false);
          break;
        case 'ai':
          values = await _resolveAiVariableValues(
            variable: variable,
            rows: next,
            template: template,
            aiExtractor: aiExtractor,
          );
          break;
        default:
          values =
              next.map((row) => row[variable.name]).toList(growable: false);
          break;
      }

      for (var index = 0; index < next.length; index++) {
        next[index][variable.name] = index < values.length ? values[index] : '';
      }
    }

    return next;
  }

  Future<List<dynamic>> _resolveAiVariableValues({
    required DocumentExtractionVariable variable,
    required List<Map<String, dynamic>> rows,
    required DocumentTemplateConfig template,
    required DocumentAiVariableExtractor aiExtractor,
  }) async {
    final existing = rows.map((row) => row[variable.name]).toList();
    if (existing.isNotEmpty &&
        existing.every((value) => !_isEmptyValue(value))) {
      return existing;
    }

    final missingIndexes = <int>[];
    for (var index = 0; index < existing.length; index++) {
      if (_isEmptyValue(existing[index])) missingIndexes.add(index);
    }
    if (missingIndexes.length == rows.length) {
      return _runAiVariableWithFallback(
        variable: variable,
        rows: rows,
        template: template,
        aiExtractor: aiExtractor,
      );
    }

    final missingRows = missingIndexes.map((index) => rows[index]).toList();
    final extracted = await _runAiVariableWithFallback(
      variable: variable,
      rows: missingRows,
      template: template,
      aiExtractor: aiExtractor,
    );
    for (var index = 0; index < missingIndexes.length; index++) {
      existing[missingIndexes[index]] =
          index < extracted.length ? extracted[index] : '';
    }
    return existing;
  }

  Future<List<dynamic>> _runAiVariableWithFallback({
    required DocumentExtractionVariable variable,
    required List<Map<String, dynamic>> rows,
    required DocumentTemplateConfig template,
    required DocumentAiVariableExtractor aiExtractor,
  }) async {
    final primary = await aiExtractor(variable, rows);
    final fallback = variable.fallback;
    if (fallback == null || fallback.isEmpty) {
      return primary;
    }

    final fallbackVariable = DocumentExtractionVariable(
      name: variable.name,
      category: variable.category,
      method: fallback.method,
      type: variable.type,
      active: true,
      sourceColumn: fallback.sourceColumn ?? variable.sourceColumn,
      regexPattern: fallback.regexPattern,
      prompt: fallback.prompt,
      examples: fallback.examples,
    );

    List<dynamic>? fallbackValues;
    for (var index = 0; index < primary.length; index++) {
      final current = primary[index];
      if (!_isEmptyValue(current)) continue;
      fallbackValues ??= fallback.method == 'regex'
          ? rows
              .map((row) =>
                  _evaluateRegexVariable(fallbackVariable, row, template))
              .toList(growable: false)
          : await aiExtractor(fallbackVariable, rows);
      primary[index] = fallbackValues[index];
    }

    return primary;
  }

  List<Map<String, dynamic>> applyRowFilters(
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

  List<Map<String, dynamic>> applyColumnConfig(
    List<Map<String, dynamic>> rows,
    DocumentColumnConfig columnConfig,
  ) {
    if (columnConfig.columns.isEmpty || rows.isEmpty) return rows;

    final selectedColumns = columnConfig.columns
        .where(
          (column) => column.selected || (column.role?.isNotEmpty ?? false),
        )
        .toList(growable: false);
    if (selectedColumns.isEmpty) return rows;

    final configuredNames =
        selectedColumns.map((column) => column.originalName).toSet();
    final discovered = collectColumns(rows)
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

  List<Map<String, dynamic>> buildOutputRows({
    required List<Map<String, dynamic>> rows,
    required DocumentTemplateConfig template,
    List<Map<String, dynamic>> mappingRows = const <Map<String, dynamic>>[],
    List<Map<String, dynamic>> variableRows = const <Map<String, dynamic>>[],
  }) {
    if (template.columnMappings.isEmpty) return rows;

    final detected = detectSeparators(
      rows
          .expand((row) => row.values)
          .map((value) => value?.toString() ?? '')
          .where((value) => value.contains('.') || value.contains(','))
          .take(30)
          .toList(growable: false),
    );
    final thousandsSep = detected?.thousandsSep ?? template.thousandsSeparator;
    final decimalSep = detected?.decimalSep ?? template.decimalSeparator;

    return rows.asMap().entries.map((entry) {
      final index = entry.key;
      final row = entry.value;
      final mappingRow = index < mappingRows.length ? mappingRows[index] : row;
      final vars = index < variableRows.length ? variableRows[index] : row;
      final output = <String, dynamic>{};
      final context = _FormulaContext(
        invoiceRow: row,
        vars: vars,
        mappingRow: mappingRow,
      );

      for (final mapping in template.columnMappings) {
        dynamic value = '';
        switch (mapping.type) {
          case 'invoice':
            value = row[mapping.invoiceColumn];
            break;
          case 'mapping':
            value = mappingRow[mapping.mappingColumn];
            break;
          case 'variable':
            value = _resolveVariableValue(vars, mapping.variableName);
            break;
          case 'formula':
            value = _evaluateFormula(
              mapping.formula ?? '',
              context,
              thousandsSep: thousandsSep,
              decimalSep: decimalSep,
            );
            break;
          case 'blank':
          default:
            value = '';
            break;
        }
        if (mapping.decimals != null && value is num) {
          value = num.parse(value.toStringAsFixed(mapping.decimals!));
        }
        output[mapping.erpColumn] = value;
      }
      return output;
    }).toList(growable: false);
  }

  List<String> collectColumns(List<Map<String, dynamic>> rows) {
    final seen = <String>{};
    final columns = <String>[];
    for (final row in rows) {
      for (final key in row.keys) {
        if (seen.add(key)) {
          columns.add(key);
        }
      }
    }
    return columns;
  }

  NumberFormatDetection? detectSeparators(List<String> samples) {
    var dotThousands = 0;
    var dotDecimal = 0;
    var commaThousands = 0;
    var commaDecimal = 0;

    for (final raw in samples) {
      final sanitized = raw.trim().replaceAll(RegExp(r'[^0-9\.,]'), '');
      if (sanitized.isEmpty) continue;

      final hasDot = sanitized.contains('.');
      final hasComma = sanitized.contains(',');
      if (hasDot && hasComma) {
        if (sanitized.indexOf('.') < sanitized.indexOf(',')) {
          dotThousands++;
          commaDecimal++;
        } else {
          commaThousands++;
          dotDecimal++;
        }
      } else if (hasDot) {
        final afterDot = sanitized.split('.').last;
        if (afterDot.length == 3 && sanitized.split('.').length == 2) {
          dotThousands++;
        } else {
          dotDecimal++;
        }
      } else if (hasComma) {
        final afterComma = sanitized.split(',').last;
        if (afterComma.length == 3 && sanitized.split(',').length == 2) {
          commaThousands++;
        } else {
          commaDecimal++;
        }
      }
    }

    final totalVotes =
        dotThousands + dotDecimal + commaThousands + commaDecimal;
    if (totalVotes == 0) return null;

    if (dotThousands > dotDecimal && commaDecimal >= commaThousands) {
      return const NumberFormatDetection(thousandsSep: '.', decimalSep: ',');
    }
    if (commaThousands > commaDecimal && dotDecimal >= dotThousands) {
      return const NumberFormatDetection(thousandsSep: ',', decimalSep: '.');
    }
    return null;
  }

  num parseNumber(
    String input, {
    String thousandsSep = '.',
    String decimalSep = ',',
  }) {
    var value = input.trim();
    if (value.isEmpty) return double.nan;
    if (thousandsSep.isNotEmpty) {
      value = value.replaceAll(thousandsSep, '');
    }
    if (decimalSep.isNotEmpty && decimalSep != '.') {
      value = value.replaceAll(decimalSep, '.');
    }
    return num.tryParse(value) ?? double.nan;
  }

  dynamic _evaluateRegexVariable(
    DocumentExtractionVariable variable,
    Map<String, dynamic> row,
    DocumentTemplateConfig template,
  ) {
    final pattern = variable.regexPattern;
    if (pattern == null || pattern.trim().isEmpty) return '';
    try {
      final source = _resolveVariableSource(row, variable);
      final regex = _parseRegex(pattern);
      final match = regex.firstMatch(source);
      if (match == null) return '';
      final raw = match.groupCount >= 1 ? match.group(1) : match.group(0);
      return _coerceVariableValue(raw, variable.type, template);
    } catch (_) {
      return '#ERROR: Invalid Regex';
    }
  }

  String _resolveVariableSource(
    Map<String, dynamic> row,
    DocumentExtractionVariable variable,
  ) {
    final sourceColumn = variable.sourceColumn;
    if (sourceColumn == null || sourceColumn.trim().isEmpty) {
      return row.toString();
    }
    return row[sourceColumn]?.toString() ?? '';
  }

  dynamic _resolveVariableValue(Map<String, dynamic> vars, String? name) {
    if (name == null || name.trim().isEmpty) return null;
    if (vars.containsKey(name)) return vars[name];
    return builtInVariables[name];
  }

  dynamic _coerceVariableValue(
    dynamic raw,
    String type,
    DocumentTemplateConfig template,
  ) {
    if (raw == null || raw == '') return raw;
    switch (type) {
      case 'integer':
        final parsed = _normalizeNumber(
          raw,
          thousandsSep: template.thousandsSeparator,
          decimalSep: template.decimalSeparator,
        );
        return parsed?.truncate();
      case 'float':
        return _normalizeNumber(
          raw,
          thousandsSep: template.thousandsSeparator,
          decimalSep: template.decimalSeparator,
        );
      case 'boolean':
        final text = raw.toString().trim().toLowerCase();
        return text == 'true' || text == '1' || text == 'si';
      default:
        return raw;
    }
  }

  double? _normalizeNumber(
    dynamic raw, {
    required String thousandsSep,
    required String decimalSep,
  }) {
    if (raw == null) return null;
    if (raw is num) return raw.toDouble();
    final direct = double.tryParse(raw.toString());
    if (direct != null) return direct;
    final parsed = parseNumber(
      raw.toString(),
      thousandsSep: thousandsSep,
      decimalSep: decimalSep,
    );
    if (parsed.isNaN) return null;
    return parsed.toDouble();
  }

  RegExp _parseRegex(String pattern) {
    final match = RegExp(r'^/(.*?)/([gimsu]*)$').firstMatch(pattern.trim());
    if (match == null) {
      return RegExp(pattern);
    }
    final source = match.group(1) ?? pattern;
    final flags = match.group(2) ?? '';
    return RegExp(
      source,
      caseSensitive: !flags.contains('i'),
      multiLine: flags.contains('m'),
      dotAll: flags.contains('s'),
      unicode: flags.contains('u'),
    );
  }

  dynamic _evaluateFormula(
    String formula,
    _FormulaContext context, {
    String thousandsSep = '.',
    String decimalSep = ',',
  }) {
    final trimmed = formula.trim();
    if (trimmed.isEmpty) return '';

    final appendMatch =
        RegExp(r'^append\((.+)\)$', dotAll: true).firstMatch(trimmed);
    if (appendMatch != null) {
      return _evaluateAppend(appendMatch.group(1) ?? '', context);
    }

    final expression = trimmed.replaceAllMapped(
        RegExp(r'\{(invoice|var|mapping)\.([^}]+)\}'), (match) {
      final namespace = match.group(1) ?? '';
      final key = match.group(2) ?? '';
      dynamic raw = '';
      if (namespace == 'invoice') raw = context.invoiceRow[key];
      if (namespace == 'var') raw = _resolveVariableValue(context.vars, key);
      if (namespace == 'mapping') raw = context.mappingRow[key];
      final parsed = _normalizeNumber(
        raw,
        thousandsSep: thousandsSep,
        decimalSep: decimalSep,
      );
      return (parsed ?? 0).toString();
    });

    try {
      final result = _MathParser(expression).parse();
      if (result.isInfinite) return '#DIV/0';
      if (result.isNaN) return '#ERROR';
      return double.parse(result.toStringAsPrecision(10));
    } catch (_) {
      return '#ERROR';
    }
  }

  String _evaluateAppend(String argsStr, _FormulaContext context) {
    final args = <String>[];
    var current = '';
    var inQuote = false;
    var quoteChar = '';

    for (final char in argsStr.split('')) {
      if (!inQuote && (char == '"' || char == '\'')) {
        inQuote = true;
        quoteChar = char;
        current += char;
      } else if (inQuote && char == quoteChar) {
        inQuote = false;
        current += char;
      } else if (!inQuote && char == ',') {
        args.add(current.trim());
        current = '';
      } else {
        current += char;
      }
    }
    args.add(current.trim());

    return args.map((arg) {
      final refMatch =
          RegExp(r'^\{(invoice|var|mapping)\.(.+)\}$').firstMatch(arg);
      if (refMatch != null) {
        final namespace = refMatch.group(1) ?? '';
        final key = refMatch.group(2) ?? '';
        if (namespace == 'invoice') return '${context.invoiceRow[key] ?? ''}';
        if (namespace == 'var') {
          return '${_resolveVariableValue(context.vars, key) ?? ''}';
        }
        return '${context.mappingRow[key] ?? ''}';
      }
      if ((arg.startsWith('"') && arg.endsWith('"')) ||
          (arg.startsWith('\'') && arg.endsWith('\''))) {
        return arg.substring(1, arg.length - 1);
      }
      return arg;
    }).join();
  }

  bool _isEmptyValue(dynamic value) {
    if (value == null) return true;
    if (value is String) return value.trim().isEmpty;
    return false;
  }
}

class NumberFormatDetection {
  const NumberFormatDetection({
    required this.thousandsSep,
    required this.decimalSep,
  });

  final String thousandsSep;
  final String decimalSep;
}

class _FormulaContext {
  const _FormulaContext({
    required this.invoiceRow,
    required this.vars,
    required this.mappingRow,
  });

  final Map<String, dynamic> invoiceRow;
  final Map<String, dynamic> vars;
  final Map<String, dynamic> mappingRow;
}

class _MathParser {
  _MathParser(this.input);

  final String input;
  int _pos = 0;

  double parse() {
    final value = _parseExpression();
    _skipWhitespace();
    if (_pos != input.length) {
      throw const FormatException('Unexpected token');
    }
    return value;
  }

  double _parseExpression() {
    var value = _parseTerm();
    while (true) {
      _skipWhitespace();
      if (_match('+')) {
        value += _parseTerm();
      } else if (_match('-')) {
        value -= _parseTerm();
      } else {
        return value;
      }
    }
  }

  double _parseTerm() {
    var value = _parseFactor();
    while (true) {
      _skipWhitespace();
      if (_match('*')) {
        value *= _parseFactor();
      } else if (_match('/')) {
        value /= _parseFactor();
      } else {
        return value;
      }
    }
  }

  double _parseFactor() {
    _skipWhitespace();
    if (_match('+')) return _parseFactor();
    if (_match('-')) return -_parseFactor();
    if (_match('(')) {
      final value = _parseExpression();
      if (!_match(')')) throw const FormatException('Missing )');
      return value;
    }
    return _parseNumber();
  }

  double _parseNumber() {
    _skipWhitespace();
    final start = _pos;
    while (_pos < input.length && RegExp(r'[0-9.]').hasMatch(input[_pos])) {
      _pos++;
    }
    if (start == _pos) throw const FormatException('Expected number');
    return double.parse(input.substring(start, _pos));
  }

  bool _match(String char) {
    if (_pos < input.length && input[_pos] == char) {
      _pos++;
      return true;
    }
    return false;
  }

  void _skipWhitespace() {
    while (_pos < input.length && input[_pos].trim().isEmpty) {
      _pos++;
    }
  }
}
