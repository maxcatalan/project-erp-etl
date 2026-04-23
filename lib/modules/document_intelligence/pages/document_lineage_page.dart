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
  List<DocumentLineMatch> _matches = const <DocumentLineMatch>[];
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
      final results = await Future.wait([
        _service.getIngestionById(widget.ingestionId),
        _service.listLineMatchesForIngestion(widget.ingestionId),
      ]);
      final ingestion = results[0] as DocumentIngestion?;
      if (!mounted) return;
      setState(() {
        _ingestion = ingestion;
        _matches = results[1] as List<DocumentLineMatch>;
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
    final template = _ingestion == null
        ? const DocumentTemplateConfig()
        : _templateFromIngestion(_ingestion!);
    final lineColumns =
        _ingestion?.lines.expand((line) => line.keys).toSet().length ?? 0;
    final matchedCount = _matches
        .where((match) => match.resolutionStatus == 'matched')
        .length;
    final erpOutput = _ingestion?.normalizedPayload['erp_output'];
    final erpOutputCount = erpOutput is List ? erpOutput.length : 0;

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
                                  'Lineage operativo',
                                  style: theme.textTheme.headlineSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'Vista tipo Test-2: origen del documento, tabla detectada, transforms, matching y salida ERP para esta ingesta.',
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                          Wrap(
                            spacing: 12,
                            runSpacing: 12,
                            children: [
                              _StageSummaryCard(
                                title: 'Invoice Table',
                                subtitle:
                                    '${_ingestion!.lineCount} lineas · $lineColumns columnas',
                                details:
                                    'Matching: ${template.matchingColumn ?? 'sin columna'}',
                              ),
                              _StageSummaryCard(
                                title: 'Transforms',
                                subtitle:
                                    '${template.variables.length} variables · ${template.rowFilters.length} filtros',
                                details:
                                    '${template.columnMappings.length} mappings ERP',
                              ),
                              _StageSummaryCard(
                                title: 'Matching',
                                subtitle:
                                    '$matchedCount / ${_matches.length} resueltas',
                                details:
                                    template.matchingConfig.isEmpty
                                        ? 'config global'
                                        : 'config template',
                              ),
                              _StageSummaryCard(
                                title: 'ERP Output',
                                subtitle:
                                    '$erpOutputCount filas salida',
                                details:
                                    '${template.totalValueColumns.length} columnas total',
                              ),
                            ],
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

  DocumentTemplateConfig _templateFromIngestion(DocumentIngestion ingestion) {
    final rawTemplate = ingestion.normalizedPayload['template'];
    if (rawTemplate is Map) {
      return DocumentTemplateConfig.fromJson(
        Map<String, dynamic>.from(rawTemplate),
      );
    }
    return const DocumentTemplateConfig();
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

class _StageSummaryCard extends StatelessWidget {
  const _StageSummaryCard({
    required this.title,
    required this.subtitle,
    required this.details,
  });

  final String title;
  final String subtitle;
  final String details;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: 240,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.45),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(subtitle),
          const SizedBox(height: 4),
          Text(
            details,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
