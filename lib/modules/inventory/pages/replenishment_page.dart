import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/replenishment_suggestion.dart';
import '../services/replenishment_service.dart';

class ReplenishmentPage extends StatefulWidget {
  const ReplenishmentPage({super.key});

  @override
  State<ReplenishmentPage> createState() => _ReplenishmentPageState();
}

class _ReplenishmentPageState extends State<ReplenishmentPage> {
  late final ReplenishmentService _service;
  List<ReplenishmentSuggestion> _suggestions = [];
  bool _loading = false;
  bool _generating = false;
  int _lookbackDays = 90;
  String? _error;

  @override
  void initState() {
    super.initState();
    _service = ReplenishmentService(Supabase.instance.client);
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final list = await _service.getPendingSuggestions();
      setState(() => _suggestions = list);
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      setState(() => _loading = false);
    }
  }

  Future<void> _generate() async {
    setState(() { _generating = true; _error = null; });
    try {
      final count = await _service.generateSuggestions(lookbackDays: _lookbackDays);
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$count suggestions generated')),
        );
      }
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      setState(() => _generating = false);
    }
  }

  Future<void> _approveAll() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Approve all?'),
        content: Text('Apply ${_suggestions.length} Min/Max updates to products.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Approve all')),
        ],
      ),
    );
    if (confirm != true) return;

    setState(() => _loading = true);
    try {
      final count = await _service.approveAll();
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$count products updated'), backgroundColor: Colors.green),
        );
      }
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      setState(() => _loading = false);
    }
  }

  Future<void> _approve(ReplenishmentSuggestion s) async {
    try {
      await _service.approveSuggestion(s.id);
      setState(() => _suggestions.removeWhere((x) => x.id == s.id));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Applied'), backgroundColor: Colors.green),
        );
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  Future<void> _reject(ReplenishmentSuggestion s) async {
    await _service.rejectSuggestion(s.id);
    setState(() => _suggestions.removeWhere((x) => x.id == s.id));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Replenishment'),
        actions: [
          if (_suggestions.isNotEmpty)
            FilledButton.icon(
              onPressed: _loading ? null : _approveAll,
              icon: const Icon(Icons.check_circle_outline, size: 18),
              label: Text('Approve all (${_suggestions.length})'),
            ),
          const SizedBox(width: 8),
          _LookbackSelector(
            value: _lookbackDays,
            onChanged: (v) => setState(() => _lookbackDays = v),
          ),
          const SizedBox(width: 8),
          FilledButton.tonalIcon(
            onPressed: _generating ? null : _generate,
            icon: _generating
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.refresh, size: 18),
            label: const Text('Run calculation'),
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: _build(theme),
    );
  }

  Widget _build(ThemeData theme) {
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
            const SizedBox(height: 12),
            OutlinedButton(onPressed: _load, child: const Text('Retry')),
          ],
        ),
      );
    }

    if (_loading) return const Center(child: CircularProgressIndicator());

    if (_suggestions.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.inventory_2_outlined, size: 64, color: theme.colorScheme.outline),
            const SizedBox(height: 16),
            Text('No pending suggestions', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(
              'Click "Run calculation" to analyze the last $_lookbackDays days of sales\nand generate Min/Max suggestions.',
              textAlign: TextAlign.center,
              style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      );
    }

    return Column(
      children: [
        _SummaryBar(suggestions: _suggestions),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: _suggestions.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (_, i) => _SuggestionCard(
              suggestion: _suggestions[i],
              onApprove: () => _approve(_suggestions[i]),
              onReject: () => _reject(_suggestions[i]),
            ),
          ),
        ),
      ],
    );
  }
}

class _SummaryBar extends StatelessWidget {
  final List<ReplenishmentSuggestion> suggestions;
  const _SummaryBar({required this.suggestions});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final increases = suggestions.where((s) => s.minDelta > 0).length;
    final decreases = suggestions.where((s) => s.minDelta < 0).length;
    return Container(
      color: theme.colorScheme.surfaceContainerLow,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      child: Row(
        children: [
          _Chip(label: '${suggestions.length} pending', icon: Icons.pending_outlined),
          const SizedBox(width: 16),
          _Chip(label: '$increases to increase', icon: Icons.arrow_upward, color: Colors.orange),
          const SizedBox(width: 16),
          _Chip(label: '$decreases to decrease', icon: Icons.arrow_downward, color: Colors.blue),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color? color;
  const _Chip({required this.label, required this.icon, this.color});

  @override
  Widget build(BuildContext context) {
    final c = color ?? Theme.of(context).colorScheme.primary;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: c),
        const SizedBox(width: 4),
        Text(label, style: TextStyle(color: c, fontWeight: FontWeight.w500, fontSize: 13)),
      ],
    );
  }
}

class _SuggestionCard extends StatelessWidget {
  final ReplenishmentSuggestion suggestion;
  final VoidCallback onApprove;
  final VoidCallback onReject;

  const _SuggestionCard({
    required this.suggestion,
    required this.onApprove,
    required this.onReject,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = suggestion;

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s.productName, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
                      if (s.productSku != null)
                        Text('SKU: ${s.productSku}', style: TextStyle(color: theme.colorScheme.onSurfaceVariant, fontSize: 12)),
                    ],
                  ),
                ),
                _ServiceLevelBadge(level: s.serviceLevel),
              ],
            ),
            const SizedBox(height: 12),
            // Min/Max comparison
            Row(
              children: [
                Expanded(child: _MinMaxBlock(label: 'Current', min: s.currentMin, max: s.currentMax, theme: theme)),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12),
                  child: Icon(Icons.arrow_forward, size: 20),
                ),
                Expanded(child: _MinMaxBlock(
                  label: 'Suggested',
                  min: s.suggestedMin,
                  max: s.suggestedMax,
                  theme: theme,
                  highlight: true,
                  minDelta: s.minDelta,
                  maxDelta: s.maxDelta,
                )),
              ],
            ),
            const SizedBox(height: 12),
            // Stats row
            Wrap(
              spacing: 16,
              runSpacing: 4,
              children: [
                _Stat(label: 'Avg/day', value: s.avgDailySales.toStringAsFixed(1)),
                _Stat(label: 'Std dev', value: s.stdDevSales.toStringAsFixed(1)),
                _Stat(label: 'Safety stock', value: '${s.safetyStock}'),
                _Stat(label: 'Lead time', value: '${s.leadTimeDays}d'),
                _Stat(label: 'Lookback', value: '${s.lookbackDays}d'),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                OutlinedButton(
                  onPressed: onReject,
                  style: OutlinedButton.styleFrom(foregroundColor: theme.colorScheme.error),
                  child: const Text('Skip'),
                ),
                const SizedBox(width: 8),
                FilledButton(onPressed: onApprove, child: const Text('Apply')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MinMaxBlock extends StatelessWidget {
  final String label;
  final int min;
  final int max;
  final ThemeData theme;
  final bool highlight;
  final int? minDelta;
  final int? maxDelta;

  const _MinMaxBlock({
    required this.label,
    required this.min,
    required this.max,
    required this.theme,
    this.highlight = false,
    this.minDelta,
    this.maxDelta,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: highlight ? theme.colorScheme.primaryContainer.withOpacity(0.4) : theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(8),
        border: highlight ? Border.all(color: theme.colorScheme.primary.withOpacity(0.3)) : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(fontSize: 11, color: theme.colorScheme.onSurfaceVariant, fontWeight: FontWeight.w500)),
          const SizedBox(height: 4),
          Row(children: [
            Text('Min: ', style: TextStyle(fontSize: 12, color: theme.colorScheme.onSurfaceVariant)),
            Text('$min', style: const TextStyle(fontWeight: FontWeight.bold)),
            if (minDelta != null && minDelta != 0) ...[
              const SizedBox(width: 4),
              _Delta(delta: minDelta!),
            ],
          ]),
          Row(children: [
            Text('Max: ', style: TextStyle(fontSize: 12, color: theme.colorScheme.onSurfaceVariant)),
            Text('$max', style: const TextStyle(fontWeight: FontWeight.bold)),
            if (maxDelta != null && maxDelta != 0) ...[
              const SizedBox(width: 4),
              _Delta(delta: maxDelta!),
            ],
          ]),
        ],
      ),
    );
  }
}

class _Delta extends StatelessWidget {
  final int delta;
  const _Delta({required this.delta});

  @override
  Widget build(BuildContext context) {
    final up = delta > 0;
    return Text(
      '${up ? '+' : ''}$delta',
      style: TextStyle(
        fontSize: 11,
        color: up ? Colors.orange : Colors.blue,
        fontWeight: FontWeight.w600,
      ),
    );
  }
}

class _ServiceLevelBadge extends StatelessWidget {
  final double level;
  const _ServiceLevelBadge({required this.level});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.green.withOpacity(0.15),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        '${(level * 100).toInt()}% SL',
        style: const TextStyle(fontSize: 11, color: Colors.green, fontWeight: FontWeight.w600),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final String label;
  final String value;
  const _Stat({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return RichText(
      text: TextSpan(
        style: TextStyle(fontSize: 12, color: theme.colorScheme.onSurfaceVariant),
        children: [
          TextSpan(text: '$label: '),
          TextSpan(text: value, style: const TextStyle(fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

class _LookbackSelector extends StatelessWidget {
  final int value;
  final ValueChanged<int> onChanged;
  const _LookbackSelector({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return DropdownButton<int>(
      value: value,
      underline: const SizedBox(),
      items: const [
        DropdownMenuItem(value: 30, child: Text('30 days')),
        DropdownMenuItem(value: 60, child: Text('60 days')),
        DropdownMenuItem(value: 90, child: Text('90 days')),
        DropdownMenuItem(value: 180, child: Text('180 days')),
      ],
      onChanged: (v) { if (v != null) onChanged(v); },
    );
  }
}
