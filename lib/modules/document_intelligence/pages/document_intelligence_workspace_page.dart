import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../shared/widgets/branded_loading.dart';
import '../../../shared/widgets/main_layout.dart';
import '../models/document_intelligence_models.dart';
import '../services/document_intelligence_service.dart';

class DocumentIntelligenceHubPage extends StatefulWidget {
  const DocumentIntelligenceHubPage({super.key});

  @override
  State<DocumentIntelligenceHubPage> createState() =>
      _DocumentIntelligenceHubPageState();
}

class _DocumentIntelligenceHubPageState
    extends State<DocumentIntelligenceHubPage> {
  final DocumentIntelligenceService _service = DocumentIntelligenceService();

  bool _isLoading = true;
  String? _errorMessage;
  DocumentIntelligenceWorkspaceSummary? _summary;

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
      final summary = await _service.getWorkspaceSummary();
      if (!mounted) return;
      setState(() {
        _summary = summary;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'No se pudo cargar el módulo: $error';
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
    final setupModules = <_WorkspaceModuleCardData>[
      const _WorkspaceModuleCardData(
        title: 'Data Source',
        description:
            'Conecta el origen de productos y define la estrategia de sincronización.',
        route: '/document-intelligence/data-source',
        originRoute: '/data-source',
        icon: Icons.cloud_sync_outlined,
      ),
      const _WorkspaceModuleCardData(
        title: 'ERP',
        description:
            'Define el destino del documento transformado dentro del ERP actual.',
        route: '/document-intelligence/erp',
        originRoute: '/erp',
        icon: Icons.account_tree_outlined,
      ),
      const _WorkspaceModuleCardData(
        title: 'Vendor',
        description:
            'Configura proveedores, RUTs y métodos soportados por documento.',
        route: '/document-intelligence/vendor',
        originRoute: '/vendor',
        icon: Icons.storefront_outlined,
      ),
      const _WorkspaceModuleCardData(
        title: 'Extraction Config',
        description:
            'Mantén las reglas por proveedor y método para extraer y normalizar.',
        route: '/document-intelligence/extraction-config',
        originRoute: '/extraction-config',
        icon: Icons.rule_folder_outlined,
      ),
    ];

    final operationModules = <_WorkspaceModuleCardData>[
      const _WorkspaceModuleCardData(
        title: 'Read & Transform',
        description:
            'Sube XML, PDF o imágenes y genera la ingesta normalizada.',
        route: '/document-intelligence/read-transform',
        originRoute: '/read-transform',
        icon: Icons.document_scanner_outlined,
      ),
      const _WorkspaceModuleCardData(
        title: 'Mapping Table',
        description:
            'Revisa cómo se enlazan descripciones entrantes con el catálogo.',
        route: '/document-intelligence/mapping-table',
        originRoute: '/mapping-table',
        icon: Icons.table_chart_outlined,
      ),
      const _WorkspaceModuleCardData(
        title: 'Matching',
        description:
            'Supervisa el estado de resolución de líneas y el matching producto-a-producto.',
        route: '/document-intelligence/matching',
        originRoute: '/matching',
        icon: Icons.join_right_outlined,
      ),
      const _WorkspaceModuleCardData(
        title: 'Data Lineage',
        description:
            'Traza el documento desde el payload bruto hasta el payload normalizado.',
        route: '/document-intelligence/lineage',
        originRoute: '/lineage',
        icon: Icons.account_tree_outlined,
      ),
    ];

    return MainLayout(
      title: 'DTE + OCR Inteligente',
      child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            _buildHero(context),
            const SizedBox(height: 16),
            if (_isLoading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(child: BrandedLoading()),
              )
            else ...[
              if (_errorMessage != null) ...[
                _ErrorBanner(message: _errorMessage!),
                const SizedBox(height: 16),
              ],
              if (_summary != null) ...[
                _SummaryGrid(summary: _summary!),
                const SizedBox(height: 24),
              ],
              const _SectionHeader(
                title: 'Setup',
                subtitle:
                    'Replica la capa de configuración de la app Test-2 dentro del ERP.',
              ),
              const SizedBox(height: 12),
              ...setupModules.map((module) => Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _WorkspaceModuleCard(data: module),
                  )),
              const SizedBox(height: 16),
              const _SectionHeader(
                title: 'Operations',
                subtitle:
                    'Flujo operativo visible por submódulo, ya no escondido dentro de Compras.',
              ),
              const SizedBox(height: 12),
              ...operationModules.map((module) => Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _WorkspaceModuleCard(data: module),
                  )),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildHero(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.55),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: theme.colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(
                  Icons.auto_awesome_mosaic_outlined,
                  color: theme.colorScheme.primary,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Módulo completo DTE + OCR Inteligente',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'La arquitectura de Test-2 quedó desglosada dentro del ERP en submódulos explícitos: Setup, Operations y trazabilidad, usando Supabase tenant-first y Gemini 3.1 Flash-Lite.',
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          const Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _TagChip(label: 'Módulo propio'),
              _TagChip(label: 'Gemini-only'),
              _TagChip(label: 'Supabase-native'),
              _TagChip(label: 'Submódulos 1:1'),
            ],
          ),
        ],
      ),
    );
  }
}

class DocumentIntelligenceDataSourcePage extends StatelessWidget {
  const DocumentIntelligenceDataSourcePage({super.key});

  @override
  Widget build(BuildContext context) {
    return const _WorkspaceSectionPage(
      title: 'Data Source',
      originRoute: '/data-source',
      description:
          'En Test-2 este submódulo conectaba la fuente externa de productos. En el ERP actual su equivalente operativo vive sobre el catálogo multi-tenant y la sincronización del inventario existente.',
      bullets: [
        'El catálogo base queda en `products` y ya no en Firestore.',
        'La sincronización externa se resuelve con el stack ERP actual, no con la infraestructura React/Firebase original.',
        'Este submódulo existe para mantener la separación conceptual del flujo original.',
      ],
      metricBuilder: _summaryMetrics,
      quickLinks: [
        _QuickLinkData(
          title: 'Inventario',
          route: '/inventory/products',
          icon: Icons.inventory_2_outlined,
        ),
        _QuickLinkData(
          title: 'Importar Productos',
          route: '/inventory/products/import',
          icon: Icons.upload_file_outlined,
        ),
      ],
    );
  }
}

class DocumentIntelligenceErpConfigPage extends StatelessWidget {
  const DocumentIntelligenceErpConfigPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const _WorkspaceSectionPage(
      title: 'ERP',
      originRoute: '/erp',
      description:
          'En Test-2 este submódulo definía columnas de exportación por ERP. En esta integración el destino ya es este ERP, así que el enfoque cambia desde “exportar” a “normalizar e importar”.',
      bullets: [
        'El output se persiste en `document_ingestions.normalized_payload`.',
        'El siguiente paso natural es crear borradores de compra desde el payload normalizado.',
        'El submódulo se mantiene visible para reflejar la arquitectura completa del producto original.',
      ],
      metricBuilder: _summaryMetrics,
      quickLinks: [
        _QuickLinkData(
          title: 'Facturas de Compra',
          route: '/purchases',
          icon: Icons.receipt_long_outlined,
        ),
        _QuickLinkData(
          title: 'Dashboard del Módulo',
          route: '/document-intelligence',
          icon: Icons.dashboard_outlined,
        ),
      ],
    );
  }
}

class DocumentIntelligenceVendorPage extends StatefulWidget {
  const DocumentIntelligenceVendorPage({super.key});

  @override
  State<DocumentIntelligenceVendorPage> createState() =>
      _DocumentIntelligenceVendorPageState();
}

class _DocumentIntelligenceVendorPageState
    extends State<DocumentIntelligenceVendorPage> {
  final DocumentIntelligenceService _service = DocumentIntelligenceService();

  bool _isLoading = true;
  String? _errorMessage;
  List<DocumentIntelligenceSupplierOverview> _suppliers =
      const <DocumentIntelligenceSupplierOverview>[];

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
      final suppliers = await _service.listSupplierOverviews();
      if (!mounted) return;
      setState(() {
        _suppliers = suppliers;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'No se pudieron cargar los proveedores: $error';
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
    return MainLayout(
      title: 'Vendor',
      child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const _PageIntro(
              title: 'Vendor',
              description:
                  'Submódulo dedicado a los proveedores del flujo DTE + OCR. Aquí se ve el equivalente local al `VendorPage` de Test-2.',
              originRoute: '/vendor',
            ),
            const SizedBox(height: 16),
            if (_isLoading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(child: BrandedLoading()),
              )
            else ...[
              if (_errorMessage != null) ...[
                _ErrorBanner(message: _errorMessage!),
                const SizedBox(height: 16),
              ],
              const _QuickLinksRow(
                links: [
                  _QuickLinkData(
                    title: 'Proveedores ERP',
                    route: '/purchases/suppliers',
                    icon: Icons.storefront_outlined,
                  ),
                  _QuickLinkData(
                    title: 'Extraction Config',
                    route: '/document-intelligence/extraction-config',
                    icon: Icons.rule_folder_outlined,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                '${_suppliers.length} proveedores visibles',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
              const SizedBox(height: 12),
              if (_suppliers.isEmpty)
                const _EmptyPanel(
                  title: 'Todavía no hay proveedores',
                  description:
                      'Crea proveedores en Compras para usar este submódulo con configuración por método.',
                )
              else
                ..._suppliers.map((supplier) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _SupplierOverviewCard(supplier: supplier),
                    )),
            ],
          ],
        ),
      ),
    );
  }
}

class DocumentIntelligenceExtractionConfigPage extends StatefulWidget {
  const DocumentIntelligenceExtractionConfigPage({super.key});

  @override
  State<DocumentIntelligenceExtractionConfigPage> createState() =>
      _DocumentIntelligenceExtractionConfigPageState();
}

class _DocumentIntelligenceExtractionConfigPageState
    extends State<DocumentIntelligenceExtractionConfigPage> {
  final DocumentIntelligenceService _service = DocumentIntelligenceService();

  bool _isLoading = true;
  String? _errorMessage;
  List<SupplierDocumentConfig> _configs = const <SupplierDocumentConfig>[];
  Map<String, DocumentIntelligenceSupplierOverview> _suppliersById =
      const <String, DocumentIntelligenceSupplierOverview>{};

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
        _service.listSupplierConfigs(),
        _service.listSupplierOverviews(limit: 200),
      ]);
      if (!mounted) return;
      final suppliers =
          (results[1] as List<DocumentIntelligenceSupplierOverview>);
      setState(() {
        _configs = results[0] as List<SupplierDocumentConfig>;
        _suppliersById = {
          for (final supplier in suppliers) supplier.id: supplier,
        };
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'No se pudieron cargar las configuraciones: $error';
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
    return MainLayout(
      title: 'Extraction Config',
      child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const _PageIntro(
              title: 'Extraction Config',
              description:
                  'Vista separada para las reglas por proveedor y método. Equivale al `ExtractionConfigPage` de Test-2, pero sobre tablas Supabase nativas.',
              originRoute: '/extraction-config',
            ),
            const SizedBox(height: 16),
            if (_isLoading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(child: BrandedLoading()),
              )
            else ...[
              if (_errorMessage != null) ...[
                _ErrorBanner(message: _errorMessage!),
                const SizedBox(height: 16),
              ],
              const _QuickLinksRow(
                links: [
                  _QuickLinkData(
                    title: 'Vendor',
                    route: '/document-intelligence/vendor',
                    icon: Icons.storefront_outlined,
                  ),
                  _QuickLinkData(
                    title: 'Read & Transform',
                    route: '/document-intelligence/read-transform',
                    icon: Icons.document_scanner_outlined,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () => _openConfigDialog(),
                icon: const Icon(Icons.add),
                label: const Text('Crear plantilla'),
              ),
              const SizedBox(height: 16),
              Text(
                '${_configs.length} configuraciones detectadas',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
              const SizedBox(height: 12),
              if (_configs.isEmpty)
                const _EmptyPanel(
                  title: 'No hay configuraciones todavía',
                  description:
                      'Las reglas por proveedor y método vivirán aquí cuando se empiecen a poblar `supplier_document_configs`.',
                )
              else
                ..._configs.map((config) {
                  final supplier = _suppliersById[config.supplierId];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _ConfigCard(
                      config: config,
                      supplierName: supplier?.name ?? 'Proveedor desconocido',
                      onEdit: () => _openConfigDialog(config: config),
                      onDelete: () => _deleteConfig(config),
                    ),
                  );
                }),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _openConfigDialog({SupplierDocumentConfig? config}) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => _ConfigEditorDialog(
        suppliers: _suppliersById.values.toList(growable: false),
        config: config,
        service: _service,
      ),
    );
    if (saved == true) await _load();
  }

  Future<void> _deleteConfig(SupplierDocumentConfig config) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Eliminar plantilla'),
        content:
            const Text('Esta configuracion se borrara para este proveedor.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await _service.deleteSupplierConfig(config.id);
      await _load();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'No se pudo eliminar: $error';
      });
    }
  }
}

class DocumentIntelligenceMappingTablePage extends StatefulWidget {
  const DocumentIntelligenceMappingTablePage({super.key});

  @override
  State<DocumentIntelligenceMappingTablePage> createState() =>
      _DocumentIntelligenceMappingTablePageState();
}

class _DocumentIntelligenceMappingTablePageState
    extends State<DocumentIntelligenceMappingTablePage> {
  final DocumentIntelligenceService _service = DocumentIntelligenceService();

  bool _isLoading = true;
  String? _errorMessage;
  List<DocumentLineMatch> _matches = const <DocumentLineMatch>[];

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
      final matches = await _service.listLineMatches(limit: 80);
      if (!mounted) return;
      setState(() {
        _matches = matches;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'No se pudo cargar la tabla de mapping: $error';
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
    return MainLayout(
      title: 'Mapping Table',
      child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const _PageIntro(
              title: 'Mapping Table',
              description:
                  'Submódulo separado para revisar cómo las líneas detectadas se relacionan con el catálogo. Replica la idea del `ProductsDatabasePage` y su tabla de aliases/mapping.',
              originRoute: '/mapping-table',
            ),
            const SizedBox(height: 16),
            if (_isLoading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(child: BrandedLoading()),
              )
            else ...[
              if (_errorMessage != null) ...[
                _ErrorBanner(message: _errorMessage!),
                const SizedBox(height: 16),
              ],
              const _QuickLinksRow(
                links: [
                  _QuickLinkData(
                    title: 'Inventario',
                    route: '/inventory/products',
                    icon: Icons.inventory_2_outlined,
                  ),
                  _QuickLinkData(
                    title: 'Matching',
                    route: '/document-intelligence/matching',
                    icon: Icons.join_right_outlined,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (_matches.isEmpty)
                const _EmptyPanel(
                  title: 'No hay líneas mapeadas todavía',
                  description:
                      'Este submódulo se poblará a medida que se persistan resoluciones en `document_line_matches`.',
                )
              else
                ..._matches.take(30).map((match) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _LineMatchCard(match: match),
                    )),
            ],
          ],
        ),
      ),
    );
  }
}

class DocumentIntelligenceMatchingPage extends StatefulWidget {
  const DocumentIntelligenceMatchingPage({super.key});

  @override
  State<DocumentIntelligenceMatchingPage> createState() =>
      _DocumentIntelligenceMatchingPageState();
}

class _DocumentIntelligenceMatchingPageState
    extends State<DocumentIntelligenceMatchingPage> {
  final DocumentIntelligenceService _service = DocumentIntelligenceService();

  bool _isLoading = true;
  String? _errorMessage;
  List<DocumentLineMatch> _matches = const <DocumentLineMatch>[];
  bool _isResolving = false;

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
      final matches = await _service.listLineMatches(limit: 120);
      if (!mounted) return;
      setState(() {
        _matches = matches;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'No se pudo cargar el matching: $error';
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
    final unresolved = _matches
        .where((match) => match.resolutionStatus == 'unmatched')
        .toList(growable: false);
    final matched = _matches
        .where((match) => match.resolutionStatus == 'matched')
        .toList(growable: false);

    return MainLayout(
      title: 'Matching',
      child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const _PageIntro(
              title: 'Matching',
              description:
                  'Submódulo independiente para la resolución línea-a-producto, equivalente conceptual al `MatchingPage` de Test-2.',
              originRoute: '/matching',
            ),
            const SizedBox(height: 16),
            if (_isLoading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(child: BrandedLoading()),
              )
            else ...[
              if (_errorMessage != null) ...[
                _ErrorBanner(message: _errorMessage!),
                const SizedBox(height: 16),
              ],
              Row(
                children: [
                  Expanded(
                    child: _MetricPanel(
                      title: 'Matched',
                      value: '${matched.length}',
                      icon: Icons.check_circle_outline,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _MetricPanel(
                      title: 'Unmatched',
                      value: '${unresolved.length}',
                      icon: Icons.error_outline,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const _QuickLinksRow(
                links: [
                  _QuickLinkData(
                    title: 'Read & Transform',
                    route: '/document-intelligence/read-transform',
                    icon: Icons.document_scanner_outlined,
                  ),
                  _QuickLinkData(
                    title: 'Mapping Table',
                    route: '/document-intelligence/mapping-table',
                    icon: Icons.table_chart_outlined,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (_matches.isEmpty)
                const _EmptyPanel(
                  title: 'No hay matching todavía',
                  description:
                      'En cuanto el flujo empiece a guardar decisiones, este submódulo mostrará el estado operativo del matching.',
                )
              else ...[
                Text(
                  'Pendientes de resolver',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
                const SizedBox(height: 12),
                if (unresolved.isEmpty)
                  const _EmptyPanel(
                    title: 'No hay pendientes',
                    description:
                        'Todas las líneas listadas actualmente ya tienen algún estado de resolución.',
                  )
                else
                  ...unresolved.take(20).map((match) => Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _LineMatchCard(
                          match: match,
                          onResolve: _isResolving
                              ? null
                              : () => _openResolveDialog(match),
                          onIgnore:
                              _isResolving ? null : () => _ignoreMatch(match),
                        ),
                      )),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _openResolveDialog(DocumentLineMatch match) async {
    final resolved = await showDialog<bool>(
      context: context,
      builder: (context) => _ProductResolveDialog(
        service: _service,
        match: match,
      ),
    );
    if (resolved == true) await _load();
  }

  Future<void> _ignoreMatch(DocumentLineMatch match) async {
    setState(() {
      _isResolving = true;
      _errorMessage = null;
    });
    try {
      await _service.ignoreLineMatch(match.id);
      await _load();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'No se pudo ignorar la linea: $error';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isResolving = false;
        });
      }
    }
  }
}

class DocumentIntelligenceLineageListPage extends StatefulWidget {
  const DocumentIntelligenceLineageListPage({super.key});

  @override
  State<DocumentIntelligenceLineageListPage> createState() =>
      _DocumentIntelligenceLineageListPageState();
}

class _DocumentIntelligenceLineageListPageState
    extends State<DocumentIntelligenceLineageListPage> {
  final DocumentIntelligenceService _service = DocumentIntelligenceService();

  bool _isLoading = true;
  String? _errorMessage;
  List<DocumentIngestion> _ingestions = const <DocumentIngestion>[];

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
      final ingestions = await _service.listIngestions(limit: 60);
      if (!mounted) return;
      setState(() {
        _ingestions = ingestions;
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
    return MainLayout(
      title: 'Data Lineage',
      child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const _PageIntro(
              title: 'Data Lineage',
              description:
                  'Ahora visible como submódulo separado. Desde aquí eliges una ingesta y abres su trazabilidad detallada.',
              originRoute: '/lineage',
            ),
            const SizedBox(height: 16),
            if (_isLoading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(child: BrandedLoading()),
              )
            else ...[
              if (_errorMessage != null) ...[
                _ErrorBanner(message: _errorMessage!),
                const SizedBox(height: 16),
              ],
              if (_ingestions.isEmpty)
                const _EmptyPanel(
                  title: 'No hay ingestas para trazar',
                  description:
                      'Procesa documentos en Read & Transform para abrir su lineage después.',
                )
              else
                ..._ingestions.map((ingestion) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _LineageIngestionCard(ingestion: ingestion),
                    )),
            ],
          ],
        ),
      ),
    );
  }
}

class _WorkspaceSectionPage extends StatefulWidget {
  const _WorkspaceSectionPage({
    required this.title,
    required this.originRoute,
    required this.description,
    required this.bullets,
    required this.quickLinks,
    required this.metricBuilder,
  });

  final String title;
  final String originRoute;
  final String description;
  final List<String> bullets;
  final List<_QuickLinkData> quickLinks;
  final Widget Function(DocumentIntelligenceWorkspaceSummary summary)
      metricBuilder;

  @override
  State<_WorkspaceSectionPage> createState() => _WorkspaceSectionPageState();
}

class _WorkspaceSectionPageState extends State<_WorkspaceSectionPage> {
  final DocumentIntelligenceService _service = DocumentIntelligenceService();

  bool _isLoading = true;
  String? _errorMessage;
  DocumentIntelligenceWorkspaceSummary? _summary;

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
      final summary = await _service.getWorkspaceSummary();
      if (!mounted) return;
      setState(() {
        _summary = summary;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'No se pudo cargar esta sección: $error';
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
    return MainLayout(
      title: widget.title,
      child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            _PageIntro(
              title: widget.title,
              description: widget.description,
              originRoute: widget.originRoute,
            ),
            const SizedBox(height: 16),
            if (_isLoading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(child: BrandedLoading()),
              )
            else ...[
              if (_errorMessage != null) ...[
                _ErrorBanner(message: _errorMessage!),
                const SizedBox(height: 16),
              ],
              if (_summary != null) ...[
                widget.metricBuilder(_summary!),
                const SizedBox(height: 16),
              ],
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: Theme.of(context)
                        .colorScheme
                        .outlineVariant
                        .withValues(alpha: 0.55),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Qué trae este submódulo',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                    const SizedBox(height: 12),
                    ...widget.bullets.map((bullet) => Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Padding(
                                padding: EdgeInsets.only(top: 3),
                                child: Icon(
                                  Icons.check_circle_outline,
                                  size: 16,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(child: Text(bullet)),
                            ],
                          ),
                        )),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _QuickLinksRow(links: widget.quickLinks),
            ],
          ],
        ),
      ),
    );
  }
}

class _PageIntro extends StatelessWidget {
  const _PageIntro({
    required this.title,
    required this.description,
    required this.originRoute,
  });

  final String title;
  final String description;
  final String originRoute;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.55),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            description,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _TagChip(label: 'Origen Test-2: $originRoute'),
              const _TagChip(label: 'ERP integrado'),
            ],
          ),
        ],
      ),
    );
  }
}

class _WorkspaceModuleCardData {
  const _WorkspaceModuleCardData({
    required this.title,
    required this.description,
    required this.route,
    required this.originRoute,
    required this.icon,
  });

  final String title;
  final String description;
  final String route;
  final String originRoute;
  final IconData icon;
}

class _WorkspaceModuleCard extends StatelessWidget {
  const _WorkspaceModuleCard({required this.data});

  final _WorkspaceModuleCardData data;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.45),
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => context.go(data.route),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: theme.colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(data.icon, color: theme.colorScheme.primary),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      data.title,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      data.description,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Ruta original: ${data.originRoute}',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const Icon(Icons.arrow_forward_ios, size: 16),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    required this.subtitle,
  });

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
        ),
        const SizedBox(height: 4),
        Text(
          subtitle,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
        ),
      ],
    );
  }
}

class _SummaryGrid extends StatelessWidget {
  const _SummaryGrid({required this.summary});

  final DocumentIntelligenceWorkspaceSummary summary;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: [
        _MetricPanel(
          title: 'Proveedores',
          value: '${summary.supplierCount}',
          icon: Icons.storefront_outlined,
        ),
        _MetricPanel(
          title: 'Productos',
          value: '${summary.productCount}',
          icon: Icons.inventory_2_outlined,
        ),
        _MetricPanel(
          title: 'Configs',
          value: '${summary.configCount}',
          icon: Icons.rule_folder_outlined,
        ),
        _MetricPanel(
          title: 'Ingestas',
          value: '${summary.ingestionCount}',
          icon: Icons.document_scanner_outlined,
        ),
        _MetricPanel(
          title: 'Line Matches',
          value: '${summary.lineMatchCount}',
          icon: Icons.join_right_outlined,
        ),
        _MetricPanel(
          title: 'Sin resolver',
          value: '${summary.unmatchedLineCount}',
          icon: Icons.error_outline,
        ),
      ],
    );
  }
}

class _MetricPanel extends StatelessWidget {
  const _MetricPanel({
    required this.title,
    required this.value,
    required this.icon,
  });

  final String title;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: 180,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: theme.colorScheme.primary),
            const SizedBox(height: 10),
            Text(
              value,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              title,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TagChip extends StatelessWidget {
  const _TagChip({required this.label});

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

class _QuickLinkData {
  const _QuickLinkData({
    required this.title,
    required this.route,
    required this.icon,
  });

  final String title;
  final String route;
  final IconData icon;
}

class _QuickLinksRow extends StatelessWidget {
  const _QuickLinksRow({required this.links});

  final List<_QuickLinkData> links;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: links
          .map((link) => OutlinedButton.icon(
                onPressed: () => context.go(link.route),
                icon: Icon(link.icon),
                label: Text(link.title),
              ))
          .toList(growable: false),
    );
  }
}

class _EmptyPanel extends StatelessWidget {
  const _EmptyPanel({
    required this.title,
    required this.description,
  });

  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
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
        children: [
          Icon(
            Icons.inbox_outlined,
            size: 40,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 12),
          Text(
            title,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            description,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
          ),
        ],
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Theme.of(context).colorScheme.errorContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Text(
          message,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onErrorContainer,
          ),
        ),
      ),
    );
  }
}

class _SupplierOverviewCard extends StatelessWidget {
  const _SupplierOverviewCard({required this.supplier});

  final DocumentIntelligenceSupplierOverview supplier;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: Theme.of(context)
              .colorScheme
              .outlineVariant
              .withValues(alpha: 0.45),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              supplier.name,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            const SizedBox(height: 4),
            Text(
              supplier.rut?.isNotEmpty == true ? supplier.rut! : 'Sin RUT',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
            const SizedBox(height: 12),
            if (supplier.configuredMethods.isEmpty)
              const _TagChip(label: 'Sin métodos configurados')
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: supplier.configuredMethods
                    .map(
                      (method) => _TagChip(
                        label: method.name.toUpperCase(),
                      ),
                    )
                    .toList(growable: false),
              ),
          ],
        ),
      ),
    );
  }
}

class _ConfigCard extends StatelessWidget {
  const _ConfigCard({
    required this.config,
    required this.supplierName,
    this.onEdit,
    this.onDelete,
  });

  final SupplierDocumentConfig config;
  final String supplierName;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final template = DocumentTemplateConfig.fromJson(config.configJson);
    final fieldCount = template.fields.length;
    final variableCount = template.variables.length;
    final filterCount = template.rowFilters.length;

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: Theme.of(context)
              .colorScheme
              .outlineVariant
              .withValues(alpha: 0.45),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.rule_folder_outlined),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    supplierName,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Método: ${config.method.name.toUpperCase()}',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '$fieldCount campos · $variableCount variables · $filterCount filtros',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                  ),
                ],
              ),
            ),
            _TagChip(label: config.isActive ? 'Activo' : 'Inactivo'),
            const SizedBox(width: 8),
            IconButton(
              tooltip: 'Editar',
              onPressed: onEdit,
              icon: const Icon(Icons.edit_outlined),
            ),
            IconButton(
              tooltip: 'Eliminar',
              onPressed: onDelete,
              icon: const Icon(Icons.delete_outline),
            ),
          ],
        ),
      ),
    );
  }
}

class _ConfigEditorDialog extends StatefulWidget {
  const _ConfigEditorDialog({
    required this.suppliers,
    required this.service,
    this.config,
  });

  final List<DocumentIntelligenceSupplierOverview> suppliers;
  final DocumentIntelligenceService service;
  final SupplierDocumentConfig? config;

  @override
  State<_ConfigEditorDialog> createState() => _ConfigEditorDialogState();
}

class _ConfigEditorDialogState extends State<_ConfigEditorDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _fieldsController;
  late final TextEditingController _postPromptController;
  late final TextEditingController _columnConfigController;
  late final TextEditingController _rowFiltersController;
  late final TextEditingController _variablesController;
  late final TextEditingController _matchingColumnController;
  late final TextEditingController _uomColumnController;
  late final TextEditingController _thousandsController;
  late final TextEditingController _decimalController;

  String? _supplierId;
  SupplierDocumentMethod _method = SupplierDocumentMethod.image;
  bool _isActive = true;
  bool _showTable = true;
  bool _isSaving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final config = widget.config;
    final template = config == null
        ? const DocumentTemplateConfig()
        : DocumentTemplateConfig.fromJson(config.configJson);

    _supplierId = config?.supplierId ??
        (widget.suppliers.isNotEmpty ? widget.suppliers.first.id : null);
    _method = config?.method ?? SupplierDocumentMethod.image;
    _isActive = config?.isActive ?? true;
    _showTable = template.showTable;

    const encoder = JsonEncoder.withIndent('  ');
    _nameController = TextEditingController(text: template.name);
    _fieldsController = TextEditingController(
      text: template.fields
          .map((field) => '${field.key}|${field.label}')
          .join('\n'),
    );
    _postPromptController = TextEditingController(text: template.postPrompt);
    _columnConfigController = TextEditingController(
      text: encoder.convert(template.columnConfig.toJson()),
    );
    _rowFiltersController = TextEditingController(
      text: encoder.convert(
        template.rowFilters.map((filter) => filter.toJson()).toList(),
      ),
    );
    _variablesController = TextEditingController(
      text: encoder.convert(
        template.variables.map((variable) => variable.toJson()).toList(),
      ),
    );
    _matchingColumnController =
        TextEditingController(text: template.matchingColumn ?? '');
    _uomColumnController =
        TextEditingController(text: template.uomColumn ?? '');
    _thousandsController =
        TextEditingController(text: template.thousandsSeparator);
    _decimalController = TextEditingController(text: template.decimalSeparator);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _fieldsController.dispose();
    _postPromptController.dispose();
    _columnConfigController.dispose();
    _rowFiltersController.dispose();
    _variablesController.dispose();
    _matchingColumnController.dispose();
    _uomColumnController.dispose();
    _thousandsController.dispose();
    _decimalController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final supplierId = _supplierId;
    if (supplierId == null || supplierId.isEmpty) {
      setState(() => _error = 'Elige un proveedor.');
      return;
    }

    setState(() {
      _isSaving = true;
      _error = null;
    });

    try {
      final template = DocumentTemplateConfig(
        name: _nameController.text.trim(),
        fields: _parseFields(_fieldsController.text),
        showTable: _showTable,
        postPrompt: _postPromptController.text.trim(),
        columnConfig: DocumentColumnConfig.fromJson(
          _parseJsonMap(_columnConfigController.text),
        ),
        rowFilters: _parseJsonList(_rowFiltersController.text)
            .map(DocumentRowFilter.fromJson)
            .toList(growable: false),
        matchingSource: DocumentTemplateSourceRef(
          invoiceColumn: _emptyToNull(_matchingColumnController.text),
        ),
        uomSource: DocumentTemplateSourceRef(
          invoiceColumn: _emptyToNull(_uomColumnController.text),
        ),
        thousandsSeparator: _thousandsController.text,
        decimalSeparator: _decimalController.text,
        variables: _parseJsonList(_variablesController.text)
            .map(DocumentExtractionVariable.fromJson)
            .toList(growable: false),
      );

      await widget.service.saveSupplierConfig(
        id: widget.config?.id,
        supplierId: supplierId,
        method: _method,
        template: template,
        isActive: _isActive,
      );

      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = 'No se pudo guardar: $error';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  List<DocumentTemplateField> _parseFields(String input) {
    return input
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .map((line) {
      final parts = line.split('|');
      final key = parts.first.trim();
      return DocumentTemplateField(
        key: key,
        label: parts.length > 1 ? parts.sublist(1).join('|').trim() : key,
      );
    }).toList(growable: false);
  }

  Map<String, dynamic> _parseJsonMap(String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) return const <String, dynamic>{};
    final decoded = jsonDecode(trimmed);
    if (decoded is! Map) {
      throw const FormatException('Se esperaba un objeto JSON.');
    }
    return Map<String, dynamic>.from(decoded);
  }

  List<Map<String, dynamic>> _parseJsonList(String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) return const <Map<String, dynamic>>[];
    final decoded = jsonDecode(trimmed);
    if (decoded is! List) {
      throw const FormatException('Se esperaba una lista JSON.');
    }
    return decoded
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList(growable: false);
  }

  String? _emptyToNull(String input) {
    final trimmed = input.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return AlertDialog(
      title:
          Text(widget.config == null ? 'Crear plantilla' : 'Editar plantilla'),
      content: SizedBox(
        width: 920,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_error != null) ...[
                _ErrorBanner(message: _error!),
                const SizedBox(height: 12),
              ],
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _supplierId,
                      decoration: const InputDecoration(
                        labelText: 'Proveedor',
                        border: OutlineInputBorder(),
                      ),
                      items: widget.suppliers
                          .map(
                            (supplier) => DropdownMenuItem(
                              value: supplier.id,
                              child: Text(supplier.name),
                            ),
                          )
                          .toList(growable: false),
                      onChanged: (value) => setState(() => _supplierId = value),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<SupplierDocumentMethod>(
                      initialValue: _method,
                      decoration: const InputDecoration(
                        labelText: 'Metodo',
                        border: OutlineInputBorder(),
                      ),
                      items: SupplierDocumentMethod.values
                          .map(
                            (method) => DropdownMenuItem(
                              value: method,
                              child: Text(method.name.toUpperCase()),
                            ),
                          )
                          .toList(growable: false),
                      onChanged: (value) => setState(() {
                        if (value != null) _method = value;
                      }),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _nameController,
                decoration: const InputDecoration(
                  labelText: 'Nombre plantilla',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              SwitchListTile(
                value: _isActive,
                onChanged: (value) => setState(() => _isActive = value),
                title: const Text('Plantilla activa'),
                contentPadding: EdgeInsets.zero,
              ),
              SwitchListTile(
                value: _showTable,
                onChanged: (value) => setState(() => _showTable = value),
                title: const Text('Extraer tabla principal'),
                contentPadding: EdgeInsets.zero,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _fieldsController,
                minLines: 3,
                maxLines: 6,
                decoration: const InputDecoration(
                  labelText: 'Campos header',
                  helperText:
                      'Uno por linea: key|Etiqueta. Ej: supplier_rut|RUT proveedor',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _matchingColumnController,
                      decoration: const InputDecoration(
                        labelText: 'Columna matching producto',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: _uomColumnController,
                      decoration: const InputDecoration(
                        labelText: 'Columna unidad / pack',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  SizedBox(
                    width: 160,
                    child: TextField(
                      controller: _thousandsController,
                      decoration: const InputDecoration(
                        labelText: 'Miles',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  SizedBox(
                    width: 160,
                    child: TextField(
                      controller: _decimalController,
                      decoration: const InputDecoration(
                        labelText: 'Decimal',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Como Test-2: columnas, filtros y variables viven en JSON avanzado.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _postPromptController,
                minLines: 2,
                maxLines: 5,
                decoration: const InputDecoration(
                  labelText: 'Ajuste post-extraccion',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              ExpansionTile(
                initiallyExpanded: false,
                title: const Text('Avanzado Test-2'),
                children: [
                  TextField(
                    controller: _columnConfigController,
                    minLines: 5,
                    maxLines: 10,
                    style: const TextStyle(fontFamily: 'monospace'),
                    decoration: const InputDecoration(
                      labelText: 'column_config',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _rowFiltersController,
                    minLines: 4,
                    maxLines: 8,
                    style: const TextStyle(fontFamily: 'monospace'),
                    decoration: const InputDecoration(
                      labelText: 'row_filters',
                      helperText:
                          '[{"column":"descripcion","condition":"contains","value":"subtotal"}]',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _variablesController,
                    minLines: 5,
                    maxLines: 10,
                    style: const TextStyle(fontFamily: 'monospace'),
                    decoration: const InputDecoration(
                      labelText: 'variables',
                      helperText:
                          'Soporta custom_numeric, value_map, regex, formula y ai en prompt Gemini.',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _isSaving ? null : _save,
          child: Text(_isSaving ? 'Guardando...' : 'Guardar'),
        ),
      ],
    );
  }
}

class _LineMatchCard extends StatelessWidget {
  const _LineMatchCard({
    required this.match,
    this.onResolve,
    this.onIgnore,
  });

  final DocumentLineMatch match;
  final VoidCallback? onResolve;
  final VoidCallback? onIgnore;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: Theme.of(context)
              .colorScheme
              .outlineVariant
              .withValues(alpha: 0.45),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              match.rawDescription,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _TagChip(label: 'Estado: ${match.resolutionStatus}'),
                _TagChip(label: 'Línea: ${match.lineIndex + 1}'),
                if (match.matchScore != null)
                  _TagChip(
                    label: 'Score: ${match.matchScore!.toStringAsFixed(2)}',
                  ),
                if (match.matchedProductId != null)
                  _TagChip(label: 'Producto: ${match.matchedProductId}'),
              ],
            ),
            if (onResolve != null || onIgnore != null) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (onResolve != null)
                    FilledButton.icon(
                      onPressed: onResolve,
                      icon: const Icon(Icons.link),
                      label: const Text('Resolver'),
                    ),
                  if (onIgnore != null)
                    OutlinedButton.icon(
                      onPressed: onIgnore,
                      icon: const Icon(Icons.block),
                      label: const Text('Ignorar'),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ProductResolveDialog extends StatefulWidget {
  const _ProductResolveDialog({
    required this.service,
    required this.match,
  });

  final DocumentIntelligenceService service;
  final DocumentLineMatch match;

  @override
  State<_ProductResolveDialog> createState() => _ProductResolveDialogState();
}

class _ProductResolveDialogState extends State<_ProductResolveDialog> {
  late final TextEditingController _searchController;
  bool _isLoading = true;
  bool _isSaving = false;
  String? _error;
  List<DocumentProductCandidate> _products = const <DocumentProductCandidate>[];

  @override
  void initState() {
    super.initState();
    _searchController =
        TextEditingController(text: widget.match.rawDescription);
    _search();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final products = await widget.service.searchProducts(
        _searchController.text,
      );
      if (!mounted) return;
      setState(() {
        _products = products;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = 'No se pudo buscar productos: $error';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _resolve(DocumentProductCandidate product) async {
    setState(() {
      _isSaving = true;
      _error = null;
    });
    try {
      await widget.service.resolveLineMatch(
        matchId: widget.match.id,
        product: product,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = 'No se pudo resolver: $error';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  Future<void> _createProduct() async {
    setState(() {
      _isSaving = true;
      _error = null;
    });
    try {
      await widget.service.createProductFromLineMatch(widget.match.id);
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = 'No se pudo crear el producto: $error';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Resolver linea'),
      content: SizedBox(
        width: 720,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.match.rawDescription),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _searchController,
                    decoration: const InputDecoration(
                      labelText: 'Buscar producto',
                      border: OutlineInputBorder(),
                    ),
                    onSubmitted: (_) => _search(),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: _isLoading ? null : _search,
                  icon: const Icon(Icons.search),
                  label: const Text('Buscar'),
                ),
              ],
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              _ErrorBanner(message: _error!),
            ],
            const SizedBox(height: 12),
            if (_isLoading)
              const Center(
                  child: Padding(
                padding: EdgeInsets.all(24),
                child: CircularProgressIndicator(),
              ))
            else if (_products.isEmpty)
              const _EmptyPanel(
                title: 'Sin candidatos',
                description: 'Prueba con menos palabras o con el SKU.',
              )
            else
              Flexible(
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
                          if (product.sku.isNotEmpty) 'SKU ${product.sku}',
                          if (product.supplierName?.isNotEmpty == true)
                            product.supplierName!,
                          'Costo ${product.cost.toStringAsFixed(0)}',
                        ].join(' · '),
                      ),
                      trailing: FilledButton(
                        onPressed: _isSaving ? null : () => _resolve(product),
                        child: const Text('Usar'),
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton.icon(
          onPressed: _isSaving ? null : _createProduct,
          icon: const Icon(Icons.add_box_outlined),
          label: const Text('Crear producto'),
        ),
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cerrar'),
        ),
      ],
    );
  }
}

class _LineageIngestionCard extends StatelessWidget {
  const _LineageIngestionCard({required this.ingestion});

  final DocumentIngestion ingestion;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: Theme.of(context)
              .colorScheme
              .outlineVariant
              .withValues(alpha: 0.45),
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () =>
            context.go('/document-intelligence/lineage/${ingestion.id}'),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              const Icon(Icons.account_tree_outlined),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      ingestion.displaySupplierName,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      ingestion.sourceFilename ?? 'Documento sin nombre',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.arrow_forward_ios, size: 16),
            ],
          ),
        ),
      ),
    );
  }
}

Widget _summaryMetrics(DocumentIntelligenceWorkspaceSummary summary) {
  return _SummaryGrid(summary: summary);
}
