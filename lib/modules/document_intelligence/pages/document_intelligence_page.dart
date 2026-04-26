import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image/image.dart' as image_lib;

import '../../../shared/utils/file_download.dart';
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
  final TextEditingController _productSearchController =
      TextEditingController();

  bool _isProcessing = false;
  String? _processingLabel;
  String? _errorMessage;
  List<DocumentIntelligenceSupplierOverview> _suppliers =
      const <DocumentIntelligenceSupplierOverview>[];
  List<DocumentIntelligenceErpProfile> _erps =
      const <DocumentIntelligenceErpProfile>[];
  String? _selectedSupplierId;
  String? _selectedErpId;
  SupplierDocumentMethod _selectedMethod = SupplierDocumentMethod.image;
  List<_PendingDocumentFile> _pendingFiles = const <_PendingDocumentFile>[];
  _DocumentWorkflowStep _workflowStep = _DocumentWorkflowStep.extraction;
  DocumentIngestion? _activeIngestion;
  List<DocumentLineMatchReview> _matchReviews =
      const <DocumentLineMatchReview>[];
  List<DocumentMappingProductRecord> _mappingProducts =
      const <DocumentMappingProductRecord>[];
  bool _isLoadingMatches = false;
  bool _isLoadingMappingProducts = false;
  String? _selectedUnmatchedMatchId;
  String? _selectedMappingProductId;

  @override
  void dispose() {
    _productSearchController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _loadIngestions();
  }

  Future<void> _loadIngestions() async {
    setState(() {
      _errorMessage = null;
    });

    try {
      final suppliers = await _service.listSupplierOverviews(limit: 200);
      var erps = const <DocumentIntelligenceErpProfile>[];
      String? defaultErpId;
      try {
        final erpResults = await Future.wait([
          _service.listErpProfiles(),
          _service.getDefaultErpId(),
        ]);
        erps = erpResults[0] as List<DocumentIntelligenceErpProfile>;
        defaultErpId = erpResults[1] as String?;
      } catch (error) {
        debugPrint(
          '⚠️ [DocumentIntelligence] ERP profiles unavailable: $error',
        );
      }
      if (!mounted) return;
      setState(() {
        _suppliers = suppliers;
        _erps = erps;
        if (_selectedSupplierId != null &&
            !_suppliers.any((supplier) => supplier.id == _selectedSupplierId)) {
          _selectedSupplierId = null;
        }
        final existingErpStillValid = _selectedErpId != null &&
            erps.any((erp) => erp.id == _selectedErpId);
        if (!existingErpStillValid) {
          _selectedErpId =
              defaultErpId != null && erps.any((erp) => erp.id == defaultErpId)
                  ? defaultErpId
                  : (erps.isNotEmpty ? erps.first.id : null);
        }
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'No se pudo cargar el historial: $error';
      });
    }
  }

  Future<void> _pickFilesForMethod() async {
    final extensions = switch (_selectedMethod) {
      SupplierDocumentMethod.image => const <String>[
          'jpg',
          'jpeg',
          'png',
          'webp'
        ],
      SupplierDocumentMethod.pdf => const <String>['pdf'],
      SupplierDocumentMethod.xml => const <String>['xml'],
    };

    final result = await FilePicker.platform.pickFiles(
      allowMultiple: true,
      withData: true,
      type: FileType.custom,
      allowedExtensions: extensions,
    );

    final pickedFiles = result?.files ?? const <PlatformFile>[];
    if (pickedFiles.isEmpty) return;

    final next = <_PendingDocumentFile>[];
    for (final pickedFile in pickedFiles) {
      final bytes = pickedFile.bytes;
      if (bytes == null || bytes.isEmpty) continue;
      next.add(
        _PendingDocumentFile(
          name: pickedFile.name,
          bytes: bytes,
          mimeType: _inferMimeType(pickedFile),
          method: _selectedMethod,
        ),
      );
    }
    if (!context.mounted) return;
    setState(() {
      _pendingFiles = next;
      _errorMessage = next.isEmpty ? 'No se pudieron leer archivos.' : null;
    });
  }

  Future<void> _selectMethodAndPick(SupplierDocumentMethod method) async {
    setState(() {
      _selectedMethod = method;
      _pendingFiles = const <_PendingDocumentFile>[];
    });
    await _pickFilesForMethod();
  }

  Future<void> _analyzePendingFiles() async {
    if (_pendingFiles.isEmpty) {
      await _pickFilesForMethod();
      if (_pendingFiles.isEmpty) return;
    }

    setState(() {
      _isProcessing = true;
      _errorMessage = null;
    });

    try {
      DocumentIntelligenceSupplierOverview? selectedSupplier;
      for (final supplier in _suppliers) {
        if (supplier.id == _selectedSupplierId) {
          selectedSupplier = supplier;
          break;
        }
      }

      var processed = 0;
      DocumentIngestion? lastProcessed;
      final files = List<_PendingDocumentFile>.from(_pendingFiles);
      for (var index = 0; index < files.length; index++) {
        final pendingFile = files[index];
        if (mounted) {
          setState(() {
            _processingLabel =
                'Procesando ${index + 1}/${files.length}: ${pendingFile.name}';
          });
        }

        lastProcessed = await _service.createAndAnalyzeDocument(
          bytes: pendingFile.bytes,
          filename: pendingFile.name,
          mimeType: pendingFile.mimeType,
          supplierId: selectedSupplier?.id,
          erpId: _selectedErpId,
          supplierName: selectedSupplier?.name,
        );
        processed++;
      }

      await _loadIngestions();
      if (!mounted) return;
      setState(() {
        _pendingFiles = const <_PendingDocumentFile>[];
        if (lastProcessed != null) {
          _activeIngestion = lastProcessed;
          _workflowStep = _DocumentWorkflowStep.extraction;
          _matchReviews = const <DocumentLineMatchReview>[];
        }
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$processed documento(s) procesado(s).')),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'No se pudo procesar el documento: $error';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isProcessing = false;
          _processingLabel = null;
        });
      }
    }
  }

  Future<void> _rotatePendingImage(int index, int degrees) async {
    final file = _pendingFiles[index];
    if (!file.isImage) return;
    final decoded = image_lib.decodeImage(file.bytes);
    if (decoded == null) {
      setState(() {
        _errorMessage = 'No se pudo rotar ${file.name}.';
      });
      return;
    }
    final rotated = image_lib.copyRotate(decoded, angle: degrees);
    final encoded = Uint8List.fromList(
      image_lib.encodeJpg(rotated, quality: 95),
    );
    final next = List<_PendingDocumentFile>.from(_pendingFiles);
    next[index] = file.copyWith(
      bytes: encoded,
      mimeType: 'image/jpeg',
      compressionLabel: 'rotada',
    );
    setState(() => _pendingFiles = next);
  }

  Future<void> _compressPendingImage(
    int index,
    _ImageCompressionPreset preset,
  ) async {
    final file = _pendingFiles[index];
    if (!file.isImage) return;
    if (preset.maxDimension == null) {
      final next = List<_PendingDocumentFile>.from(_pendingFiles);
      next[index] = file.copyWith(compressionLabel: preset.label);
      setState(() => _pendingFiles = next);
      return;
    }
    final decoded = image_lib.decodeImage(file.bytes);
    if (decoded == null) {
      setState(() {
        _errorMessage = 'No se pudo comprimir ${file.name}.';
      });
      return;
    }
    var nextImage = decoded;
    final largestSide =
        decoded.width > decoded.height ? decoded.width : decoded.height;
    if (largestSide > preset.maxDimension!) {
      nextImage = image_lib.copyResize(
        decoded,
        width: decoded.width >= decoded.height ? preset.maxDimension : null,
        height: decoded.height > decoded.width ? preset.maxDimension : null,
      );
    }
    final encoded = Uint8List.fromList(
      image_lib.encodeJpg(nextImage, quality: preset.quality),
    );
    final next = List<_PendingDocumentFile>.from(_pendingFiles);
    next[index] = file.copyWith(
      bytes: encoded,
      mimeType: 'image/jpeg',
      compressionLabel: preset.label,
    );
    setState(() => _pendingFiles = next);
  }

  void _removePendingFile(int index) {
    final next = List<_PendingDocumentFile>.from(_pendingFiles)
      ..removeAt(index);
    setState(() => _pendingFiles = next);
  }

  String _methodLabel(SupplierDocumentMethod method) => switch (method) {
        SupplierDocumentMethod.image => 'Imagen',
        SupplierDocumentMethod.pdf => 'PDF',
        SupplierDocumentMethod.xml => 'XML',
      };

  IconData _methodIcon(SupplierDocumentMethod method) => switch (method) {
        SupplierDocumentMethod.image => Icons.image_outlined,
        SupplierDocumentMethod.pdf => Icons.picture_as_pdf_outlined,
        SupplierDocumentMethod.xml => Icons.code,
      };

  String _configuredMethodLabels(
    List<SupplierDocumentMethod> methods,
  ) {
    if (methods.isEmpty) return 'sin config';
    return methods.map((method) => method.name.toUpperCase()).join(', ');
  }

  String _sizeLabel(int bytes) {
    if (bytes < 1024) return '$bytes B';
    final kb = bytes / 1024;
    if (kb < 1024) return '${kb.toStringAsFixed(1)} KB';
    return '${(kb / 1024).toStringAsFixed(2)} MB';
  }

  Future<void> _loadMatchReviews(DocumentIngestion ingestion) async {
    setState(() {
      _isLoadingMatches = true;
      _errorMessage = null;
    });
    try {
      final matches = await _service.listLineMatchesForIngestion(ingestion.id);
      final reviews = await Future.wait(
        matches.map(_service.getLineMatchReview),
      );
      final products = await _service.listMappingProducts(limit: 300);
      if (!mounted) return;
      setState(() {
        _matchReviews = reviews;
        _mappingProducts = products;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'No se pudieron cargar matches: $error';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoadingMatches = false;
        });
      }
    }
  }

  Future<void> _continueToMatching() async {
    final ingestion = _activeIngestion;
    if (ingestion == null) return;
    setState(() {
      _isLoadingMatches = true;
      _errorMessage = null;
      _processingLabel = 'Preparando Product Matching...';
    });
    try {
      await _service.refreshLineMatchesForIngestion(ingestion.id);
      final matches = await _service.listLineMatchesForIngestion(ingestion.id);
      final reviews = await Future.wait(
        matches.map(_service.getLineMatchReview),
      );
      final products = await _service.listMappingProducts(limit: 300);
      if (!mounted) return;
      setState(() {
        _matchReviews = reviews;
        _mappingProducts = products;
        _workflowStep = _DocumentWorkflowStep.matching;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'No se pudo preparar matching: $error';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoadingMatches = false;
          _processingLabel = null;
        });
      }
    }
  }

  Future<void> _reloadMappingProducts() async {
    setState(() {
      _isLoadingMappingProducts = true;
      _errorMessage = null;
    });
    try {
      final products = await _service.listMappingProducts(
        search: _productSearchController.text,
        limit: 300,
      );
      if (!mounted) return;
      setState(() {
        _mappingProducts = products;
        if (_selectedMappingProductId != null &&
            !_mappingProducts.any(
              (record) => record.product.id == _selectedMappingProductId,
            )) {
          _selectedMappingProductId = null;
        }
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'No se pudo cargar mapping table: $error';
      });
    } finally {
      if (mounted) setState(() => _isLoadingMappingProducts = false);
    }
  }

  Future<void> _matchSelectedManual() async {
    final review = _matchReviews.cast<DocumentLineMatchReview?>().firstWhere(
          (item) => item?.match.id == _selectedUnmatchedMatchId,
          orElse: () => null,
        );
    final product = _mappingProducts
        .map((record) => record.product)
        .cast<DocumentProductCandidate?>()
        .firstWhere(
          (item) => item?.id == _selectedMappingProductId,
          orElse: () => null,
        );
    if (review == null || product == null) return;
    await _resolveMatchWithProduct(
      review,
      product,
      notes: 'Manual desde mapping table',
    );
    if (!mounted) return;
    setState(() {
      _selectedUnmatchedMatchId = null;
      _selectedMappingProductId = null;
    });
  }

  Future<void> _goToExport() async {
    final ingestion = _activeIngestion;
    if (ingestion == null) return;
    setState(() {
      _isProcessing = true;
      _errorMessage = null;
      _processingLabel = 'Construyendo salida final...';
    });
    try {
      final updated = await _service.buildErpOutputForIngestion(ingestion.id);
      await _loadIngestions();
      if (!mounted) return;
      setState(() {
        _activeIngestion = updated;
        _workflowStep = _DocumentWorkflowStep.export;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'No se pudo construir salida final: $error';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isProcessing = false;
          _processingLabel = null;
        });
      }
    }
  }

  Future<void> _resolveMatchWithProduct(
    DocumentLineMatchReview review,
    DocumentProductCandidate product, {
    String notes = 'Resuelto desde Read & Transform',
  }) async {
    final ingestion = _activeIngestion;
    if (ingestion == null) return;
    setState(() => _isProcessing = true);
    try {
      await _service.resolveLineMatch(
        matchId: review.match.id,
        product: product,
        score: 1,
        notes: notes,
      );
      await _loadMatchReviews(ingestion);
    } catch (error) {
      if (!mounted) return;
      setState(() => _errorMessage = 'No se pudo resolver match: $error');
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  Future<void> _acceptBestCandidate(DocumentLineMatchReview review) async {
    final best = review.bestCandidate;
    if (best == null) return;
    await _resolveMatchWithProduct(
      review,
      best.product,
      notes: 'Aceptado mejor candidato',
    );
  }

  Future<void> _reopenMatch(DocumentLineMatchReview review) async {
    final ingestion = _activeIngestion;
    if (ingestion == null) return;
    setState(() => _isProcessing = true);
    try {
      await _service.reopenLineMatch(review.match.id);
      await _loadMatchReviews(ingestion);
    } catch (error) {
      if (!mounted) return;
      setState(() => _errorMessage = 'No se pudo reabrir match: $error');
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  Future<void> _ignoreMatch(DocumentLineMatchReview review) async {
    final ingestion = _activeIngestion;
    if (ingestion == null) return;
    setState(() => _isProcessing = true);
    try {
      await _service.ignoreLineMatch(review.match.id);
      await _loadMatchReviews(ingestion);
    } catch (error) {
      if (!mounted) return;
      setState(() => _errorMessage = 'No se pudo ignorar linea: $error');
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  Future<void> _createProductForMatch(DocumentLineMatchReview review) async {
    final ingestion = _activeIngestion;
    if (ingestion == null) return;
    setState(() => _isProcessing = true);
    try {
      await _service.createProductFromLineMatch(review.match.id);
      await _loadMatchReviews(ingestion);
    } catch (error) {
      if (!mounted) return;
      setState(() => _errorMessage = 'No se pudo crear producto: $error');
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  Future<void> _searchProductForMatch(DocumentLineMatchReview review) async {
    final product = await showDialog<DocumentProductCandidate>(
      context: context,
      builder: (dialogContext) => _ProductSearchDialog(
        service: _service,
        initialQuery: review.match.rawDescription,
      ),
    );
    if (product == null) return;
    await _resolveMatchWithProduct(review, product);
  }

  Future<void> _deleteRawRow(int index) async {
    final ingestion = _activeIngestion;
    if (ingestion == null) return;
    final rows = List<Map<String, dynamic>>.from(_tableRows(ingestion));
    if (index < 0 || index >= rows.length) return;
    rows.removeAt(index);
    await _saveRawRows(rows);
  }

  Future<void> _addRawRow(List<String> columns) async {
    final ingestion = _activeIngestion;
    if (ingestion == null) return;
    final rows = List<Map<String, dynamic>>.from(_tableRows(ingestion));
    rows.add({
      for (final column in columns)
        if (column.trim().isNotEmpty) column: '',
    });
    await _saveRawRows(rows);
  }

  Future<void> _saveRawRows(List<Map<String, dynamic>> rows) async {
    final ingestion = _activeIngestion;
    if (ingestion == null) return;
    setState(() {
      _isProcessing = true;
      _errorMessage = null;
      _processingLabel = 'Guardando tabla...';
    });
    try {
      final updated = await _service.updateIngestionLines(
        ingestionId: ingestion.id,
        lines: rows,
      );
      if (!mounted) return;
      setState(() {
        _activeIngestion = updated;
        _matchReviews = const <DocumentLineMatchReview>[];
        _workflowStep = _DocumentWorkflowStep.extraction;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'No se pudo guardar tabla: $error';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isProcessing = false;
          _processingLabel = null;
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
            if (_activeIngestion != null) ...[
              _buildWorkflowPanel(context, _activeIngestion!),
              const SizedBox(height: 16),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildIntroCard(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Read and Transform Document',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 16),
          _WorkflowStepsBar(current: _workflowStep),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: theme.colorScheme.outlineVariant.withValues(alpha: 0.8),
              ),
            ),
            child: _buildReadTransformSelectors(context),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: theme.colorScheme.outlineVariant.withValues(alpha: 0.8),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      'Invoice Input',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 10),
                    _MetaChip(
                      icon: _methodIcon(_selectedMethod),
                      label: _methodLabel(_selectedMethod),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _isProcessing
                          ? null
                          : () => _selectMethodAndPick(
                                SupplierDocumentMethod.image,
                              ),
                      icon: const Icon(Icons.add_photo_alternate_outlined),
                      label: const Text('Add Image'),
                    ),
                    FilledButton.icon(
                      onPressed: _isProcessing
                          ? null
                          : () {
                              if (_selectedMethod !=
                                  SupplierDocumentMethod.image) {
                                setState(() {
                                  _selectedMethod =
                                      SupplierDocumentMethod.image;
                                  _pendingFiles =
                                      const <_PendingDocumentFile>[];
                                });
                              }
                              _analyzePendingFiles();
                            },
                      icon: _isProcessing
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.image_search_outlined),
                      label: Text(
                        _isProcessing ? 'Processing...' : 'Read Image',
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: _isProcessing
                          ? null
                          : () => _selectMethodAndPick(
                                SupplierDocumentMethod.xml,
                              ),
                      icon: const Icon(Icons.code),
                      label: const Text('Import XML (SII)'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _isProcessing
                          ? null
                          : () => _selectMethodAndPick(
                                SupplierDocumentMethod.pdf,
                              ),
                      icon: const Icon(Icons.picture_as_pdf_outlined),
                      label: const Text('Import PDF (SII)'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (_pendingFiles.isNotEmpty) ...[
            _PendingFilesPanel(
              files: _pendingFiles,
              presets: _imageCompressionPresets,
              sizeLabel: _sizeLabel,
              onRotateLeft: (index) => _rotatePendingImage(index, -90),
              onRotateRight: (index) => _rotatePendingImage(index, 90),
              onCompress: _compressPendingImage,
              onRemove: _removePendingFile,
            ),
          ] else if (!_isProcessing) ...[
            Text(
              'Select a vendor, add an image/XML/PDF, then run the extraction.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          if (_processingLabel != null) ...[
            const SizedBox(height: 10),
            Text(
              _processingLabel!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildReadTransformSelectors(BuildContext context) {
    final supplierItems = <DropdownMenuItem<String?>>[
      const DropdownMenuItem<String?>(
        value: null,
        child: Text(
          'Auto / detectar proveedor',
          overflow: TextOverflow.ellipsis,
        ),
      ),
      ..._suppliers.map(
        (supplier) => DropdownMenuItem<String?>(
          value: supplier.id,
          child: Text(
            supplier.configCount > 0
                ? '${supplier.name} (${_configuredMethodLabels(supplier.configuredMethods)})'
                : supplier.name,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 760;
        final Widget erpField = _erps.isEmpty
            ? const TextField(
                enabled: false,
                decoration: InputDecoration(
                  labelText: 'Target ERP',
                  helperText:
                      'Integrated ERP output: SKU, Nombre, Cantidad, Costo Unitario.',
                  border: OutlineInputBorder(),
                ),
              )
            : DropdownButtonFormField<String?>(
                initialValue: _selectedErpId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Target ERP',
                  helperText: 'Output columns come from this ERP template.',
                  border: OutlineInputBorder(),
                ),
                items: _erps
                    .map(
                      (erp) => DropdownMenuItem<String?>(
                        value: erp.id,
                        child: Text(
                          erp.isDefault ? '${erp.name} (default)' : erp.name,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    )
                    .toList(growable: false),
                onChanged: _isProcessing
                    ? null
                    : (value) => setState(() {
                          _selectedErpId = value;
                        }),
              );

        final supplierField = DropdownButtonFormField<String?>(
          initialValue: _selectedSupplierId,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: 'Vendor',
            helperText: _suppliers.isEmpty
                ? 'No vendors loaded yet.'
                : 'Config is resolved by vendor + ERP + method.',
            border: const OutlineInputBorder(),
          ),
          items: supplierItems,
          onChanged: _isProcessing
              ? null
              : (value) => setState(() {
                    _selectedSupplierId = value;
                  }),
        );

        if (!isWide) {
          return Column(
            children: [
              erpField,
              const SizedBox(height: 14),
              supplierField,
              const SizedBox(height: 14),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _isProcessing
                      ? null
                      : () => setState(() => _selectedSupplierId = null),
                  icon: const Icon(Icons.auto_awesome_outlined),
                  label: const Text('Auto-detect RUT'),
                ),
              ),
            ],
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: erpField),
            const SizedBox(width: 14),
            Expanded(child: supplierField),
            const SizedBox(width: 14),
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: TextButton.icon(
                onPressed: _isProcessing
                    ? null
                    : () => setState(() => _selectedSupplierId = null),
                icon: const Icon(Icons.auto_awesome_outlined),
                label: const Text('Auto-detect RUT'),
              ),
            ),
          ],
        );
      },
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

  Widget _buildWorkflowPanel(
    BuildContext context,
    DocumentIngestion ingestion,
  ) {
    final rows = _tableRows(ingestion);
    final columns = _tableColumns(ingestion, rows);
    final erpRows = _erpOutputRows(ingestion);
    final erpColumns = _columnsForRows(erpRows);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: Theme.of(context).colorScheme.outlineVariant,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  ingestion.sourceFilename ?? 'Documento activo',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ),
              IconButton(
                tooltip: 'Cerrar flujo',
                onPressed: () => setState(() {
                  _activeIngestion = null;
                  _matchReviews = const <DocumentLineMatchReview>[];
                  _workflowStep = _DocumentWorkflowStep.extraction;
                }),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_workflowStep == _DocumentWorkflowStep.extraction)
            _buildExtractionStage(context, ingestion, rows, columns)
          else if (_workflowStep == _DocumentWorkflowStep.matching)
            _buildMatchingStage(context, ingestion)
          else
            _buildExportStage(context, ingestion, erpRows, erpColumns),
        ],
      ),
    );
  }

  Widget _buildExtractionStage(
    BuildContext context,
    DocumentIngestion ingestion,
    List<Map<String, dynamic>> rows,
    List<String> columns,
  ) {
    final variables = ingestion.normalizedPayload['template'] is Map
        ? DocumentTemplateConfig.fromJson(
            Map<String, dynamic>.from(
                ingestion.normalizedPayload['template'] as Map),
          )
            .variables
            .where((variable) => variable.active)
            .toList(growable: false)
        : const <DocumentExtractionVariable>[];
    final variableColumns = variables.map((variable) => variable.name).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Raw Extraction — ${rows.length} row(s)',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        if (rows.isEmpty)
          const Text('No hay lineas extraidas.')
        else ...[
          _ExtractionSourceStrip(
            service: _service,
            ingestion: ingestion,
          ),
          const SizedBox(height: 10),
          _ExtractionTable(
            columns: columns,
            rows: rows,
            onDeleteRow: _isProcessing ? null : _deleteRawRow,
          ),
        ],
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: _isProcessing ? null : () => _addRawRow(columns),
          icon: const Icon(Icons.add),
          label: const Text('Add Row'),
        ),
        if (variableColumns.isNotEmpty) ...[
          const SizedBox(height: 18),
          Text(
            'Variable Extraction Preview',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          _ExtractionTable(columns: variableColumns, rows: rows),
        ],
        const SizedBox(height: 18),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            FilledButton.icon(
              onPressed: _isProcessing || _isLoadingMatches
                  ? null
                  : _continueToMatching,
              icon: _isLoadingMatches
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.compare_arrows),
              label: const Text('Continue to Matching'),
            ),
            OutlinedButton.icon(
              onPressed: () => _showDetails(context, ingestion),
              icon: const Icon(Icons.open_in_full),
              label: const Text('Ver detalle grande'),
            ),
            OutlinedButton.icon(
              onPressed: _isProcessing
                  ? null
                  : () => setState(() {
                        _activeIngestion = null;
                        _matchReviews = const <DocumentLineMatchReview>[];
                        _workflowStep = _DocumentWorkflowStep.extraction;
                      }),
              icon: const Icon(Icons.refresh),
              label: const Text('Discard & Re-read'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildMatchingStage(
    BuildContext context,
    DocumentIngestion ingestion,
  ) {
    final matched = _matchReviews
        .where((review) =>
            review.match.resolutionStatus == 'matched' ||
            review.match.resolutionStatus == 'created')
        .toList(growable: false);
    final unresolved = _matchReviews
        .where((review) =>
            review.match.resolutionStatus != 'matched' &&
            review.match.resolutionStatus != 'created' &&
            review.match.resolutionStatus != 'ignored')
        .toList(growable: false);
    final ignored = _matchReviews
        .where((review) => review.match.resolutionStatus == 'ignored')
        .toList(growable: false);
    matched.sort((a, b) => a.match.lineIndex.compareTo(b.match.lineIndex));
    unresolved.sort((a, b) => a.match.lineIndex.compareTo(b.match.lineIndex));
    final matchedProductIds = matched
        .map((review) =>
            review.match.matchedProductId ?? review.matchedProduct?.id ?? '')
        .where((id) => id.isNotEmpty)
        .toSet();
    final template = _templateForIngestion(ingestion);
    final mappingRows = _columnMappingRows(template);
    final variableCount =
        template?.variables.where((v) => v.active).length ?? 0;
    final mappingCount = template?.columnMappings.length ?? 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_isLoadingMatches)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(child: BrandedLoading()),
          )
        else ...[
          Text(
            'Match Invoice Items',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Text(
            'Config loaded: $variableCount variable(s), $mappingCount column mapping(s)',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
          ),
          const SizedBox(height: 8),
          _MatchSummaryBar(
            matched: matched.length,
            unresolved: unresolved.length,
            ignored: ignored.length,
          ),
          if (unresolved.isEmpty && matched.isNotEmpty) ...[
            const SizedBox(height: 8),
            const Text('All items successfully matched!'),
          ],
        ],
        const SizedBox(height: 18),
        _MatchReviewDataTable(
          reviews: matched,
          onAcceptBest: _acceptBestCandidate,
          onSearch: _searchProductForMatch,
          onIgnore: _ignoreMatch,
          onReopen: _reopenMatch,
          onCreate: _createProductForMatch,
        ),
        if (unresolved.isNotEmpty) ...[
          const SizedBox(height: 18),
          _UnmatchedItemsTable(
            reviews: unresolved,
            selectedMatchId: _selectedUnmatchedMatchId,
            onSelected: (review) => setState(() {
              _selectedUnmatchedMatchId =
                  _selectedUnmatchedMatchId == review.match.id
                      ? null
                      : review.match.id;
            }),
            onAcceptCandidate: (review, candidate) => _resolveMatchWithProduct(
              review,
              candidate.product,
              notes: 'Aceptado desde sugerencia fuzzy',
            ),
            onDismiss: _ignoreMatch,
          ),
          const SizedBox(height: 18),
          _MappingDatabaseSection(
            records: _mappingProducts,
            matchedProductIds: matchedProductIds,
            isLoading: _isLoadingMappingProducts,
            searchController: _productSearchController,
            selectedProductId: _selectedMappingProductId,
            selectedInvoiceName: unresolved
                .cast<DocumentLineMatchReview?>()
                .firstWhere(
                  (review) => review?.match.id == _selectedUnmatchedMatchId,
                  orElse: () => null,
                )
                ?.match
                .rawDescription,
            onSearch: _reloadMappingProducts,
            onSelected: (record) => setState(() {
              _selectedMappingProductId =
                  _selectedMappingProductId == record.product.id
                      ? null
                      : record.product.id;
            }),
            onMatchSelected: _selectedUnmatchedMatchId == null ||
                    _selectedMappingProductId == null ||
                    _isProcessing
                ? null
                : _matchSelectedManual,
          ),
        ],
        const SizedBox(height: 18),
        Text(
          'Column Mappings',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        if (mappingRows.isEmpty)
          const Text('Sin mapeo configurado para esta plantilla.')
        else
          _ExtractionTable(
            columns: const ['ERP Column', 'Type', 'Source', 'Decimals'],
            rows: mappingRows,
          ),
        const SizedBox(height: 18),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            OutlinedButton.icon(
              onPressed: _isProcessing
                  ? null
                  : () => setState(
                        () => _workflowStep = _DocumentWorkflowStep.extraction,
                      ),
              icon: const Icon(Icons.arrow_back),
              label: const Text('Back to Extraction'),
            ),
            OutlinedButton.icon(
              onPressed: _isProcessing || _isLoadingMatches
                  ? null
                  : _continueToMatching,
              icon: const Icon(Icons.refresh),
              label: const Text('Refresh matching'),
            ),
            FilledButton.icon(
              onPressed: _isProcessing ? null : _goToExport,
              icon: const Icon(Icons.output),
              label: const Text('Extract & Export'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildExportStage(
    BuildContext context,
    DocumentIngestion ingestion,
    List<Map<String, dynamic>> erpRows,
    List<String> erpColumns,
  ) {
    final totalColumns = ingestion.normalizedPayload['template'] is Map
        ? DocumentTemplateConfig.fromJson(
            Map<String, dynamic>.from(
                ingestion.normalizedPayload['template'] as Map),
          ).totalValueColumns
        : const <String>[];
    final totalValue = _calculateTotalValue(erpRows, totalColumns);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Final Matched Data (Ready for ERP) — ${erpRows.length} row(s)',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        if (erpRows.isEmpty)
          const Text('Todavia no hay salida final. Usa Extract & Export.')
        else
          _ExtractionTable(columns: erpColumns, rows: erpRows),
        if (totalValue != null) ...[
          const SizedBox(height: 14),
          _TotalValueSummary(columns: totalColumns, total: totalValue),
        ],
        const SizedBox(height: 18),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            OutlinedButton.icon(
              onPressed: _isProcessing
                  ? null
                  : () => setState(
                        () => _workflowStep = _DocumentWorkflowStep.matching,
                      ),
              icon: const Icon(Icons.arrow_back),
              label: const Text('Back to Matching'),
            ),
            FilledButton.icon(
              onPressed: _isProcessing ? null : () => _exportCsv(ingestion),
              icon: const Icon(Icons.download),
              label: const Text('Download CSV'),
            ),
            OutlinedButton.icon(
              onPressed:
                  _isProcessing ? null : () => _createPurchaseDraft(ingestion),
              icon: const Icon(Icons.add_shopping_cart),
              label: const Text('Crear borrador compra'),
            ),
          ],
        ),
      ],
    );
  }

  double? _calculateTotalValue(
    List<Map<String, dynamic>> rows,
    List<String> columns,
  ) {
    if (rows.isEmpty || columns.length < 2) return null;
    var total = 0.0;
    for (final row in rows) {
      var product = 1.0;
      var hasAll = true;
      for (final column in columns) {
        final value = _parseLooseDouble(row[column]);
        if (value == null) {
          hasAll = false;
          break;
        }
        product *= value;
      }
      if (hasAll) total += product;
    }
    return total;
  }

  double? _parseLooseDouble(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    final text = value
        .toString()
        .replaceAll(RegExp(r'[^0-9,.-]'), '')
        .replaceAll('.', '')
        .replaceAll(',', '.');
    if (text.trim().isEmpty) return null;
    return double.tryParse(text);
  }

  DocumentTemplateConfig? _templateForIngestion(DocumentIngestion ingestion) {
    final rawTemplate = ingestion.normalizedPayload['template'];
    if (rawTemplate is! Map) return null;
    return DocumentTemplateConfig.fromJson(
      Map<String, dynamic>.from(rawTemplate),
    );
  }

  List<Map<String, dynamic>> _columnMappingRows(
    DocumentTemplateConfig? template,
  ) {
    if (template == null) return const <Map<String, dynamic>>[];
    return template.columnMappings
        .map(
          (mapping) => {
            'ERP Column': mapping.erpColumn,
            'Type': mapping.type,
            'Source': _mappingSourceLabel(mapping),
            'Decimals': mapping.decimals?.toString() ?? '',
          },
        )
        .toList(growable: false);
  }

  String _mappingSourceLabel(DocumentColumnMapping mapping) {
    return switch (mapping.type) {
      'invoice' => mapping.invoiceColumn ?? '',
      'mapping' => mapping.mappingColumn ?? '',
      'variable' => mapping.variableName ?? '',
      'formula' => mapping.formula ?? '',
      _ => '',
    };
  }

  Future<void> _showDetails(
    BuildContext context,
    DocumentIngestion ingestion,
  ) async {
    const jsonEncoder = JsonEncoder.withIndent('  ');
    final header = ingestion.header;
    final rows = _tableRows(ingestion);
    final columns = _tableColumns(ingestion, rows);
    final erpRows = _erpOutputRows(ingestion);
    final erpColumns = _columnsForRows(erpRows);
    final normalized = jsonEncoder.convert(ingestion.normalizedPayload);
    final rawPayload = jsonEncoder.convert(ingestion.rawPayload);
    String? sourceImageUrl;
    if (ingestion.sourceType == DocumentIngestionSourceType.image) {
      try {
        sourceImageUrl = await _service.createSourceFileSignedUrl(ingestion);
      } catch (error) {
        debugPrint('No se pudo crear URL de imagen fuente: $error');
      }
    }
    if (!context.mounted) return;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(ingestion.sourceFilename ?? 'Detalle de documento'),
          content: SizedBox(
            width: 1100,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (sourceImageUrl != null) ...[
                    _SourceImagePreview(
                      url: sourceImageUrl,
                      filename: ingestion.sourceFilename,
                    ),
                    const SizedBox(height: 18),
                  ],
                  if (header.isNotEmpty) ...[
                    Text(
                      'Document Info',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    _KeyValueTable(values: header),
                    const SizedBox(height: 18),
                  ],
                  Text(
                    'Raw Extraction — ${rows.length} row(s)',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  if (rows.isEmpty)
                    Text(
                      'No hay lineas extraidas.',
                      style: Theme.of(context).textTheme.bodyMedium,
                    )
                  else
                    _ExtractionTable(columns: columns, rows: rows),
                  if (erpRows.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    Text(
                      'Final Matched Data — ${erpRows.length} row(s)',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    _ExtractionTable(columns: erpColumns, rows: erpRows),
                  ],
                  const SizedBox(height: 18),
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: const Text('JSON normalizado'),
                    children: [
                      _JsonBlock(text: normalized),
                    ],
                  ),
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: const Text('Raw payload'),
                    children: [
                      _JsonBlock(text: rawPayload),
                    ],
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
                await _buildTransform(ingestion);
              },
              child: const Text('Build Transform'),
            ),
            TextButton(
              onPressed: () async {
                Navigator.of(dialogContext).pop();
                await _exportCsv(ingestion);
              },
              child: const Text('Download CSV'),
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

  List<Map<String, dynamic>> _erpOutputRows(DocumentIngestion ingestion) {
    final erpOutput = ingestion.normalizedPayload['erp_output'];
    if (erpOutput is! List) return const <Map<String, dynamic>>[];
    return erpOutput
        .whereType<Map>()
        .map((row) => row.map((key, value) => MapEntry(key.toString(), value)))
        .toList(growable: false);
  }

  List<String> _columnsForRows(List<Map<String, dynamic>> rows) {
    final headers = <String>[];
    final seen = <String>{};
    for (final row in rows) {
      for (final key in row.keys) {
        if (seen.add(key)) headers.add(key);
      }
    }
    return headers;
  }

  List<Map<String, dynamic>> _tableRows(DocumentIngestion ingestion) {
    final payload = ingestion.normalizedPayload;
    final table = payload['table'];
    if (table is Map) {
      final headers = table['headers'];
      final rawRows = table['rows'];
      if (headers is List && rawRows is List && headers.isNotEmpty) {
        final columnNames = headers.map((item) => item.toString()).toList();
        return rawRows.whereType<List>().map((row) {
          final mapped = <String, dynamic>{};
          for (var index = 0; index < columnNames.length; index++) {
            mapped[columnNames[index]] = index < row.length ? row[index] : null;
          }
          return mapped;
        }).toList(growable: false);
      }
    }
    return ingestion.lines;
  }

  List<String> _tableColumns(
    DocumentIngestion ingestion,
    List<Map<String, dynamic>> rows,
  ) {
    final table = ingestion.normalizedPayload['table'];
    if (table is Map && table['headers'] is List) {
      final headers = (table['headers'] as List)
          .map((item) => item.toString())
          .where((item) => item.trim().isNotEmpty)
          .toList(growable: false);
      if (headers.isNotEmpty) return headers;
    }
    final headers = <String>[];
    final seen = <String>{};
    for (final row in rows) {
      for (final key in row.keys) {
        if (seen.add(key)) headers.add(key);
      }
    }
    return headers;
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

  Future<void> _exportCsv(DocumentIngestion ingestion) async {
    setState(() {
      _isProcessing = true;
      _errorMessage = null;
    });
    try {
      final exportSource = await _service.buildErpOutputForIngestion(
        ingestion.id,
      );
      final rows = _rowsForCsv(exportSource);
      if (rows.isEmpty) {
        throw StateError('No hay filas para exportar.');
      }
      final csv = _encodeCsv(rows);
      final filenameBase = (ingestion.sourceFilename ?? ingestion.id)
          .replaceAll(RegExp(r'[^A-Za-z0-9_-]+'), '_')
          .replaceAll(RegExp(r'_+'), '_')
          .replaceAll(RegExp(r'^_|_$'), '');
      final fileName = '${filenameBase.isEmpty ? 'dte_ocr' : filenameBase}.csv';

      await downloadFile(
        bytes: utf8.encode(csv),
        fileName: fileName,
        mimeType: 'text/csv;charset=utf-8',
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('CSV exportado: $fileName')),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'No se pudo exportar CSV: $error';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isProcessing = false;
        });
      }
    }
  }

  Future<void> _buildTransform(DocumentIngestion ingestion) async {
    setState(() {
      _isProcessing = true;
      _errorMessage = null;
    });
    try {
      await _service.buildErpOutputForIngestion(ingestion.id);
      await _loadIngestions();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Transform construido post-matching.')),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'No se pudo construir transform: $error';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isProcessing = false;
        });
      }
    }
  }

  List<Map<String, dynamic>> _rowsForCsv(DocumentIngestion ingestion) {
    final payload = ingestion.normalizedPayload;
    final erpOutput = payload['erp_output'];
    if (erpOutput is List && erpOutput.isNotEmpty) {
      return erpOutput
          .whereType<Map>()
          .map(
              (row) => row.map((key, value) => MapEntry(key.toString(), value)))
          .toList(growable: false);
    }
    final lines = payload['lines'];
    if (lines is List) {
      return lines
          .whereType<Map>()
          .map(
              (row) => row.map((key, value) => MapEntry(key.toString(), value)))
          .toList(growable: false);
    }
    return const <Map<String, dynamic>>[];
  }

  String _encodeCsv(List<Map<String, dynamic>> rows) {
    final headers = <String>[];
    final seen = <String>{};
    for (final row in rows) {
      for (final key in row.keys) {
        if (seen.add(key)) headers.add(key);
      }
    }
    final buffer = StringBuffer();
    buffer.writeln(headers.map(_escapeCsvCell).join(','));
    for (final row in rows) {
      buffer.writeln(
        headers.map((header) => _escapeCsvCell(row[header])).join(','),
      );
    }
    return buffer.toString();
  }

  String _escapeCsvCell(dynamic value) {
    final text = value == null
        ? ''
        : value is num || value is bool
            ? value.toString()
            : value.toString();
    final escaped = text.replaceAll('"', '""');
    if (escaped.contains(',') ||
        escaped.contains('"') ||
        escaped.contains('\n') ||
        escaped.contains('\r')) {
      return '"$escaped"';
    }
    return escaped;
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

enum _DocumentWorkflowStep {
  extraction,
  matching,
  export,
}

class _WorkflowStepsBar extends StatelessWidget {
  const _WorkflowStepsBar({required this.current});

  final _DocumentWorkflowStep current;

  @override
  Widget build(BuildContext context) {
    final steps = [
      (step: _DocumentWorkflowStep.extraction, label: 'Table Extraction'),
      (step: _DocumentWorkflowStep.matching, label: 'Product Matching'),
      (step: _DocumentWorkflowStep.export, label: 'Extract & Export'),
    ];
    final currentIndex = steps.indexWhere((entry) => entry.step == current);
    return Row(
      children: steps.asMap().entries.map((entry) {
        final index = entry.key;
        final step = entry.value;
        final active = index == currentIndex;
        final done = index < currentIndex;
        final color = active || done
            ? Theme.of(context).colorScheme.primary
            : Theme.of(context).colorScheme.outline;
        return Expanded(
          child: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: active || done
                      ? color.withValues(alpha: 0.14)
                      : Colors.transparent,
                  border: Border.all(color: color),
                ),
                child: done
                    ? Icon(Icons.check, size: 17, color: color)
                    : Text(
                        '${index + 1}',
                        style: TextStyle(
                          color: color,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  step.label,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: active ? color : null,
                        fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                      ),
                ),
              ),
              if (index < steps.length - 1)
                Container(
                  width: 28,
                  height: 1,
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
            ],
          ),
        );
      }).toList(growable: false),
    );
  }
}

class _MatchSummaryBar extends StatelessWidget {
  const _MatchSummaryBar({
    required this.matched,
    required this.unresolved,
    required this.ignored,
  });

  final int matched;
  final int unresolved;
  final int ignored;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        _MetaChip(icon: Icons.check_circle_outline, label: '$matched matched'),
        _MetaChip(
          icon: Icons.help_outline,
          label: '$unresolved unresolved',
        ),
        if (ignored > 0)
          _MetaChip(
              icon: Icons.visibility_off_outlined, label: '$ignored ignored'),
      ],
    );
  }
}

class _MatchReviewDataTable extends StatelessWidget {
  const _MatchReviewDataTable({
    required this.reviews,
    required this.onAcceptBest,
    required this.onSearch,
    required this.onIgnore,
    required this.onReopen,
    required this.onCreate,
  });

  final List<DocumentLineMatchReview> reviews;
  final Future<void> Function(DocumentLineMatchReview review) onAcceptBest;
  final Future<void> Function(DocumentLineMatchReview review) onSearch;
  final Future<void> Function(DocumentLineMatchReview review) onIgnore;
  final Future<void> Function(DocumentLineMatchReview review) onReopen;
  final Future<void> Function(DocumentLineMatchReview review) onCreate;

  @override
  Widget build(BuildContext context) {
    if (reviews.isEmpty) {
      return const Text('Matched Items (0)');
    }

    final theme = Theme.of(context);
    final borderColor = theme.colorScheme.outlineVariant;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Matched Items (${reviews.length})',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        Scrollbar(
          thumbVisibility: true,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              border: TableBorder.all(
                color: borderColor,
                width: 1,
                borderRadius: BorderRadius.circular(6),
              ),
              headingRowColor: WidgetStatePropertyAll(
                theme.colorScheme.surfaceContainerHighest
                    .withValues(alpha: 0.65),
              ),
              dividerThickness: 0,
              headingRowHeight: 42,
              dataRowMinHeight: 42,
              dataRowMaxHeight: 84,
              horizontalMargin: 12,
              columnSpacing: 14,
              columns: const [
                DataColumn(label: Text('Invoice Name')),
                DataColumn(label: Text('Product ID')),
                DataColumn(label: Text('Product Name')),
                DataColumn(label: Text('Score')),
                DataColumn(label: Text('Pack Size')),
                DataColumn(label: Text('UOM')),
                DataColumn(label: Text('Actions')),
              ],
              rows: reviews.map((review) {
                final isMatched = review.match.resolutionStatus == 'matched' ||
                    review.match.resolutionStatus == 'created';
                final isIgnored = review.match.resolutionStatus == 'ignored';
                final product =
                    review.matchedProduct ?? review.bestCandidate?.product;
                return DataRow(
                  color: WidgetStatePropertyAll(
                    Colors.green.withValues(alpha: 0.14),
                  ),
                  cells: [
                    DataCell(_TightText(review.match.rawDescription)),
                    DataCell(Text(product?.sku.isNotEmpty == true
                        ? product!.sku
                        : product?.id ?? '')),
                    DataCell(_TightText(product?.name ?? '')),
                    DataCell(Text(
                      (review.match.matchScore ?? review.bestCandidate?.score)
                              ?.toStringAsFixed(3) ??
                          '',
                    )),
                    DataCell(Text(_packSizeLabel(product))),
                    DataCell(Text(_uomLabel(product))),
                    DataCell(
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          if (isMatched || isIgnored)
                            TextButton(
                              onPressed: () => onReopen(review),
                              child: const Text('Undo'),
                            )
                          else ...[
                            if (review.bestCandidate != null)
                              TextButton(
                                onPressed: () => onAcceptBest(review),
                                child: const Text('Accept'),
                              ),
                            TextButton(
                              onPressed: () => onSearch(review),
                              child: const Text('Search'),
                            ),
                            TextButton(
                              onPressed: () => onCreate(review),
                              child: const Text('Create'),
                            ),
                            TextButton(
                              onPressed: () => onIgnore(review),
                              child: const Text('Ignore'),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                );
              }).toList(growable: false),
            ),
          ),
        ),
      ],
    );
  }

  static String _packSizeLabel(DocumentProductCandidate? product) {
    if (product == null) return '';
    for (final alias in product.vendorNames) {
      for (final packSize in alias.packSizes) {
        final quantity = packSize.quantity;
        if (quantity != null) {
          return quantity.toStringAsFixed(quantity % 1 == 0 ? 0 : 2);
        }
      }
    }
    return 'Default';
  }

  static String _uomLabel(DocumentProductCandidate? product) {
    if (product == null) return '';
    for (final alias in product.vendorNames) {
      for (final packSize in alias.packSizes) {
        if (packSize.unitType.trim().isNotEmpty) return packSize.unitType;
      }
    }
    return 'Default';
  }
}

class _TightText extends StatelessWidget {
  const _TightText(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 280),
      child: SelectableText(
        text,
        maxLines: 2,
      ),
    );
  }
}

class _TotalValueSummary extends StatelessWidget {
  const _TotalValueSummary({
    required this.columns,
    required this.total,
  });

  final List<String> columns;
  final double total;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Theme.of(context)
            .colorScheme
            .primaryContainer
            .withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          const Icon(Icons.functions),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Total Value: Σ(${columns.join(' × ')})',
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ),
          Text(
            total.toStringAsFixed(2),
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          ),
        ],
      ),
    );
  }
}

class _ProductSearchDialog extends StatefulWidget {
  const _ProductSearchDialog({
    required this.service,
    required this.initialQuery,
  });

  final DocumentIntelligenceService service;
  final String initialQuery;

  @override
  State<_ProductSearchDialog> createState() => _ProductSearchDialogState();
}

class _ProductSearchDialogState extends State<_ProductSearchDialog> {
  late final TextEditingController _controller;
  bool _loading = false;
  List<DocumentProductCandidate> _products = const <DocumentProductCandidate>[];
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialQuery);
    _search();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final products = await widget.service.searchProducts(_controller.text);
      if (!mounted) return;
      setState(() => _products = products);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Buscar producto'),
      content: SizedBox(
        width: 720,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _controller,
                    decoration: const InputDecoration(
                      labelText: 'Nombre, SKU o alias',
                      border: OutlineInputBorder(),
                    ),
                    onSubmitted: (_) => _search(),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: _loading ? null : _search,
                  icon: const Icon(Icons.search),
                  label: const Text('Buscar'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(24),
                child: BrandedLoading(),
              )
            else if (_error != null)
              Text(_error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error))
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 360),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: _products.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final product = _products[index];
                    return ListTile(
                      title: Text(product.name),
                      subtitle: Text(
                        [
                          if (product.sku.isNotEmpty) product.sku,
                          if (product.matchLabel?.isNotEmpty ?? false)
                            product.matchLabel!,
                        ].join(' · '),
                      ),
                      trailing: Text(product.cost.toStringAsFixed(0)),
                      onTap: () => Navigator.of(context).pop(product),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
      ],
    );
  }
}

class _PendingDocumentFile {
  const _PendingDocumentFile({
    required this.name,
    required this.bytes,
    required this.mimeType,
    required this.method,
    this.compressionLabel = 'original',
  });

  final String name;
  final Uint8List bytes;
  final String mimeType;
  final SupplierDocumentMethod method;
  final String compressionLabel;

  bool get isImage =>
      method == SupplierDocumentMethod.image || mimeType.startsWith('image/');

  _PendingDocumentFile copyWith({
    Uint8List? bytes,
    String? mimeType,
    String? compressionLabel,
  }) {
    return _PendingDocumentFile(
      name: name,
      bytes: bytes ?? this.bytes,
      mimeType: mimeType ?? this.mimeType,
      method: method,
      compressionLabel: compressionLabel ?? this.compressionLabel,
    );
  }
}

class _ImageCompressionPreset {
  const _ImageCompressionPreset({
    required this.label,
    required this.maxDimension,
    required this.quality,
  });

  final String label;
  final int? maxDimension;
  final int quality;
}

const _imageCompressionPresets = <_ImageCompressionPreset>[
  _ImageCompressionPreset(label: 'Sin cambio', maxDimension: null, quality: 95),
  _ImageCompressionPreset(
      label: 'Alta 2400px', maxDimension: 2400, quality: 88),
  _ImageCompressionPreset(
      label: 'Media 1800px', maxDimension: 1800, quality: 80),
  _ImageCompressionPreset(
      label: 'Baja 1200px', maxDimension: 1200, quality: 70),
];

class _PendingFilesPanel extends StatelessWidget {
  const _PendingFilesPanel({
    required this.files,
    required this.presets,
    required this.sizeLabel,
    required this.onRotateLeft,
    required this.onRotateRight,
    required this.onCompress,
    required this.onRemove,
  });

  final List<_PendingDocumentFile> files;
  final List<_ImageCompressionPreset> presets;
  final String Function(int bytes) sizeLabel;
  final void Function(int index) onRotateLeft;
  final void Function(int index) onRotateRight;
  final void Function(int index, _ImageCompressionPreset preset) onCompress;
  final void Function(int index) onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        border: Border.all(color: theme.colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Archivos listos',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
          ...files.asMap().entries.map((entry) {
            final index = entry.key;
            final file = entry.value;
            return Padding(
              padding: EdgeInsets.only(
                bottom: index == files.length - 1 ? 0 : 12,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 150,
                    height: 150,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHighest
                          .withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: theme.colorScheme.outlineVariant,
                      ),
                    ),
                    child: file.isImage
                        ? ClipRRect(
                            borderRadius: BorderRadius.circular(7),
                            child: Image.memory(
                              file.bytes,
                              width: 150,
                              height: 150,
                              fit: BoxFit.contain,
                            ),
                          )
                        : Icon(
                            file.method == SupplierDocumentMethod.pdf
                                ? Icons.picture_as_pdf_outlined
                                : Icons.code_outlined,
                            size: 40,
                          ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          file.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${file.mimeType} · ${sizeLabel(file.bytes.length)} · ${file.compressionLabel}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (file.isImage) ...[
                              IconButton.outlined(
                                tooltip: 'Rotar izquierda',
                                onPressed: () => onRotateLeft(index),
                                icon: const Icon(Icons.rotate_left),
                              ),
                              IconButton.outlined(
                                tooltip: 'Rotar derecha',
                                onPressed: () => onRotateRight(index),
                                icon: const Icon(Icons.rotate_right),
                              ),
                              SizedBox(
                                width: 190,
                                child: DropdownButtonFormField<
                                    _ImageCompressionPreset>(
                                  initialValue: presets.first,
                                  decoration: const InputDecoration(
                                    labelText: 'Compresion',
                                    border: OutlineInputBorder(),
                                    isDense: true,
                                  ),
                                  items: presets
                                      .map(
                                        (preset) => DropdownMenuItem<
                                            _ImageCompressionPreset>(
                                          value: preset,
                                          child: Text(preset.label),
                                        ),
                                      )
                                      .toList(growable: false),
                                  onChanged: (preset) {
                                    if (preset == null) return;
                                    onCompress(index, preset);
                                  },
                                ),
                              ),
                            ],
                            IconButton.outlined(
                              tooltip: 'Quitar',
                              onPressed: () => onRemove(index),
                              icon: const Icon(Icons.delete_outline),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}

class _ExtractionSourceStrip extends StatelessWidget {
  const _ExtractionSourceStrip({
    required this.service,
    required this.ingestion,
  });

  final DocumentIntelligenceService service;
  final DocumentIngestion ingestion;

  @override
  Widget build(BuildContext context) {
    if (ingestion.sourceType != DocumentIngestionSourceType.image) {
      return _MetaChip(
        icon: Icons.description_outlined,
        label: ingestion.sourceFilename ?? ingestion.sourceType.name,
      );
    }

    return FutureBuilder<String?>(
      future: service.createSourceFileSignedUrl(ingestion),
      builder: (context, snapshot) {
        final url = snapshot.data;
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _MetaChip(
              icon: Icons.image_outlined,
              label: ingestion.sourceFilename ?? 'Image',
            ),
            if (url != null && url.isNotEmpty)
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.network(
                  url,
                  width: 220,
                  height: 280,
                  fit: BoxFit.cover,
                ),
              ),
          ],
        );
      },
    );
  }
}

class _SourceImagePreview extends StatelessWidget {
  const _SourceImagePreview({
    required this.url,
    this.filename,
  });

  final String url;
  final String? filename;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Imagen fuente',
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        Container(
          width: double.infinity,
          height: 620,
          decoration: BoxDecoration(
            border: Border.all(color: theme.colorScheme.outlineVariant),
            borderRadius: BorderRadius.circular(12),
            color: theme.colorScheme.surfaceContainerHighest
                .withValues(alpha: 0.25),
          ),
          clipBehavior: Clip.antiAlias,
          child: InteractiveViewer(
            minScale: 0.5,
            maxScale: 5,
            child: Image.network(
              url,
              fit: BoxFit.contain,
              errorBuilder: (context, error, stackTrace) => Center(
                child: Text(filename ?? 'No se pudo cargar imagen.'),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _KeyValueTable extends StatelessWidget {
  const _KeyValueTable({required this.values});

  final Map<String, dynamic> values;

  @override
  Widget build(BuildContext context) {
    final entries = values.entries
        .where((entry) => entry.value != null && '${entry.value}'.isNotEmpty)
        .toList(growable: false);
    return Table(
      columnWidths: const {
        0: FixedColumnWidth(180),
        1: FlexColumnWidth(),
      },
      border: TableBorder.all(
        color: Theme.of(context).colorScheme.outlineVariant,
      ),
      children: entries
          .map(
            (entry) => TableRow(
              children: [
                _TableCellText(
                  text: entry.key,
                  isHeader: true,
                ),
                _TableCellText(text: entry.value.toString()),
              ],
            ),
          )
          .toList(growable: false),
    );
  }
}

class _UnmatchedItemsTable extends StatelessWidget {
  const _UnmatchedItemsTable({
    required this.reviews,
    required this.selectedMatchId,
    required this.onSelected,
    required this.onAcceptCandidate,
    required this.onDismiss,
  });

  final List<DocumentLineMatchReview> reviews;
  final String? selectedMatchId;
  final ValueChanged<DocumentLineMatchReview> onSelected;
  final void Function(
    DocumentLineMatchReview review,
    DocumentMatchCandidate candidate,
  ) onAcceptCandidate;
  final Future<void> Function(DocumentLineMatchReview review) onDismiss;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final borderColor = theme.colorScheme.outlineVariant;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Unmatched Items (${reviews.length})',
                style: theme.textTheme.titleMedium,
              ),
            ),
            const _MetaChip(
              icon: Icons.auto_fix_high_outlined,
              label: 'Top 3 fuzzy suggestions',
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          'Selecciona una fila y luego el producto correcto en la tabla de abajo.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        Scrollbar(
          thumbVisibility: true,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              border: TableBorder.all(
                color: borderColor,
                width: 1,
                borderRadius: BorderRadius.circular(6),
              ),
              headingRowColor: WidgetStatePropertyAll(
                theme.colorScheme.surfaceContainerHighest
                    .withValues(alpha: 0.65),
              ),
              dataRowMinHeight: 56,
              dataRowMaxHeight: 150,
              horizontalMargin: 12,
              columnSpacing: 16,
              columns: const [
                DataColumn(label: Text('Invoice Name')),
                DataColumn(label: Text('Fuzzy Suggestions')),
                DataColumn(label: Text('')),
              ],
              rows: reviews.map((review) {
                final selected = review.match.id == selectedMatchId;
                return DataRow(
                  selected: selected,
                  color: WidgetStateProperty.resolveWith((states) {
                    if (selected) {
                      return Colors.orange.withValues(alpha: 0.34);
                    }
                    return Colors.amber.withValues(alpha: 0.20);
                  }),
                  onSelectChanged: (_) => onSelected(review),
                  cells: [
                    DataCell(SizedBox(
                      width: 280,
                      child: _TightText(review.match.rawDescription),
                    )),
                    DataCell(
                      SizedBox(
                        width: 680,
                        child: review.candidates.isEmpty
                            ? Text(
                                'No suggestion',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                  fontStyle: FontStyle.italic,
                                ),
                              )
                            : SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: Row(
                                  children: review.candidates
                                      .take(3)
                                      .map(
                                        (candidate) => Padding(
                                          padding:
                                              const EdgeInsets.only(right: 8),
                                          child: _SuggestionMiniCard(
                                            candidate: candidate,
                                            onAccept: () => onAcceptCandidate(
                                              review,
                                              candidate,
                                            ),
                                          ),
                                        ),
                                      )
                                      .toList(growable: false),
                                ),
                              ),
                      ),
                    ),
                    DataCell(TextButton(
                      onPressed: () => onDismiss(review),
                      child: const Text('Ignore'),
                    )),
                  ],
                );
              }).toList(growable: false),
            ),
          ),
        ),
      ],
    );
  }
}

class _SuggestionMiniCard extends StatelessWidget {
  const _SuggestionMiniCard({
    required this.candidate,
    required this.onAccept,
  });

  final DocumentMatchCandidate candidate;
  final VoidCallback onAccept;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final score = (candidate.score * 100).round();
    final color = score >= 75
        ? Colors.green
        : score >= 45
            ? Colors.orange
            : theme.colorScheme.error;
    return Container(
      width: 210,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border.all(color: theme.colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  candidate.product.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 5,
                  runSpacing: 5,
                  children: [
                    _SmallBadge(label: '$score%', color: color),
                    if (candidate.product.sku.isNotEmpty)
                      _SmallBadge(
                        label: candidate.product.sku,
                        color: theme.colorScheme.primary,
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          IconButton.filledTonal(
            tooltip: 'Accept',
            onPressed: onAccept,
            icon: const Icon(Icons.check, size: 18),
          ),
        ],
      ),
    );
  }
}

class _SmallBadge extends StatelessWidget {
  const _SmallBadge({
    required this.label,
    required this.color,
  });

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        border: Border.all(color: color.withValues(alpha: 0.35)),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(color: color),
      ),
    );
  }
}

class _MappingDatabaseSection extends StatelessWidget {
  const _MappingDatabaseSection({
    required this.records,
    required this.matchedProductIds,
    required this.isLoading,
    required this.searchController,
    required this.selectedProductId,
    required this.selectedInvoiceName,
    required this.onSearch,
    required this.onSelected,
    required this.onMatchSelected,
  });

  final List<DocumentMappingProductRecord> records;
  final Set<String> matchedProductIds;
  final bool isLoading;
  final TextEditingController searchController;
  final String? selectedProductId;
  final String? selectedInvoiceName;
  final Future<void> Function() onSearch;
  final ValueChanged<DocumentMappingProductRecord> onSelected;
  final Future<void> Function()? onMatchSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final selectedRecord =
        records.cast<DocumentMappingProductRecord?>().firstWhere(
              (record) => record?.product.id == selectedProductId,
              orElse: () => null,
            );
    final sortedRecords = List<DocumentMappingProductRecord>.from(records)
      ..sort((left, right) {
        final leftMatched = matchedProductIds.contains(left.product.id);
        final rightMatched = matchedProductIds.contains(right.product.id);
        if (leftMatched != rightMatched) return leftMatched ? -1 : 1;
        return left.product.name
            .toLowerCase()
            .compareTo(right.product.name.toLowerCase());
      });
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Mapping Table', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: searchController,
                decoration: const InputDecoration(
                  hintText: 'Search by ID or name...',
                  border: OutlineInputBorder(),
                  isDense: true,
                  prefixIcon: Icon(Icons.search),
                ),
                onSubmitted: (_) => onSearch(),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: isLoading ? null : onSearch,
              icon: isLoading
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh),
              label: const Text('Reload local'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'Fuente local: tabla products + vendor names OCR.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          constraints: const BoxConstraints(maxHeight: 320),
          decoration: BoxDecoration(
            border: Border.all(color: theme.colorScheme.outlineVariant),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Scrollbar(
            thumbVisibility: true,
            child: SingleChildScrollView(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: DataTable(
                  headingRowColor: WidgetStatePropertyAll(
                    theme.colorScheme.surfaceContainerHighest
                        .withValues(alpha: 0.65),
                  ),
                  border: TableBorder(
                    horizontalInside:
                        BorderSide(color: theme.colorScheme.outlineVariant),
                    verticalInside:
                        BorderSide(color: theme.colorScheme.outlineVariant),
                  ),
                  columns: const [
                    DataColumn(label: Text('ID')),
                    DataColumn(label: Text('Name')),
                    DataColumn(label: Text('Existing Vendor Names')),
                  ],
                  rows: sortedRecords.map((record) {
                    final selected = record.product.id == selectedProductId;
                    final isMatched =
                        matchedProductIds.contains(record.product.id);
                    return DataRow(
                      selected: selected,
                      color: WidgetStateProperty.resolveWith((states) {
                        if (selected) {
                          return theme.colorScheme.primaryContainer
                              .withValues(alpha: 0.45);
                        }
                        if (isMatched) {
                          return Colors.purple.withValues(alpha: 0.16);
                        }
                        return theme.colorScheme.surface;
                      }),
                      onSelectChanged: (_) => onSelected(record),
                      cells: [
                        DataCell(Text(record.product.sku.isNotEmpty
                            ? record.product.sku
                            : record.product.id)),
                        DataCell(SizedBox(
                          width: 300,
                          child: _TightText(record.product.name),
                        )),
                        DataCell(SizedBox(
                          width: 520,
                          child: Row(
                            children: [
                              if (isMatched) ...[
                                const _SmallBadge(
                                  label: 'matched',
                                  color: Colors.purple,
                                ),
                                const SizedBox(width: 8),
                              ],
                              Expanded(
                                child: _VendorNamesInlineList(
                                  aliases: record.aliases,
                                ),
                              ),
                            ],
                          ),
                        )),
                      ],
                    );
                  }).toList(growable: false),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: onMatchSelected,
          icon: const Icon(Icons.add_link),
          label: const Text('Add Vendor Name & Match'),
        ),
        if (selectedInvoiceName != null && selectedRecord != null) ...[
          const SizedBox(height: 8),
          Text.rich(
            TextSpan(
              text: 'Will add ',
              children: [
                TextSpan(
                  text: '"$selectedInvoiceName"',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                const TextSpan(text: ' as vendor name for '),
                TextSpan(
                  text: '"${selectedRecord.product.name}"',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ],
            ),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }
}

class _VendorNamesInlineList extends StatelessWidget {
  const _VendorNamesInlineList({required this.aliases});

  final List<DocumentProductVendorAlias> aliases;

  @override
  Widget build(BuildContext context) {
    if (aliases.isEmpty) {
      return Text(
        '—',
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
      );
    }
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: aliases
          .take(4)
          .map(
            (alias) => Chip(
              label: Text(
                [
                  alias.name,
                  if (alias.supplier.isNotEmpty) alias.supplier,
                  if (alias.method.isNotEmpty) alias.method,
                ].join(' · '),
              ),
              visualDensity: VisualDensity.compact,
            ),
          )
          .toList(growable: false),
    );
  }
}

class _ExtractionTable extends StatelessWidget {
  const _ExtractionTable({
    required this.columns,
    required this.rows,
    this.onDeleteRow,
  });

  final List<String> columns;
  final List<Map<String, dynamic>> rows;
  final Future<void> Function(int index)? onDeleteRow;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final borderColor = theme.colorScheme.outlineVariant;

    return Scrollbar(
      thumbVisibility: true,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 760),
          child: DataTable(
            border: TableBorder.all(
              color: borderColor,
              width: 1,
              borderRadius: BorderRadius.circular(6),
            ),
            headingRowColor: WidgetStatePropertyAll(
              theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.65),
            ),
            dataRowColor: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.hovered)
                  ? theme.colorScheme.primary.withValues(alpha: 0.04)
                  : null,
            ),
            dividerThickness: 0,
            headingRowHeight: 42,
            dataRowMinHeight: 40,
            dataRowMaxHeight: 72,
            horizontalMargin: 12,
            columnSpacing: 14,
            headingTextStyle: theme.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
            columns: [
              const DataColumn(label: Text('#')),
              ...columns.map((column) => DataColumn(label: Text(column))),
              if (onDeleteRow != null) const DataColumn(label: Text('Actions')),
            ],
            rows: rows.asMap().entries.map((entry) {
              final row = entry.value;
              return DataRow(
                cells: [
                  DataCell(Text('${entry.key + 1}')),
                  ...columns.map(
                    (column) => DataCell(
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 220),
                        child: SelectableText(
                          _formatCell(row[column]),
                          maxLines: 3,
                        ),
                      ),
                    ),
                  ),
                  if (onDeleteRow != null)
                    DataCell(
                      TextButton(
                        onPressed: () => onDeleteRow!(entry.key),
                        child: const Text('Delete'),
                      ),
                    ),
                ],
              );
            }).toList(growable: false),
          ),
        ),
      ),
    );
  }

  static String _formatCell(dynamic value) {
    if (value == null) return '';
    if (value is num || value is bool) return value.toString();
    if (value is List || value is Map) return jsonEncode(value);
    return value.toString();
  }
}

class _JsonBlock extends StatelessWidget {
  const _JsonBlock({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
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
        text,
        style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
      ),
    );
  }
}

class _TableCellText extends StatelessWidget {
  const _TableCellText({
    required this.text,
    this.isHeader = false,
  });

  final String text;
  final bool isHeader;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(10),
      child: SelectableText(
        text,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
              fontWeight: isHeader ? FontWeight.w700 : FontWeight.w400,
            ),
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
