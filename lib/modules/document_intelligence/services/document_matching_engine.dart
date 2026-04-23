import '../models/document_intelligence_models.dart';

class DocumentMatchingDecision {
  const DocumentMatchingDecision({
    required this.decision,
    required this.gap,
  });

  final String decision;
  final double gap;
}

class DocumentCandidateScore {
  const DocumentCandidateScore({
    required this.score,
    required this.exact,
    required this.numericConflict,
    required this.unitConflict,
    required this.autoBlocked,
  });

  final double score;
  final bool exact;
  final bool numericConflict;
  final bool unitConflict;
  final bool autoBlocked;
}

class DocumentMatchingEngine {
  const DocumentMatchingEngine();

  String normalize(String input, DocumentMatchingConfig config) {
    var text = input;
    if (config.ignoreCase) {
      text = text.toLowerCase();
    }
    if (config.removeAccents) {
      const accents = <String, String>{
        'á': 'a',
        'à': 'a',
        'ä': 'a',
        'â': 'a',
        'é': 'e',
        'è': 'e',
        'ë': 'e',
        'ê': 'e',
        'í': 'i',
        'ì': 'i',
        'ï': 'i',
        'î': 'i',
        'ó': 'o',
        'ò': 'o',
        'ö': 'o',
        'ô': 'o',
        'ú': 'u',
        'ù': 'u',
        'ü': 'u',
        'û': 'u',
        'ñ': 'n',
      };
      accents.forEach((key, value) {
        text = text.replaceAll(key, value);
      });
    }
    if (config.normalizePackTokens) {
      text = text
          .replaceAllMapped(
            RegExp(r'\b\d+\s*[xX]\s*(\d+)\b'),
            (match) => match.group(1) ?? '',
          )
          .replaceAllMapped(
            RegExp(r'\bx\s*0*(\d+)\b'),
            (match) => 'x${match.group(1) ?? ''}',
          )
          .replaceAllMapped(
            RegExp(r'\b(\d+)\s*(u|un|und|unidad|unidades)\b'),
            (match) => 'x${match.group(1) ?? ''}',
          );
    }
    if (config.normalizeUnits) {
      text = text
          .replaceAll(RegExp(r'\bcc\.\b'), 'cc')
          .replaceAll(RegExp(r'\bc\.?c\.?\b'), 'cc')
          .replaceAll(RegExp(r'\blitros?\b'), 'l')
          .replaceAll(RegExp(r'\blts?\b'), 'l')
          .replaceAll(RegExp(r'\bgrs?\b'), 'g')
          .replaceAllMapped(
            RegExp(r'(\d)(cc|ml|lt|kg|g|l)\b', caseSensitive: false),
            (match) => '${match.group(1)} ${match.group(2)}',
          );
    }
    if (config.removePunctuation) {
      text = text.replaceAll(RegExp(r'[^a-z0-9\s]'), ' ');
    }
    if (config.collapseSpaces) {
      text = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    }
    return text;
  }

  DocumentCandidateScore score({
    required String invoiceName,
    required String candidateName,
    required DocumentMatchingConfig config,
  }) {
    final safeWeights = _normalizeWeights(config);
    final normalizedInvoice = normalize(invoiceName, config);
    final normalizedCandidate = normalize(candidateName, config);
    final exact = normalizedInvoice.isNotEmpty &&
        normalizedInvoice == normalizedCandidate;
    final charScore = _charSimilarity(normalizedInvoice, normalizedCandidate);
    final tokenScore = _tokenSimilarity(normalizedInvoice, normalizedCandidate);
    final prefixScore =
        _prefixSimilarity(normalizedInvoice, normalizedCandidate);

    var finalScore = (charScore * safeWeights.charSimilarityWeight) +
        (tokenScore * safeWeights.tokenSimilarityWeight) +
        (prefixScore * safeWeights.prefixSimilarityWeight) +
        (exact ? config.exactBoost : 0);

    final numericConflict =
        _hasNumericConflict(normalizedInvoice, normalizedCandidate);
    final unitConflict = _hasUnitConflict(normalizedInvoice, normalizedCandidate);

    if (numericConflict) {
      finalScore -= config.numericConflictPenalty;
    }
    if (unitConflict) {
      finalScore -= config.unitConflictPenalty;
    }
    final autoBlocked =
        (config.blockAutoIfNumericConflict && numericConflict) ||
            (config.blockAutoIfUnitConflict && unitConflict);

    return DocumentCandidateScore(
      score: _clamp(finalScore, 0, 1),
      exact: exact,
      numericConflict: numericConflict,
      unitConflict: unitConflict,
      autoBlocked: autoBlocked,
    );
  }

  DocumentMatchingDecision decide({
    required double bestScore,
    required double secondBestScore,
    required bool autoBlocked,
    required DocumentMatchingConfig config,
  }) {
    final gap = _clamp(bestScore - secondBestScore, 0, 1);
    if (!autoBlocked &&
        bestScore >= config.autoMatchThreshold &&
        gap >= config.minGapToSecondBest) {
      return DocumentMatchingDecision(decision: 'auto', gap: gap);
    }
    if (bestScore >= config.reviewThreshold) {
      return DocumentMatchingDecision(decision: 'review', gap: gap);
    }
    return DocumentMatchingDecision(decision: 'reject', gap: gap);
  }

  double _clamp(double value, double min, double max) {
    if (value < min) return min;
    if (value > max) return max;
    return value;
  }

  DocumentMatchingConfig _normalizeWeights(DocumentMatchingConfig config) {
    final charWeight = config.charSimilarityWeight < 0
        ? 0
        : config.charSimilarityWeight;
    final tokenWeight = config.tokenSimilarityWeight < 0
        ? 0
        : config.tokenSimilarityWeight;
    final prefixWeight = config.prefixSimilarityWeight < 0
        ? 0
        : config.prefixSimilarityWeight;
    final sum = charWeight + tokenWeight + prefixWeight;
    if (sum == 0) {
      return const DocumentMatchingConfig(
        charSimilarityWeight: 1,
        tokenSimilarityWeight: 0,
        prefixSimilarityWeight: 0,
      );
    }
    return DocumentMatchingConfig(
      ignoreCase: config.ignoreCase,
      removeAccents: config.removeAccents,
      removePunctuation: config.removePunctuation,
      collapseSpaces: config.collapseSpaces,
      normalizeUnits: config.normalizeUnits,
      normalizePackTokens: config.normalizePackTokens,
      charSimilarityWeight: charWeight / sum,
      tokenSimilarityWeight: tokenWeight / sum,
      prefixSimilarityWeight: prefixWeight / sum,
      exactBoost: config.exactBoost,
      autoMatchThreshold: config.autoMatchThreshold,
      reviewThreshold: config.reviewThreshold,
      minGapToSecondBest: config.minGapToSecondBest,
      blockAutoIfNumericConflict: config.blockAutoIfNumericConflict,
      blockAutoIfUnitConflict: config.blockAutoIfUnitConflict,
      numericConflictPenalty: config.numericConflictPenalty,
      unitConflictPenalty: config.unitConflictPenalty,
      autoSaveAliasOnManualConfirm: config.autoSaveAliasOnManualConfirm,
      requireAdminForAliasSave: config.requireAdminForAliasSave,
      includeProductName: config.includeProductName,
      includeVendorAliases: config.includeVendorAliases,
    );
  }

  double _charSimilarity(String a, String b) {
    if (a.isEmpty && b.isEmpty) return 1;
    if (a.isEmpty || b.isEmpty) return 0;
    final distance = _levenshteinDistance(a, b);
    final maxLen = a.length > b.length ? a.length : b.length;
    if (maxLen == 0) return 1;
    return _clamp(1 - (distance / maxLen), 0, 1);
  }

  int _levenshteinDistance(String a, String b) {
    if (a == b) return 0;
    if (a.isEmpty) return b.length;
    if (b.isEmpty) return a.length;

    final matrix = List<List<int>>.generate(
      a.length + 1,
      (_) => List<int>.filled(b.length + 1, 0),
      growable: false,
    );
    for (var i = 0; i <= a.length; i++) {
      matrix[i][0] = i;
    }
    for (var j = 0; j <= b.length; j++) {
      matrix[0][j] = j;
    }

    for (var i = 1; i <= a.length; i++) {
      for (var j = 1; j <= b.length; j++) {
        final cost = a[i - 1] == b[j - 1] ? 0 : 1;
        final deletion = matrix[i - 1][j] + 1;
        final insertion = matrix[i][j - 1] + 1;
        final substitution = matrix[i - 1][j - 1] + cost;
        matrix[i][j] = [
          deletion,
          insertion,
          substitution,
        ].reduce((left, right) => left < right ? left : right);
      }
    }
    return matrix[a.length][b.length];
  }

  double _tokenSimilarity(String a, String b) {
    final left = a.split(' ').where((token) => token.trim().isNotEmpty).toSet();
    final right =
        b.split(' ').where((token) => token.trim().isNotEmpty).toSet();
    if (left.isEmpty && right.isEmpty) return 1;
    if (left.isEmpty || right.isEmpty) return 0;
    final intersection = left.intersection(right).length.toDouble();
    final union = left.union(right).length.toDouble();
    return union == 0 ? 0 : intersection / union;
  }

  double _prefixSimilarity(String a, String b) {
    if (a.isEmpty || b.isEmpty) return 0;
    final minLen = a.length < b.length ? a.length : b.length;
    var common = 0;
    for (var i = 0; i < minLen; i++) {
      if (a[i] != b[i]) break;
      common++;
    }
    return minLen == 0 ? 0 : common / minLen;
  }

  bool _hasNumericConflict(String a, String b) {
    final left = _extractNumbers(a);
    final right = _extractNumbers(b);
    if (left.isEmpty || right.isEmpty) return false;
    if (left.length != right.length) return true;
    for (var i = 0; i < left.length; i++) {
      if (left[i] != right[i]) return true;
    }
    return false;
  }

  List<String> _extractNumbers(String text) {
    final cleaned = text.replaceAll(RegExp(r'\bx\d+\b', caseSensitive: false), '');
    return RegExp(r'\d+(?:[.,]\d+)?')
        .allMatches(cleaned)
        .map((match) => match.group(0)?.replaceAll(',', '.') ?? '')
        .where((value) => value.isNotEmpty)
        .toList(growable: false);
  }

  bool _hasUnitConflict(String a, String b) {
    final left = _extractUnits(a);
    final right = _extractUnits(b);
    if (left.isEmpty || right.isEmpty) return false;
    for (final unit in left) {
      if (right.contains(unit)) {
        return false;
      }
    }
    return true;
  }

  Set<String> _extractUnits(String text) {
    return RegExp(r'\b(cc|ml|l|lt|lts|kg|g|gr)\b')
        .allMatches(text)
        .map((match) => match.group(0) ?? '')
        .where((value) => value.isNotEmpty)
        .toSet();
  }
}
