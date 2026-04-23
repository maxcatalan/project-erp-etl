import 'dart:convert';

import 'package:flutter/material.dart';

import '../../../shared/widgets/branded_loading.dart';
import '../../../shared/widgets/main_layout.dart';
import '../models/document_intelligence_models.dart';
import '../services/document_intelligence_service.dart';

class DocumentLineagePage extends StatefulWidget {
  const DocumentLineagePage({
    super.key,
    required this.ingestionId,
  });

  final String ingestionId;

  @override
  State<DocumentLineagePage> createState() => _DocumentLineagePageState();
}

class _DocumentLineagePageState extends State<DocumentLineagePage> {
  final DocumentIntelligenceService _service = DocumentIntelligenceService();

  bool _isLoading = true;
  DocumentIngestion? _ingestion;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final ingestion = await _service.getIngestionById(widget.ingestionId);
      if (!mounted) return;
      setState(() {
        _ingestion = ingestion;
        if (ingestion == null) {
          _errorMessage = 'No se encontro la ingesta solicitada.';
        }
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'No se pudo cargar el lineage: $error';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return MainLayout(
      title: 'Data Lineage',
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: _isLoading
            ? const Center(child: BrandedLoading())
            : _errorMessage != null
                ? Center(child: Text(_errorMessage!))
                : _ingestion == null
                    ? const SizedBox.shrink()
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.surface,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: theme.colorScheme.outlineVariant
                                    .withValues(alpha: 0.5),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Vista experimental oculta',
                                  style: theme.textTheme.headlineSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'Data Lineage queda disponible como vista interna. Por ahora muestra el payload bruto y el payload normalizado de una ingesta para trazabilidad.',
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                          Expanded(
                            child: LayoutBuilder(
                              builder: (context, constraints) {
                                final useStackedLayout =
                                    constraints.maxWidth < 1100;

                                if (useStackedLayout) {
                                  return Column(
                                    children: [
                                      Expanded(
                                        child: _JsonPanel(
                                          title: 'Raw payload',
                                          value: _ingestion!.rawPayload,
                                        ),
                                      ),
                                      const SizedBox(height: 16),
                                      Expanded(
                                        child: _JsonPanel(
                                          title: 'Normalized payload',
                                          value: _ingestion!.normalizedPayload,
                                        ),
                                      ),
                                    ],
                                  );
                                }

                                return Row(
                                  children: [
                                    Expanded(
                                      child: _JsonPanel(
                                        title: 'Raw payload',
                                        value: _ingestion!.rawPayload,
                                      ),
                                    ),
                                    const SizedBox(width: 16),
                                    Expanded(
                                      child: _JsonPanel(
                                        title: 'Normalized payload',
                                        value: _ingestion!.normalizedPayload,
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                          ),
                        ],
                      ),
      ),
    );
  }
}

class _JsonPanel extends StatelessWidget {
  const _JsonPanel({
    required this.title,
    required this.value,
  });

  final String title;
  final Map<String, dynamic> value;

  @override
  Widget build(BuildContext context) {
    final formatted = const JsonEncoder.withIndent('  ').convert(value);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: Theme.of(context)
              .colorScheme
              .outlineVariant
              .withValues(alpha: 0.5),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: SingleChildScrollView(
              child: SelectableText(
                formatted,
                style: const TextStyle(fontFamily: 'monospace'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
