class ReplenishmentSuggestion {
  final String id;
  final String tenantId;
  final String productId;
  final String productName;
  final String? productSku;
  final int currentMin;
  final int currentMax;
  final int suggestedMin;
  final int suggestedMax;
  final double avgDailySales;
  final double stdDevSales;
  final int leadTimeDays;
  final double serviceLevelZ;
  final int safetyStock;
  final int lookbackDays;
  final String status;
  final DateTime createdAt;
  final DateTime? reviewedAt;

  const ReplenishmentSuggestion({
    required this.id,
    required this.tenantId,
    required this.productId,
    required this.productName,
    this.productSku,
    required this.currentMin,
    required this.currentMax,
    required this.suggestedMin,
    required this.suggestedMax,
    required this.avgDailySales,
    required this.stdDevSales,
    required this.leadTimeDays,
    required this.serviceLevelZ,
    required this.safetyStock,
    required this.lookbackDays,
    required this.status,
    required this.createdAt,
    this.reviewedAt,
  });

  factory ReplenishmentSuggestion.fromJson(Map<String, dynamic> j) {
    return ReplenishmentSuggestion(
      id: j['id'] as String,
      tenantId: j['tenant_id'] as String,
      productId: j['product_id'] as String,
      productName: j['product_name'] as String,
      productSku: j['product_sku'] as String?,
      currentMin: (j['current_min'] as num).toInt(),
      currentMax: (j['current_max'] as num).toInt(),
      suggestedMin: (j['suggested_min'] as num).toInt(),
      suggestedMax: (j['suggested_max'] as num).toInt(),
      avgDailySales: (j['avg_daily_sales'] as num).toDouble(),
      stdDevSales: (j['std_dev_sales'] as num).toDouble(),
      leadTimeDays: (j['lead_time_days'] as num).toInt(),
      serviceLevelZ: (j['service_level_z'] as num).toDouble(),
      safetyStock: (j['safety_stock'] as num).toInt(),
      lookbackDays: (j['lookback_days'] as num).toInt(),
      status: j['status'] as String,
      createdAt: DateTime.parse(j['created_at'] as String),
      reviewedAt: j['reviewed_at'] != null
          ? DateTime.parse(j['reviewed_at'] as String)
          : null,
    );
  }

  int get minDelta => suggestedMin - currentMin;
  int get maxDelta => suggestedMax - currentMax;
  bool get isPending => status == 'pending';

  double get serviceLevel {
    if (serviceLevelZ >= 2.326) return 0.99;
    if (serviceLevelZ >= 2.054) return 0.98;
    if (serviceLevelZ >= 1.881) return 0.97;
    if (serviceLevelZ >= 1.645) return 0.95;
    if (serviceLevelZ >= 1.282) return 0.90;
    if (serviceLevelZ >= 1.036) return 0.85;
    return 0.80;
  }
}
