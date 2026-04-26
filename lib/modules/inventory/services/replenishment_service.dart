import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/replenishment_suggestion.dart';

class ReplenishmentService {
  final SupabaseClient _db;

  ReplenishmentService(this._db);

  Future<int> generateSuggestions({int lookbackDays = 90}) async {
    final res = await _db.rpc('generate_replenishment_suggestions', params: {
      'p_tenant_id': _tenantId,
      'p_lookback_days': lookbackDays,
    });
    return (res as num).toInt();
  }

  Future<List<ReplenishmentSuggestion>> getPendingSuggestions() async {
    final res = await _db
        .from('replenishment_suggestions')
        .select()
        .eq('status', 'pending')
        .order('avg_daily_sales', ascending: false);
    return (res as List)
        .map((j) => ReplenishmentSuggestion.fromJson(j as Map<String, dynamic>))
        .toList();
  }

  Future<void> approveSuggestion(String suggestionId) async {
    await _db.rpc('approve_replenishment_suggestion', params: {
      'p_suggestion_id': suggestionId,
      'p_user_id': _db.auth.currentUser!.id,
    });
  }

  Future<int> approveAll() async {
    final res = await _db.rpc('approve_all_replenishment_suggestions', params: {
      'p_tenant_id': _tenantId,
      'p_user_id': _db.auth.currentUser!.id,
    });
    return (res as num).toInt();
  }

  Future<void> rejectSuggestion(String suggestionId) async {
    await _db
        .from('replenishment_suggestions')
        .update({'status': 'rejected', 'reviewed_at': DateTime.now().toIso8601String()})
        .eq('id', suggestionId);
  }

  Future<void> updateProductReplenishmentConfig(
    String productId, {
    required int leadTimeDays,
    required double serviceLevelTarget,
    required int reviewPeriodDays,
    required bool enabled,
  }) async {
    await _db.from('products').update({
      'lead_time_days': leadTimeDays,
      'service_level_target': serviceLevelTarget,
      'review_period_days': reviewPeriodDays,
      'is_replenishment_enabled': enabled,
    }).eq('id', productId);
  }

  Future<void> setOverride(String productId, bool override) async {
    await _db
        .from('products')
        .update({'replenishment_override': override})
        .eq('id', productId);
  }

  String get _tenantId {
    final meta = _db.auth.currentUser?.userMetadata;
    return meta?['tenant_id'] as String? ?? '';
  }
}
