import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../shared/widgets/branded_loading.dart';
import '../../../shared/widgets/main_layout.dart';
import '../models/document_intelligence_models.dart';
import '../services/document_intelligence_service.dart';

class DocumentIntelligencePage extends StatefulWidget {
  const DocumentIntelligencePage({super.key});

  @override
  State<DocumentIntelligencePage> createState() =>
      _DocumentIntelligencePageState();
}

class _DocumentIntelligencePageState extends State<DocumentIntelligencePage> {
  final DocumentIntelligenceService _service = DocumentIntelligenceService();

  bool _isLoading = true;
  bool _isProcessing = false;
  String? _errorMessage;
  List<DocumentIngestion> _ingestions = const <DocumentIngestion>[];
  List<DocumentIntelligenceSupplierOverview> _suppliers =
      const <DocumentIntelligenceSupplierOverview>[];
  List<DocumentIntelligenceErpProfile> _erps =
      const <DocumentIntelligenceErpProfile>[];
  String? _selectedSupplierId;
  String? _selectedErpId;

  @override
  void initState() {
    super.initState();
    _loadIngestions();
  }

  Future<void> _loadIngestions() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final results = await Future.wait([
        _service.listIngestions(),
        _service.listSupplierOverviews(limit: 200),
        _service.listErpProfiles(),
        _service.getDefaultErpId(),
      ]);
      if (!mounted) return;
      final erps = results[2] as List<DocumentIntelligenceErpProfile>;
      final defaultErpId = results[3] as String?;
      setState(() {
        _ingestions = results[0] as List<DocumentIngestion>;
        _suppliers = results[1] as List<DocumentIntelligenceSupplierOverview>;
        _erps = erps;
        if (_selectedSupplierId != null &&
            !_suppliers.any((supplier) => supplier.id == _selectedSupplierId)) {
          _selectedSupplierId = null;
        }
        final existingErpStillValid = _selectedErpId != null &&
            erps.any((erp) => erp.id == _selectedErpId);
        if (!existingErpStillValid) {
          _selectedErpId = defaultErpId != null &&
                  erps.any((erp) => erp.id == defaultErpId)
              ? defaultErpId
              : (erps.isNotEmpty ? erps.first.id : null);
        }
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'No se pudo cargar el historial: $error';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _pickAndAnalyze() async {
    setState(() {
      _isProcessing = true;
      _errorMessage = null;
    });

    try {
      final result = await FilePicker.platform.pickFiles(
        allowMultiple: false,
        withData: true,
        type: FileType.custom,
        allowedExtensions: const <String>[
          'xml',
          'pdf',
          'jpg',
          'jpeg',
          'png',
          'webp',
        ],
      );

      final pickedFile = result?.files.single;
      if (pickedFile == null) {
        if (!mounted) return;
        setState(() {
          _isProcessing = false;
        });
        return;
      }

      final bytes = pickedFile.bytes;
      if (bytes == null || bytes.isEmpty) {
        throw StateError(
          'El archivo seleccionado no pudo leerse en memoria.',
        );
      }

      final mimeType = _inferMimeType(pickedFile);
      DocumentIntelligenceSupplierOverview? selectedSupplier;
      for (final supplier in _suppliers) {
        if (supplier.id == _selectedSupplierId) {
          selectedSupplier = supplier;
          break;
        }
      }
      await _service.createAndAnalyzeDocument(
        bytes: bytes,
        filename: pickedFile.name,
        mimeType: mimeType,
        supplierId: selectedSupplier?.id,
        erpId: _selectedErpId,
        supplierName: selectedSupplier?.name,
      );

      await _loadIngestions();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'No se pudo procesar el documento: $error';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isProcessing = false;
        });
      }
    }
  }

  String _inferMimeType(PlatformFile file) {
    final extension = file.extension?.toLowerCase();
    switch (extension) {
      case 'xml':
        return 'text/xml';
      case 'pdf':
        return 'application/pdf';
      case 'png':
        return 'image/png';
      case 'webp':
        return 'image/webp';
      case 'jpg':
      case 'jpeg':
      default:
        return 'image/jpeg';
    }
  }

  @override
  Widget build(BuildContext context) {
    return MainLayout(
      title: 'Read & Transform',
      child: RefreshIndicator(
        onRefresh: _loadIngestions,
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            _buildIntroCard(context),
            const SizedBox(height: 16),
            if (_errorMessage != null) ...[
              _buildErrorCard(context),
              const SizedBox(height: 16),
            ],
            _buildHistoryHeader(context),
            const SizedBox(height: 12),
            if (_isLoading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(child: BrandedLoading()),
              )
            else if (_ingestions.isEmpty)
              _buildEmptyState(context)
            else
              ..._ingestions.map((ingestion) => Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _buildIngestionCard(context, ingestion),
                  )),
          ],
        ),
      ),
    );
  }

  Widget _buildIntroCard(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: theme.colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  Icons.document_scanner_outlined,
                  color: theme.colorScheme.primary,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Read & Transform',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Submódulo operativo del workspace DTE + OCR Inteligente para leer XML, PDF e imágenes y normalizarlos con Gemini 3.1 Flash-Lite.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          if (_suppliers.isNotEmpty) ...[
            DropdownButtonFormField<String?>(
              initialValue: _selectedSupplierId,
              decoration: const InputDecoration(
                labelText: 'Proveedor / plantilla',
                helperText:
                    'Opcional. Si el proveedor tiene plantilla, se usara al analizar.',
                border: OutlineInputBorder(),
              ),
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('Auto / sin plantilla fija'),
                ),
                ..._suppliers.map(
                  (supplier) => DropdownMenuItem<String?>(
                    value: supplier.id,
                    child: Text(
                      supplier.configCount > 0
                          ? '${supplier.name} (${supplier.configCount} configs)'
                          : supplier.name,
                    ),
                  ),
                ),
              ],
              onChanged: _isProcessing
                  ? null
                  : (value) => setState(() {
                        _selectedSupplierId = value;
                      }),
            ),
            const SizedBox(height: 18),
          ],
          if (_erps.isNotEmpty) ...[
            DropdownButtonFormField<String?>(
              initialValue: _selectedErpId,
              decoration: const InputDecoration(
                labelText: 'ERP destino',
                helperText:
                    'Compat Test-2: la plantilla se resuelve por proveedor + ERP + método.',
                border: OutlineInputBorder(),
              ),
              items: _erps
                  .map(
                    (erp) => DropdownMenuItem<String?>(
                      value: erp.id,
                      child: Text(erp.isDefault ? '${erp.name} (default)' : erp.name),
                    ),
                  )
                  .toList(growable: false),
              onChanged: _isProcessing
                  ? null
                  : (value) => setState(() {
                        _selectedErpId = value;
                      }),
            ),
            const SizedBox(height: 18),
          ],
          const Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _Pill(label: 'Gemini 3.1 Flash-Lite'),
              _Pill(label: 'Supabase tenant-first'),
              _Pill(label: 'Stage: Read & Transform'),
              _Pill(label: 'Módulo completo'),
            ],
          ),
          const SizedBox(height: 18),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              OutlinedButton.icon(
                onPressed: () => context.go('/document-intelligence'),
                icon: const Icon(Icons.dashboard_outlined),
                label: const Text('Volver al módulo'),
              ),
              FilledButton.icon(
                onPressed: _isProcessing ? null : _pickAndAnalyze,
                icon: _isProcessing
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.upload_file),
                label: Text(
                  _isProcessing ? 'Procesando...' : 'Subir y analizar',
                ),
              ),
              OutlinedButton.icon(
                onPressed: _isLoading ? null : _loadIngestions,
                icon: const Icon(Icons.refresh),
                label: const Text('Recargar'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildErrorCard(BuildContext context) {
    return Card(
      color: Theme.of(context).colorScheme.errorContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Text(
          _errorMessage!,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onErrorContainer,
          ),
        ),
      ),
    );
  }

  Widget _buildHistoryHeader(BuildContext context) {
    return Row(
      children: [
        Text(
          'Documentos recientes',
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
        ),
        const Spacer(),
        Text(
          '${_ingestions.length} registros',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: Theme.of(context)
              .colorScheme
              .outlineVariant
              .withValues(alpha: 0.6),
        ),
      ),
      child: Column(
        children: [
          Icon(
            Icons.inbox_outlined,
            size: 40,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 12),
          Text(
            'Todavia no hay documentos procesados',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Text(
            'Sube un XML, PDF o imagen para crear la primera ingesta del modulo.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
          ),
        ],
      ),
    );
  }

  Widget _buildIngestionCard(
    BuildContext context,
    DocumentIngestion ingestion,
  ) {
    final theme = Theme.of(context);
    final documentDate = ingestion.documentDate;
    final total = ingestion.documentTotal;

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _showDetails(context, ingestion),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _SourceIcon(sourceType: ingestion.sourceType),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          ingestion.displaySupplierName,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          ingestion.sourceFilename ?? 'Documento sin nombre',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  _StatusChip(status: ingestion.status),
                ],
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _MetaChip(
                    icon: Icons.receipt_long_outlined,
                    label: ingestion.displayDocumentNumber,
                  ),
                  _MetaChip(
                    icon: Icons.format_list_numbered,
                    label: '${ingestion.lineCount} lineas',
                  ),
                  if (documentDate != null)
                    _MetaChip(
                      icon: Icons.calendar_today_outlined,
                      label:
                          '${documentDate.day}/${documentDate.month}/${documentDate.year}',
                    ),
                  if (total != null)
                    _MetaChip(
                      icon: Icons.payments_outlined,
                      label:
                          '${ingestion.currency} ${total.toStringAsFixed(2)}',
                    ),
                ],
              ),
              if (ingestion.errorMessage != null &&
                  ingestion.errorMessage!.trim().isNotEmpty) ...[
                const SizedBox(height: 14),
                Text(
                  ingestion.errorMessage!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showDetails(
    BuildContext context,
    DocumentIngestion ingestion,
  ) async {
    const jsonEncoder = JsonEncoder.withIndent('  ');
    final normalized = jsonEncoder.convert(ingestion.normalizedPayload);

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(ingestion.sourceFilename ?? 'Detalle de documento'),
          content: SizedBox(
            width: 760,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Normalizado',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Theme.of(context)
                          .colorScheme
                          .surfaceContainerHighest
                          .withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: SelectableText(
                      normalized,
                      style: const TextStyle(fontFamily: 'monospace'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            if (ingestion.supplierId != null &&
                ingestion.status == DocumentIngestionStatus.analyzed)
              TextButton(
                onPressed: () async {
                  Navigator.of(dialogContext).pop();
                  await _saveTemplateFromIngestion(ingestion);
                },
                child: const Text('Guardar plantilla'),
              ),
            if (ingestion.status == DocumentIngestionStatus.analyzed ||
                ingestion.status == DocumentIngestionStatus.reviewed)
              TextButton(
                onPressed: () async {
                  Navigator.of(dialogContext).pop();
                  await _createPurchaseDraft(ingestion);
                },
                child: const Text('Crear borrador compra'),
              ),
            TextButton(
              onPressed: () async {
                Navigator.of(dialogContext).pop();
                await _verifyColumns(ingestion);
              },
              child: const Text('Verificar columnas'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cerrar'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _saveTemplateFromIngestion(DocumentIngestion ingestion) async {
    setState(() {
      _isProcessing = true;
      _errorMessage = null;
    });
    try {
      await _service.createConfigFromIngestion(ingestion.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Plantilla guardada desde documento.')),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'No se pudo guardar la plantilla: $error';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isProcessing = false;
        });
      }
    }
  }

  Future<void> _createPurchaseDraft(DocumentIngestion ingestion) async {
    setState(() {
      _isProcessing = true;
      _errorMessage = null;
    });
    try {
      final result = await _service.createPurchaseDraftFromIngestion(
        ingestion.id,
      );
      await _loadIngestions();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Borrador ${result.invoiceNumber} creado con ${result.itemCount} lineas'
            '${result.unmatchedCount > 0 ? ' (${result.unmatchedCount} sin match)' : ''}.',
          ),
          action: SnackBarAction(
            label: 'Abrir',
            onPressed: () => context.go('/purchases/${result.invoiceId}'),
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'No se pudo crear el borrador: $error';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isProcessing = false;
        });
      }
    }
  }

  Future<void> _verifyColumns(DocumentIngestion ingestion) async {
    setState(() {
      _isProcessing = true;
      _errorMessage = null;
    });
    try {
      await _service.verifyColumns(ingestion.id);
      await _loadIngestions();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'No se pudieron verificar columnas: $error';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isProcessing = false;
        });
      }
    }
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Theme.of(context)
            .colorScheme
            .surfaceContainerHighest
            .withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(label),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status});

  final DocumentIngestionStatus status;

  @override
  Widget build(BuildContext context) {
    final Color color = switch (status) {
      DocumentIngestionStatus.draft => Colors.grey,
      DocumentIngestionStatus.uploaded => Colors.blue,
      DocumentIngestionStatus.analyzed => Colors.green,
      DocumentIngestionStatus.reviewed => Colors.orange,
      DocumentIngestionStatus.imported => Colors.teal,
      DocumentIngestionStatus.failed => Colors.red,
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        status.name,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _SourceIcon extends StatelessWidget {
  const _SourceIcon({required this.sourceType});

  final DocumentIngestionSourceType sourceType;

  @override
  Widget build(BuildContext context) {
    final IconData icon = switch (sourceType) {
      DocumentIngestionSourceType.image => Icons.image_outlined,
      DocumentIngestionSourceType.pdf => Icons.picture_as_pdf_outlined,
      DocumentIngestionSourceType.xml => Icons.code_outlined,
    };

    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(
        icon,
        color: Theme.of(context).colorScheme.primary,
      ),
    );
  }
}

class _MetaChip extends StatelessWidget {
  const _MetaChip({
    required this.icon,
    required this.label,
  });

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Theme.of(context)
            .colorScheme
            .surfaceContainerHighest
            .withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16),
          const SizedBox(width: 6),
          Text(label),
        ],
      ),
    );
  }
}
