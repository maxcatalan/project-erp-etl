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
  bool _isCheckingReadiness = false;
  String? _errorMessage;
  DocumentIntelligenceWorkspaceSummary? _summary;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _runPipelineTest() async {
    setState(() {
      _isCheckingReadiness = true;
      _errorMessage = null;
    });

    try {
      final checks = await _service.runReadinessChecks();
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => _ReadinessCheckDialog(checks: checks),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'No se pudo probar el pipeline: $error';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isCheckingReadiness = false;
        });
      }
    }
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
    final summary = _summary;
    final sourceReady = (summary?.productCount ?? 0) > 0;
    final erpReady = sourceReady;
    final vendorReady = (summary?.supplierCount ?? 0) > 0;
    final configReady = (summary?.configCount ?? 0) > 0;
    final ingestionReady = (summary?.ingestionCount ?? 0) > 0;
    final matchingReady = (summary?.lineMatchCount ?? 0) > 0;
    final readinessChecks = <bool>[
      sourceReady,
      erpReady,
      vendorReady,
      configReady,
      ingestionReady,
    ];
    final readiness = summary == null
        ? 0
        : ((readinessChecks.where((ready) => ready).length /
                    readinessChecks.length) *
                100)
            .round();
    final setupModules = <_WorkspaceModuleCardData>[
      _WorkspaceModuleCardData(
        title: 'ERP',
        description:
            'Define columnas de salida. El catalogo y datos base vienen del ERP completo, sin modulo Data Source aparte.',
        route: '/document-intelligence/erp',
        originRoute: '/erp',
        icon: Icons.account_tree_outlined,
        status: erpReady ? 'Configured' : 'Needs catalog',
        statusTone:
            erpReady ? _ModuleStatusTone.ready : _ModuleStatusTone.pending,
        detail: sourceReady
            ? '${summary!.productCount} ERP products available'
            : 'No ERP products found yet',
      ),
      _WorkspaceModuleCardData(
        title: 'Vendor',
        description:
            'Configura proveedores, RUTs y métodos soportados por documento.',
        route: '/document-intelligence/vendor',
        originRoute: '/vendor',
        icon: Icons.storefront_outlined,
        status: vendorReady ? 'Configured' : 'Pending',
        statusTone:
            vendorReady ? _ModuleStatusTone.ready : _ModuleStatusTone.pending,
        detail: '${summary?.supplierCount ?? 0} vendor profiles',
      ),
      _WorkspaceModuleCardData(
        title: 'Extraction Config',
        description:
            'Mantén las reglas por proveedor y método para extraer y normalizar.',
        route: '/document-intelligence/extraction-config',
        originRoute: '/extraction-config',
        icon: Icons.rule_folder_outlined,
        status: configReady ? 'Configured' : 'Pending',
        statusTone:
            configReady ? _ModuleStatusTone.ready : _ModuleStatusTone.pending,
        detail: '${summary?.configCount ?? 0} active configurations',
      ),
    ];

    final operationModules = <_WorkspaceModuleCardData>[
      _WorkspaceModuleCardData(
        title: 'Read & Transform',
        description:
            'Sube XML, PDF o imágenes en lote, valida la extracción y exporta CSV.',
        route: '/document-intelligence/read-transform',
        originRoute: '/read-transform',
        icon: Icons.document_scanner_outlined,
        status: configReady ? 'Ready' : 'Needs setup',
        statusTone:
            configReady ? _ModuleStatusTone.ready : _ModuleStatusTone.pending,
        detail: '${summary?.ingestionCount ?? 0} processed documents',
      ),
      _WorkspaceModuleCardData(
        title: 'Mapping Table',
        description:
            'Revisa cómo se enlazan descripciones entrantes con el catálogo.',
        route: '/document-intelligence/mapping-table',
        originRoute: '/mapping-table',
        icon: Icons.table_chart_outlined,
        status: sourceReady ? 'Available' : 'No data',
        statusTone:
            sourceReady ? _ModuleStatusTone.ready : _ModuleStatusTone.pending,
        detail: '${summary?.productCount ?? 0} ERP products mapped',
      ),
      _WorkspaceModuleCardData(
        title: 'Matching',
        description:
            'Supervisa el estado de resolución de líneas y el matching producto-a-producto.',
        route: '/document-intelligence/matching',
        originRoute: '/matching',
        icon: Icons.join_right_outlined,
        status: matchingReady ? 'Available' : 'No lines',
        statusTone: matchingReady
            ? ((summary?.unmatchedLineCount ?? 0) == 0
                ? _ModuleStatusTone.ready
                : _ModuleStatusTone.warning)
            : _ModuleStatusTone.pending,
        detail:
            '${summary?.lineMatchCount ?? 0} lines, ${summary?.unmatchedLineCount ?? 0} unresolved',
      ),
      _WorkspaceModuleCardData(
        title: 'Data Lineage',
        description:
            'Traza el documento desde el payload bruto hasta el payload normalizado.',
        route: '/document-intelligence/lineage',
        originRoute: '/lineage',
        icon: Icons.account_tree_outlined,
        status: ingestionReady ? 'Available' : 'Needs documents',
        statusTone: ingestionReady
            ? _ModuleStatusTone.ready
            : _ModuleStatusTone.pending,
        detail: ingestionReady
            ? 'Live lineage from ${summary!.ingestionCount} ingestions'
            : 'Process a document first',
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
                _ReadinessPanel(
                  readiness: readiness,
                  summary: _summary!,
                  suggestedRoute: _suggestedRoute(
                    sourceReady: sourceReady,
                    vendorReady: vendorReady,
                    configReady: configReady,
                    ingestionReady: ingestionReady,
                  ),
                  suggestedLabel: _suggestedLabel(
                    sourceReady: sourceReady,
                    vendorReady: vendorReady,
                    configReady: configReady,
                    ingestionReady: ingestionReady,
                  ),
                  isChecking: _isCheckingReadiness,
                  onRunCheck: _runPipelineTest,
                ),
                const SizedBox(height: 16),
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

  String _suggestedRoute({
    required bool sourceReady,
    required bool vendorReady,
    required bool configReady,
    required bool ingestionReady,
  }) {
    if (!sourceReady) return '/inventory/products';
    if (!vendorReady) return '/document-intelligence/vendor';
    if (!configReady) return '/document-intelligence/extraction-config';
    if (!ingestionReady) return '/document-intelligence/read-transform';
    return '/document-intelligence/matching';
  }

  String _suggestedLabel({
    required bool sourceReady,
    required bool vendorReady,
    required bool configReady,
    required bool ingestionReady,
  }) {
    if (!sourceReady) return 'Cargar catálogo ERP';
    if (!vendorReady) return 'Configurar Vendor';
    if (!configReady) return 'Crear Extraction Config';
    if (!ingestionReady) return 'Procesar documento';
    return 'Revisar Matching';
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
                    const SizedBox(height: 8),
                    Text(
                      'Data Source no se duplica: el ERP completo actua como fuente de datos.',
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
          const Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _TagChip(label: 'Módulo propio'),
              _TagChip(label: 'Gemini-only'),
              _TagChip(label: 'Supabase-native'),
              _TagChip(label: 'Submódulos 1:1'),
              _TagChip(label: 'Sin Data Source externo'),
            ],
          ),
        ],
      ),
    );
  }
}

class DocumentIntelligenceErpConfigPage extends StatelessWidget {
  const DocumentIntelligenceErpConfigPage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return MainLayout(
      title: 'ERP',
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const _PageIntro(
            title: 'ERP',
            description:
                'Este ERP tiene una sola salida para compras. Extraction Config debe convertir cada línea de factura a cuatro columnas finales.',
            originRoute: '/erp',
          ),
          const SizedBox(height: 16),
          const _InfoBanner(
            message:
                'No necesitas crear varios ERP como en Test-2. Aquí el ERP destino ya es el sistema actual; lo configurable vive en Extraction Config: filtros, variables, UOM, fórmulas y mapping.',
          ),
          const SizedBox(height: 16),
          _CanonicalOutputCard(theme: theme),
          const SizedBox(height: 16),
          _OutputFlowCard(theme: theme),
          const SizedBox(height: 16),
          _ExtractionPreparationCard(theme: theme),
        ],
      ),
    );
  }
}

class _CanonicalOutputCard extends StatelessWidget {
  const _CanonicalOutputCard({required this.theme});

  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    const columns = [
      (
        icon: Icons.qr_code_2_outlined,
        title: 'SKU',
        description: 'Código interno del producto matcheado.'
      ),
      (
        icon: Icons.inventory_2_outlined,
        title: 'Nombre Interno',
        description: 'Nombre del producto dentro del ERP.'
      ),
      (
        icon: Icons.scale_outlined,
        title: 'Cantidad',
        description: 'Cantidad final ya convertida por UOM / pack size.'
      ),
      (
        icon: Icons.payments_outlined,
        title: 'Costo Unitario',
        description: 'Costo unitario final, listo para compra.'
      ),
    ];

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Salida final fija',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Read & Transform siempre termina en esta tabla. Las configs complejas solo existen para llegar correctamente a estos cuatro campos.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 18),
            LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 760;
                return GridView.count(
                  crossAxisCount: wide ? 4 : 1,
                  childAspectRatio: wide ? 1.65 : 4.2,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    for (final column in columns)
                      _OutputColumnTile(
                        icon: column.icon,
                        title: column.title,
                        description: column.description,
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _OutputColumnTile extends StatelessWidget {
  const _OutputColumnTile({
    required this.icon,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color:
            theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.28),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.45),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 22, color: theme.colorScheme.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  description,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _OutputFlowCard extends StatelessWidget {
  const _OutputFlowCard({required this.theme});

  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    const steps = [
      ('Factura', 'tabla visible OCR'),
      ('Match', 'producto + alias proveedor'),
      ('Transform', 'UOM, variables, fórmulas'),
      ('ERP Output', '4 columnas finales'),
    ];

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Flujo esperado',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 18),
            LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 720;
                if (!wide) {
                  return Column(
                    children: [
                      for (var index = 0; index < steps.length; index++)
                        _FlowStepTile(
                          number: index + 1,
                          title: steps[index].$1,
                          description: steps[index].$2,
                          vertical: true,
                        ),
                    ],
                  );
                }
                return Row(
                  children: [
                    for (var index = 0; index < steps.length; index++) ...[
                      Expanded(
                        child: _FlowStepTile(
                          number: index + 1,
                          title: steps[index].$1,
                          description: steps[index].$2,
                        ),
                      ),
                      if (index < steps.length - 1)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: Icon(
                            Icons.arrow_forward,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _FlowStepTile extends StatelessWidget {
  const _FlowStepTile({
    required this.number,
    required this.title,
    required this.description,
    this.vertical = false,
  });

  final int number;
  final String title;
  final String description;
  final bool vertical;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final content = [
      CircleAvatar(
        radius: 16,
        backgroundColor: theme.colorScheme.primary,
        foregroundColor: theme.colorScheme.onPrimary,
        child: Text('$number'),
      ),
      const SizedBox(width: 10, height: 10),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              description,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    ];

    return Container(
      margin: vertical ? const EdgeInsets.only(bottom: 10) : EdgeInsets.zero,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color:
            theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(children: content),
    );
  }
}

class _ExtractionPreparationCard extends StatelessWidget {
  const _ExtractionPreparationCard({required this.theme});

  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    const items = [
      'SKU y Nombre Interno deben venir desde el producto ERP matcheado.',
      'Cantidad queda definida por cada plantilla: directa, variable, fórmula o blanco.',
      'Costo Unitario queda definido por cada plantilla: directo, variable, fórmula o blanco.',
      'Campos extra de Test-2 pueden existir en variables o fórmulas, pero no salen al payload final.',
    ];

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Preparar Extraction Config',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 12),
            for (final item in items)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.check_circle_outline,
                      size: 18,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 10),
                    Expanded(child: Text(item)),
                  ],
                ),
              ),
          ],
        ),
      ),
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
  List<DocumentIntelligenceVendorProfile> _vendors =
      const <DocumentIntelligenceVendorProfile>[];
  String _myCompanyRut = '';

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
        _service.listVendorProfiles(),
        _service.getMyCompanyRut(),
      ]);
      if (!mounted) return;
      setState(() {
        _vendors = results[0] as List<DocumentIntelligenceVendorProfile>;
        _myCompanyRut = (results[1] as String?) ?? '';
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
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: TextEditingController(text: _myCompanyRut)
                        ..selection = TextSelection.collapsed(
                          offset: _myCompanyRut.length,
                        ),
                      decoration: const InputDecoration(
                        labelText: 'My Company RUT',
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (value) => _myCompanyRut = value,
                    ),
                  ),
                  const SizedBox(width: 12),
                  FilledButton(
                    onPressed: () async {
                      try {
                        await _service.saveMyCompanyRut(_myCompanyRut);
                        await _load();
                      } catch (error) {
                        if (!mounted) return;
                        setState(() {
                          _errorMessage = 'No se pudo guardar RUT: $error';
                        });
                      }
                    },
                    child: const Text('Guardar RUT'),
                  ),
                  const SizedBox(width: 12),
                  FilledButton.icon(
                    onPressed: () => _openVendorDialog(),
                    icon: const Icon(Icons.add),
                    label: const Text('Configurar vendor'),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                '${_vendors.length} vendors visibles',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
              const SizedBox(height: 12),
              if (_vendors.isEmpty)
                const _EmptyPanel(
                  title: 'Todavía no hay proveedores',
                  description:
                      'Crea proveedores en Compras para usar este submódulo con configuración por método.',
                )
              else
                ..._vendors.map((vendor) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _VendorProfileCard(
                        vendor: vendor,
                        onEdit: () => _openVendorDialog(vendor: vendor),
                        onDelete: vendor.id.isEmpty
                            ? null
                            : () => _deleteVendor(vendor),
                      ),
                    )),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _openVendorDialog({
    DocumentIntelligenceVendorProfile? vendor,
  }) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => _VendorEditorDialog(
        service: _service,
        vendor: vendor,
      ),
    );
    if (saved == true) {
      await _load();
    }
  }

  Future<void> _deleteVendor(DocumentIntelligenceVendorProfile vendor) async {
    try {
      await _service.deleteVendorProfile(vendor.id);
      await _load();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'No se pudo eliminar vendor: $error';
      });
    }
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
  Map<String, DocumentIntelligenceErpProfile> _erpsById =
      const <String, DocumentIntelligenceErpProfile>{};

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
        _service.listErpProfiles(),
      ]);
      if (!mounted) return;
      final suppliers =
          (results[1] as List<DocumentIntelligenceSupplierOverview>);
      final erps = (results[2] as List<DocumentIntelligenceErpProfile>);
      setState(() {
        _configs = results[0] as List<SupplierDocumentConfig>;
        _suppliersById = {
          for (final supplier in suppliers) supplier.id: supplier,
        };
        _erpsById = {
          for (final erp in erps) erp.id: erp,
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
                  final erpName = config.erpId == null
                      ? 'ERP sin definir'
                      : (_erpsById[config.erpId!]?.name ?? 'ERP desconocido');
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _ConfigCard(
                      config: config,
                      supplierName: supplier?.name ?? 'Proveedor desconocido',
                      erpName: erpName,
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
        erps: _erpsById.values.toList(growable: false),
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
  final TextEditingController _searchController = TextEditingController();

  bool _isLoading = true;
  String? _errorMessage;
  List<DocumentMappingProductRecord> _records =
      const <DocumentMappingProductRecord>[];
  List<DocumentIntelligenceSupplierOverview> _suppliers =
      const <DocumentIntelligenceSupplierOverview>[];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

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
        _service.listMappingProducts(
          search: _searchController.text,
          limit: 250,
        ),
        _service.listSupplierOverviews(limit: 500),
      ]);
      if (!mounted) return;
      setState(() {
        _records = results[0] as List<DocumentMappingProductRecord>;
        _suppliers = results[1] as List<DocumentIntelligenceSupplierOverview>;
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

  Future<void> _openAliasEditor(
    DocumentMappingProductRecord record, {
    DocumentProductVendorAlias? alias,
    String? initialAlias,
  }) async {
    final changed = await showDialog<bool>(
      context: context,
      builder: (context) => _MappingAliasEditorDialog(
        service: _service,
        product: record.product,
        suppliers: _suppliers,
        alias: alias,
        initialAlias: initialAlias,
      ),
    );
    if (changed == true) {
      await _load();
    }
  }

  Future<void> _openProductCompatEditor(
    DocumentMappingProductRecord record,
  ) async {
    final changed = await showDialog<bool>(
      context: context,
      builder: (context) => _MappingProductCompatDialog(
        service: _service,
        product: record.product,
      ),
    );
    if (changed == true) {
      await _load();
    }
  }

  Future<void> _deleteAlias(DocumentProductVendorAlias alias) async {
    if (alias.id == null || alias.id!.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Borrar alias'),
        content: Text('Se borrará "${alias.name}".'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Borrar'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await _service.deleteMappingAlias(alias.id!);
      if (!mounted) return;
      await _load();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'No se pudo borrar el alias: $error';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final aliasCount = _records.fold<int>(
      0,
      (sum, record) => sum + record.aliases.length,
    );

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
                  'Base local para calzar líneas OCR contra productos ERP. El formato visual sigue Test-2, pero la fuente es la tabla products y sus aliases OCR locales.',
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
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _searchController,
                      decoration: const InputDecoration(
                        labelText: 'Buscar producto o alias',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.search),
                      ),
                      onSubmitted: (_) => _load(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    onPressed: _load,
                    icon: const Icon(Icons.search),
                    label: const Text('Buscar'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _TagChip(label: '${_records.length} productos'),
                  _TagChip(label: '$aliasCount aliases'),
                  const _TagChip(label: 'Fuente products'),
                ],
              ),
              const SizedBox(height: 16),
              if (_records.isEmpty)
                const _EmptyPanel(
                  title: 'No hay productos en la tabla',
                  description:
                      'Carga productos en Inventario para usar esta tabla como base OCR.',
                )
              else
                _MappingProductsTable(
                  records: _records,
                  onAddAlias: (record, value) =>
                      _openAliasEditor(record, initialAlias: value),
                  onEditAlias: (record, alias) =>
                      _openAliasEditor(record, alias: alias),
                  onDeleteAlias: _deleteAlias,
                  onEditProductCompat: _openProductCompatEditor,
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MappingProductsTable extends StatelessWidget {
  const _MappingProductsTable({
    required this.records,
    required this.onAddAlias,
    required this.onEditAlias,
    required this.onDeleteAlias,
    required this.onEditProductCompat,
  });

  final List<DocumentMappingProductRecord> records;
  final void Function(DocumentMappingProductRecord record, String value)
      onAddAlias;
  final void Function(
    DocumentMappingProductRecord record,
    DocumentProductVendorAlias alias,
  ) onEditAlias;
  final ValueChanged<DocumentProductVendorAlias> onDeleteAlias;
  final ValueChanged<DocumentMappingProductRecord> onEditProductCompat;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final borderColor = theme.colorScheme.outlineVariant.withValues(alpha: 0.7);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Showing ${records.length} of ${records.length} products',
          style: theme.textTheme.titleMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Container(
            decoration: BoxDecoration(
              border: Border.all(color: borderColor),
              borderRadius: BorderRadius.circular(8),
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 1160),
                child: Table(
                  columnWidths: const {
                    0: FixedColumnWidth(216),
                    1: FixedColumnWidth(330),
                    2: FlexColumnWidth(),
                  },
                  border: TableBorder(
                    horizontalInside: BorderSide(color: borderColor),
                    verticalInside: BorderSide(color: borderColor),
                  ),
                  defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                  children: [
                    _headerRow(context),
                    ...records.map(
                      (record) => _bodyRow(
                        context,
                        record,
                        borderColor,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  TableRow _headerRow(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.labelLarge?.copyWith(
      fontWeight: FontWeight.w800,
      color: theme.colorScheme.onSurface,
    );
    Widget cell(String text) => Container(
          color: theme.colorScheme.surfaceContainerHighest.withValues(
            alpha: 0.45,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          child: Text(text, style: style),
        );

    return TableRow(
      children: [
        cell('SKU'),
        cell('Name'),
        cell('Nombres en Facturas'),
      ],
    );
  }

  TableRow _bodyRow(
    BuildContext context,
    DocumentMappingProductRecord record,
    Color borderColor,
  ) {
    final theme = Theme.of(context);
    final product = record.product;
    return TableRow(
      decoration: BoxDecoration(
        color: records.indexOf(record).isOdd
            ? theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.22)
            : theme.colorScheme.surface,
      ),
      children: [
        _cell(
          context,
          SelectableText(
            product.sku.isEmpty ? '—' : product.sku,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontFamily: 'monospace',
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        _cell(
          context,
          Text(
            product.name,
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyMedium,
          ),
        ),
        _cell(
          context,
          _MappingAliasListCell(
            record: record,
            aliases: record.aliases,
            onAdd: (value) => onAddAlias(record, value),
            onEdit: (alias) => onEditAlias(record, alias),
            onDelete: onDeleteAlias,
            onEditProductCompat: () => onEditProductCompat(record),
          ),
        ),
      ],
    );
  }

  Widget _cell(BuildContext context, Widget child) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: child,
    );
  }
}

class _MappingAliasListCell extends StatelessWidget {
  const _MappingAliasListCell({
    required this.record,
    required this.aliases,
    required this.onAdd,
    required this.onEdit,
    required this.onDelete,
    required this.onEditProductCompat,
  });

  final DocumentMappingProductRecord record;
  final List<DocumentProductVendorAlias> aliases;
  final ValueChanged<String> onAdd;
  final ValueChanged<DocumentProductVendorAlias> onEdit;
  final ValueChanged<DocumentProductVendorAlias> onDelete;
  final VoidCallback onEditProductCompat;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ...aliases.map(
          (alias) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _MappingAliasPill(
              alias: alias,
              onEdit: () => onEdit(alias),
              onDelete: () => onDelete(alias),
              onEditProductCompat: onEditProductCompat,
            ),
          ),
        ),
        _MappingAddAliasRow(onAdd: onAdd),
      ],
    );
  }
}

class _MappingAddAliasRow extends StatefulWidget {
  const _MappingAddAliasRow({required this.onAdd});

  final ValueChanged<String> onAdd;

  @override
  State<_MappingAddAliasRow> createState() => _MappingAddAliasRowState();
}

class _MappingAddAliasRowState extends State<_MappingAddAliasRow> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    widget.onAdd(_controller.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        SizedBox(
          width: 200,
          child: TextField(
            controller: _controller,
            decoration: const InputDecoration(
              hintText: 'Agregar alias...',
              border: OutlineInputBorder(),
              isDense: true,
            ),
            onSubmitted: (_) => _submit(),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 34,
          height: 34,
          child: IconButton.filled(
            tooltip: 'Agregar alias',
            style: IconButton.styleFrom(
              backgroundColor: Colors.green,
              foregroundColor: Colors.white,
              padding: EdgeInsets.zero,
            ),
            onPressed: _submit,
            icon: const Icon(Icons.add, size: 20),
          ),
        ),
        const SizedBox(width: 8),
        TextButton.icon(
          onPressed: () => widget.onAdd(''),
          icon: const Icon(Icons.open_in_new, size: 16),
          label: Text(
            'Configurar',
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.primary,
            ),
          ),
        ),
      ],
    );
  }
}

class _MappingSelectLikeBox extends StatelessWidget {
  const _MappingSelectLikeBox({
    required this.text,
    this.width,
  });

  final String text;
  final double? width;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: width,
      height: 30,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border.all(
            color: theme.colorScheme.primary.withValues(alpha: 0.45)),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium,
            ),
          ),
          const Icon(Icons.keyboard_arrow_down, size: 18),
        ],
      ),
    );
  }
}

class _MappingAliasSectionRow extends StatelessWidget {
  const _MappingAliasSectionRow({
    required this.label,
    required this.child,
  });

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: theme.colorScheme.primary.withValues(alpha: 0.04),
        border: Border(
          top: BorderSide(
            color: theme.colorScheme.primary.withValues(alpha: 0.16),
          ),
        ),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 160,
            child: Text(
              label,
              style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.primary,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          Expanded(child: child),
        ],
      ),
    );
  }
}

class _MappingAliasPill extends StatelessWidget {
  const _MappingAliasPill({
    required this.alias,
    required this.onEdit,
    required this.onDelete,
    required this.onEditProductCompat,
  });

  final DocumentProductVendorAlias alias;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onEditProductCompat;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    final packSize = alias.packSizes.isNotEmpty
        ? alias.packSizes.first
        : const DocumentProductPackSize(unitType: 'Default', quantity: 1);
    final unit = packSize.unitType.isNotEmpty ? packSize.unitType : 'Default';
    final qty = packSize.quantity?.toStringAsFixed(0) ?? '1';

    return Container(
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.06),
        border: Border.all(color: accent.withValues(alpha: 0.65)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 8, 6),
            child: Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: onEdit,
                    child: Container(
                      height: 38,
                      alignment: Alignment.centerLeft,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surface,
                        border: Border.all(
                          color: theme.colorScheme.outlineVariant,
                        ),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        alias.name.isEmpty ? 'New Alias' : alias.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyLarge,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                _MappingSelectLikeBox(
                  text: alias.supplier.isEmpty ? '— Vendor —' : alias.supplier,
                  width: 184,
                ),
                const SizedBox(width: 6),
                _MappingSelectLikeBox(
                  text: alias.method.isEmpty ? '— Method —' : alias.method,
                  width: 146,
                ),
                IconButton(
                  tooltip: 'Borrar',
                  visualDensity: VisualDensity.compact,
                  color: theme.colorScheme.error,
                  onPressed: alias.id == null ? null : onDelete,
                  icon: const Icon(Icons.close, size: 18),
                ),
              ],
            ),
          ),
          _MappingAliasSectionRow(
            label: 'IMPUESTOS\nADICIONALES',
            child: _MappingSelectLikeBox(
              text: alias.impuestosAdicionales.isEmpty
                  ? '+ Impuesto adicional'
                  : '${alias.impuestosAdicionales.length} impuesto(s)',
            ),
          ),
          _MappingAliasSectionRow(
            label: '',
            child: Row(
              children: [
                _MappingSelectLikeBox(text: unit, width: 96),
                const SizedBox(width: 8),
                Text(
                  '→',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  width: 74,
                  height: 38,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface,
                    border: Border.all(color: theme.colorScheme.outlineVariant),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(qty, style: theme.textTheme.bodyLarge),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  onPressed: onEdit,
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  child: const Text('+ UOM'),
                ),
              ],
            ),
          ),
          _MappingAliasSectionRow(
            label: 'OTROS COSTOS',
            child: Row(
              children: [
                Expanded(
                  child: Container(
                    height: 38,
                    alignment: Alignment.centerLeft,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surface,
                      border:
                          Border.all(color: theme.colorScheme.outlineVariant),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      alias.otrosCostos.isEmpty
                          ? 'Nombre'
                          : '${alias.otrosCostos.length} costo(s)',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: alias.otrosCostos.isEmpty
                            ? theme.colorScheme.onSurfaceVariant
                            : theme.colorScheme.onSurface,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  width: 68,
                  height: 38,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface,
                    border: Border.all(color: theme.colorScheme.outlineVariant),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Text('%'),
                ),
                const SizedBox(width: 6),
                SizedBox(
                  width: 34,
                  height: 34,
                  child: IconButton.filled(
                    tooltip: 'Editar costos',
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.green,
                      foregroundColor: Colors.white,
                      padding: EdgeInsets.zero,
                    ),
                    onPressed: onEdit,
                    icon: const Icon(Icons.add, size: 20),
                  ),
                ),
                IconButton(
                  tooltip: 'Compatibilidad producto',
                  visualDensity: VisualDensity.compact,
                  onPressed: onEditProductCompat,
                  icon: const Icon(Icons.tune_outlined, size: 18),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MappingAliasEditorDialog extends StatefulWidget {
  const _MappingAliasEditorDialog({
    required this.service,
    required this.product,
    required this.suppliers,
    this.alias,
    this.sourceMatch,
    this.initialAlias,
    this.initialSupplierId,
    this.initialSupplierName,
    this.initialMethod,
  });

  final DocumentIntelligenceService service;
  final DocumentProductCandidate product;
  final List<DocumentIntelligenceSupplierOverview> suppliers;
  final DocumentProductVendorAlias? alias;
  final DocumentLineMatch? sourceMatch;
  final String? initialAlias;
  final String? initialSupplierId;
  final String? initialSupplierName;
  final String? initialMethod;

  @override
  State<_MappingAliasEditorDialog> createState() =>
      _MappingAliasEditorDialogState();
}

class _MappingAliasEditorDialogState extends State<_MappingAliasEditorDialog> {
  late final TextEditingController _aliasController;
  late final TextEditingController _supplierCodeController;
  late String? _supplierId;
  late String _method;
  late bool _isPrimary;
  late List<DocumentProductPackSize> _packSizes;
  late List<DocumentProductTaxRule> _taxes;
  late List<DocumentProductOtherCost> _costs;
  bool _isSaving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _aliasController = TextEditingController(
      text: widget.alias?.name ?? widget.initialAlias ?? '',
    );
    _supplierCodeController = TextEditingController(
      text: widget.alias?.supplierCode ?? widget.product.supplierCode ?? '',
    );
    _supplierId = widget.alias?.supplierId ?? widget.initialSupplierId;
    _method = widget.alias?.method ?? widget.initialMethod ?? '';
    _isPrimary = widget.alias?.isPrimary ?? false;
    _packSizes = widget.alias?.packSizes.isNotEmpty == true
        ? List<DocumentProductPackSize>.from(widget.alias!.packSizes)
        : <DocumentProductPackSize>[
            const DocumentProductPackSize(unitType: '', quantity: null),
          ];
    _taxes = List<DocumentProductTaxRule>.from(
      widget.alias?.impuestosAdicionales ?? const <DocumentProductTaxRule>[],
    );
    _costs = List<DocumentProductOtherCost>.from(
      widget.alias?.otrosCostos ?? const <DocumentProductOtherCost>[],
    );
  }

  @override
  void dispose() {
    _aliasController.dispose();
    _supplierCodeController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _isSaving = true;
      _error = null;
    });
    try {
      final supplier = widget.suppliers
          .cast<DocumentIntelligenceSupplierOverview?>()
          .firstWhere(
            (item) => item?.id == _supplierId,
            orElse: () => null,
          );
      if (widget.sourceMatch != null && widget.alias == null) {
        await widget.service.saveLineMatchAlias(
          match: widget.sourceMatch!,
          product: widget.product,
          supplierId: _supplierId,
          supplierName: supplier?.name ?? widget.initialSupplierName,
          alias: _aliasController.text,
          supplierCode: _supplierCodeController.text.trim(),
          method: _method,
          isPrimary: _isPrimary,
          packSizes: _packSizes,
          impuestosAdicionales: _taxes,
          otrosCostos: _costs,
        );
      } else {
        await widget.service.saveMappingAlias(
          id: widget.alias?.id,
          productId: widget.product.id,
          supplierId: _supplierId,
          supplierName: supplier?.name ??
              widget.alias?.supplier ??
              widget.initialSupplierName,
          alias: _aliasController.text,
          supplierCode: _supplierCodeController.text.trim(),
          method: _method,
          isPrimary: _isPrimary,
          packSizes: _packSizes,
          impuestosAdicionales: _taxes,
          otrosCostos: _costs,
        );
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = 'No se pudo guardar el alias: $error';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  void _editTaxes() async {
    final controller = TextEditingController(
      text: _taxes.map((tax) => tax.tipoImp).join(','),
    );
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Impuestos adicionales'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(
            labelText: 'Códigos separados por coma',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(null),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(controller.text),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (result == null) return;
    setState(() {
      _taxes = result
          .split(',')
          .map((item) => int.tryParse(item.trim()))
          .whereType<int>()
          .map((tipoImp) => DocumentProductTaxRule(tipoImp: tipoImp))
          .toList(growable: false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final supplierIds = widget.suppliers.map((supplier) => supplier.id).toSet();
    final selectedSupplierId =
        _supplierId != null && supplierIds.contains(_supplierId)
            ? _supplierId
            : null;
    return AlertDialog(
      title: Text(widget.alias == null ? 'Nuevo alias' : 'Editar alias'),
      content: SizedBox(
        width: 760,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_error != null) ...[
                _ErrorBanner(message: _error!),
                const SizedBox(height: 12),
              ],
              Text(
                widget.product.name,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _aliasController,
                decoration: const InputDecoration(
                  labelText: 'Alias',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: selectedSupplierId,
                decoration: const InputDecoration(
                  labelText: 'Proveedor',
                  border: OutlineInputBorder(),
                ),
                items: [
                  const DropdownMenuItem<String>(
                    value: null,
                    child: Text('Sin proveedor'),
                  ),
                  ...widget.suppliers.map(
                    (supplier) => DropdownMenuItem<String>(
                      value: supplier.id,
                      child: Text(supplier.name),
                    ),
                  ),
                ],
                onChanged: (value) => setState(() => _supplierId = value),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _method.isEmpty ? null : _method,
                      decoration: const InputDecoration(
                        labelText: 'Método',
                        border: OutlineInputBorder(),
                      ),
                      items: const [
                        DropdownMenuItem(value: 'image', child: Text('image')),
                        DropdownMenuItem(value: 'pdf', child: Text('pdf')),
                        DropdownMenuItem(value: 'xml', child: Text('xml')),
                      ],
                      onChanged: (value) =>
                          setState(() => _method = value ?? ''),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: _supplierCodeController,
                      decoration: const InputDecoration(
                        labelText: 'Supplier Code',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _isPrimary,
                title: const Text('Alias principal'),
                onChanged: (value) => setState(() => _isPrimary = value),
              ),
              const SizedBox(height: 12),
              _ConfigSectionCard(
                title: 'Pack Sizes',
                subtitle: 'UOM y cantidades estilo Test-2.',
                trailing: OutlinedButton.icon(
                  onPressed: () => setState(() {
                    _packSizes = [
                      ..._packSizes,
                      const DocumentProductPackSize(
                        unitType: '',
                        quantity: null,
                      ),
                    ];
                  }),
                  icon: const Icon(Icons.add),
                  label: const Text('Agregar'),
                ),
                child: Column(
                  children: _packSizes.asMap().entries.map((entry) {
                    final index = entry.key;
                    final packSize = entry.value;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              initialValue: packSize.unitType,
                              decoration: const InputDecoration(
                                labelText: 'Unit Type',
                                border: OutlineInputBorder(),
                              ),
                              onChanged: (value) => setState(() {
                                _packSizes[index] = DocumentProductPackSize(
                                  unitType: value,
                                  quantity: packSize.quantity,
                                  otrosCostos: packSize.otrosCostos,
                                );
                              }),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextFormField(
                              initialValue: packSize.quantity?.toString() ?? '',
                              decoration: const InputDecoration(
                                labelText: 'Cantidad',
                                border: OutlineInputBorder(),
                              ),
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                decimal: true,
                              ),
                              onChanged: (value) => setState(() {
                                _packSizes[index] = DocumentProductPackSize(
                                  unitType: packSize.unitType,
                                  quantity: double.tryParse(value),
                                  otrosCostos: packSize.otrosCostos,
                                );
                              }),
                            ),
                          ),
                          IconButton(
                            onPressed: _packSizes.length <= 1
                                ? null
                                : () => setState(() {
                                      _packSizes =
                                          List<DocumentProductPackSize>.from(
                                        _packSizes,
                                      )..removeAt(index);
                                    }),
                            icon: const Icon(Icons.delete_outline),
                          ),
                        ],
                      ),
                    );
                  }).toList(growable: false),
                ),
              ),
              const SizedBox(height: 12),
              _ConfigSectionCard(
                title: 'Taxes & Costs',
                subtitle: 'Compat fields usados por Test-2.',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _TagChip(label: '${_taxes.length} impuestos'),
                        _TagChip(label: '${_costs.length} costos'),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: _editTaxes,
                          icon: const Icon(Icons.receipt_long_outlined),
                          label: const Text('Impuestos'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => setState(() {
                            _costs = [
                              ..._costs,
                              const DocumentProductOtherCost(name: '', rate: 0),
                            ];
                          }),
                          icon: const Icon(Icons.add_chart_outlined),
                          label: const Text('Costo'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    ..._costs.asMap().entries.map((entry) {
                      final index = entry.key;
                      final cost = entry.value;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Row(
                          children: [
                            Expanded(
                              child: TextFormField(
                                initialValue: cost.name,
                                decoration: const InputDecoration(
                                  labelText: 'Nombre',
                                  border: OutlineInputBorder(),
                                ),
                                onChanged: (value) => setState(() {
                                  _costs[index] = DocumentProductOtherCost(
                                    name: value,
                                    rate: cost.rate,
                                  );
                                }),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: TextFormField(
                                initialValue: cost.rate.toString(),
                                decoration: const InputDecoration(
                                  labelText: 'Rate',
                                  border: OutlineInputBorder(),
                                ),
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                  decimal: true,
                                ),
                                onChanged: (value) => setState(() {
                                  _costs[index] = DocumentProductOtherCost(
                                    name: cost.name,
                                    rate: double.tryParse(value) ?? 0,
                                  );
                                }),
                              ),
                            ),
                            IconButton(
                              onPressed: () => setState(() {
                                _costs = List<DocumentProductOtherCost>.from(
                                  _costs,
                                )..removeAt(index);
                              }),
                              icon: const Icon(Icons.delete_outline),
                            ),
                          ],
                        ),
                      );
                    }),
                  ],
                ),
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

class _MappingProductCompatDialog extends StatefulWidget {
  const _MappingProductCompatDialog({
    required this.service,
    required this.product,
  });

  final DocumentIntelligenceService service;
  final DocumentProductCandidate product;

  @override
  State<_MappingProductCompatDialog> createState() =>
      _MappingProductCompatDialogState();
}

class _MappingProductCompatDialogState
    extends State<_MappingProductCompatDialog> {
  late List<DocumentProductTaxRule> _taxes;
  late List<DocumentProductOtherCost> _costs;
  bool _isSaving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _taxes = List<DocumentProductTaxRule>.from(
      widget.product.impuestosAdicionales,
    );
    _costs = List<DocumentProductOtherCost>.from(widget.product.otrosCostos);
  }

  Future<void> _save() async {
    setState(() {
      _isSaving = true;
      _error = null;
    });
    try {
      await widget.service.updateMappingProductCompat(
        productId: widget.product.id,
        impuestosAdicionales: _taxes,
        otrosCostos: _costs,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = 'No se pudo guardar el producto: $error';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  void _editTaxes() async {
    final controller = TextEditingController(
      text: _taxes.map((tax) => tax.tipoImp).join(','),
    );
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Impuestos del producto'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(
            labelText: 'Códigos separados por coma',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(null),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(controller.text),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (result == null) return;
    setState(() {
      _taxes = result
          .split(',')
          .map((item) => int.tryParse(item.trim()))
          .whereType<int>()
          .map((tipoImp) => DocumentProductTaxRule(tipoImp: tipoImp))
          .toList(growable: false);
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Compat producto'),
      content: SizedBox(
        width: 720,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.product.name,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                _ErrorBanner(message: _error!),
              ],
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _TagChip(label: '${_taxes.length} impuestos'),
                  _TagChip(label: '${_costs.length} costos'),
                ],
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _editTaxes,
                icon: const Icon(Icons.receipt_long_outlined),
                label: const Text('Editar impuestos'),
              ),
              const SizedBox(height: 12),
              ..._costs.asMap().entries.map((entry) {
                final index = entry.key;
                final cost = entry.value;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          initialValue: cost.name,
                          decoration: const InputDecoration(
                            labelText: 'Nombre',
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (value) => setState(() {
                            _costs[index] = DocumentProductOtherCost(
                              name: value,
                              rate: cost.rate,
                            );
                          }),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          initialValue: cost.rate.toString(),
                          decoration: const InputDecoration(
                            labelText: 'Rate',
                            border: OutlineInputBorder(),
                          ),
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          onChanged: (value) => setState(() {
                            _costs[index] = DocumentProductOtherCost(
                              name: cost.name,
                              rate: double.tryParse(value) ?? 0,
                            );
                          }),
                        ),
                      ),
                      IconButton(
                        onPressed: () => setState(() {
                          _costs = List<DocumentProductOtherCost>.from(_costs)
                            ..removeAt(index);
                        }),
                        icon: const Icon(Icons.delete_outline),
                      ),
                    ],
                  ),
                );
              }),
              OutlinedButton.icon(
                onPressed: () => setState(() {
                  _costs = [
                    ..._costs,
                    const DocumentProductOtherCost(name: '', rate: 0),
                  ];
                }),
                icon: const Icon(Icons.add),
                label: const Text('Agregar costo'),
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
  String? _statusMessage;
  List<DocumentLineMatchReview> _reviews = const <DocumentLineMatchReview>[];
  List<DocumentIntelligenceSupplierOverview> _suppliers =
      const <DocumentIntelligenceSupplierOverview>[];
  DocumentMatchingConfig _matchingConfig = const DocumentMatchingConfig();
  bool _isResolving = false;
  bool _isSavingConfig = false;
  bool _isRefreshingMatches = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool keepStatus = false}) async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      if (!keepStatus) _statusMessage = null;
    });

    try {
      final results = await Future.wait([
        _service.listLineMatchReviews(limit: 120),
        _service.getMatchingConfig(),
        _service.listSupplierOverviews(limit: 500),
      ]);
      if (!mounted) return;
      setState(() {
        _reviews = results[0] as List<DocumentLineMatchReview>;
        _matchingConfig = results[1] as DocumentMatchingConfig;
        _suppliers = results[2] as List<DocumentIntelligenceSupplierOverview>;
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
    final unresolved = _reviews
        .where((review) => review.match.resolutionStatus == 'unmatched')
        .toList(growable: false);
    final unresolvedQueue = unresolved.toList(growable: false)
      ..sort(_compareQueueReviews);
    final matched = _reviews
        .where((review) => review.match.resolutionStatus == 'matched')
        .toList(growable: false);
    final queueWithCandidates =
        unresolvedQueue.where((review) => review.candidates.isNotEmpty).length;
    final queueBlocked = unresolvedQueue
        .where((review) => review.bestCandidate?.autoBlocked ?? false)
        .length;
    final usedProductIds = matched
        .map((review) => review.match.matchedProductId)
        .whereType<String>()
        .toSet();
    final productsWithAliases = _reviews
        .expand((review) => review.candidates)
        .where((candidate) => candidate.product.vendorNames.isNotEmpty)
        .map((candidate) => candidate.product.id)
        .toSet();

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
              if (_statusMessage != null) ...[
                _InfoBanner(message: _statusMessage!),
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
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.tonalIcon(
                    onPressed: _isRefreshingMatches || _isResolving
                        ? null
                        : () => _refreshMatching(onlyUnresolved: true),
                    icon: const Icon(Icons.refresh_outlined),
                    label: Text(
                      _isRefreshingMatches ? 'Re-run...' : 'Re-run pendientes',
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: _isRefreshingMatches || _isResolving
                        ? null
                        : () => _refreshMatching(onlyUnresolved: false),
                    icon: const Icon(Icons.restart_alt_outlined),
                    label: const Text('Re-run todo'),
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
              _MatchingConfigCard(
                config: _matchingConfig,
                isSaving: _isSavingConfig,
                onConfigChanged: (config) =>
                    setState(() => _matchingConfig = config),
                onSave: _saveMatchingConfig,
              ),
              const SizedBox(height: 16),
              if (_reviews.isEmpty)
                const _EmptyPanel(
                  title: 'No hay matching todavía',
                  description:
                      'En cuanto el flujo empiece a guardar decisiones, este submódulo mostrará el estado operativo del matching.',
                )
              else ...[
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Theme.of(context)
                        .colorScheme
                        .surfaceContainerHighest
                        .withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Text(
                    'Paridad Test-2: arriba ves lo ya resuelto; abajo quedan las líneas sin producto, con sugerencias, alias y UOM para decidir rápido.',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                  ),
                ),
                const SizedBox(height: 12),
                const _SectionHeader(
                  title: 'Matched',
                  subtitle:
                      'Líneas ya unidas a producto. Aquí revisas score, alias aprendido y contexto UOM.',
                ),
                const SizedBox(height: 12),
                if (matched.isEmpty)
                  const _EmptyPanel(
                    title: 'Nada resuelto todavía',
                    description:
                        'Cuando aceptes o confirmes matches, aparecerán aquí.',
                  )
                else
                  ...matched.take(20).map((review) => Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _LineMatchCard(
                          match: review.match,
                          review: review,
                          onEditPackSizes:
                              review.matchedProduct == null || _isResolving
                                  ? null
                                  : () => _openPackSizeEditor(review),
                          onEditAlias:
                              review.matchedProduct == null || _isResolving
                                  ? null
                                  : () => _openAliasEditorForMatch(
                                        review,
                                        review.matchedProduct!,
                                      ),
                          onEditProductCompat:
                              review.matchedProduct == null || _isResolving
                                  ? null
                                  : () => _openProductCompatEditor(
                                        review.matchedProduct!,
                                      ),
                          onUndo: _isResolving
                              ? null
                              : () => _reopenMatch(review.match),
                        ),
                      )),
                const SizedBox(height: 20),
                _SectionHeader(
                  title: 'Unmatched',
                  subtitle:
                      '${unresolvedQueue.length} en cola · $queueWithCandidates con sugerencia · $queueBlocked bloqueadas por guardrail.',
                ),
                const SizedBox(height: 12),
                if (unresolved.isEmpty)
                  const _EmptyPanel(
                    title: 'No hay pendientes',
                    description:
                        'Todas las líneas listadas actualmente ya tienen algún estado de resolución.',
                  )
                else
                  ...unresolvedQueue
                      .take(40)
                      .toList()
                      .asMap()
                      .entries
                      .map((entry) {
                    final index = entry.key;
                    final review = entry.value;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _LineMatchCard(
                        match: review.match,
                        review: review,
                        queuePosition: index + 1,
                        onResolve: _isResolving
                            ? null
                            : () => _openResolveDialog(review),
                        onAcceptSuggested:
                            _isResolving || review.bestCandidate == null
                                ? null
                                : () => _acceptSuggestion(review),
                        onIgnore: _isResolving
                            ? null
                            : () => _ignoreMatch(review.match),
                        onAcceptCandidate: _isResolving
                            ? null
                            : (candidate) =>
                                _acceptCandidate(review, candidate),
                        onEditCandidateAlias: _isResolving
                            ? null
                            : (candidate) => _openAliasEditorForMatch(
                                  review,
                                  candidate.product,
                                ),
                        onEditCandidateCompat: _isResolving
                            ? null
                            : (candidate) => _openProductCompatEditor(
                                  candidate.product,
                                ),
                        usedProductIds: usedProductIds,
                        productsWithAliases: productsWithAliases,
                      ),
                    );
                  }),
              ],
            ],
          ],
        ),
      ),
    );
  }

  int _compareQueueReviews(
    DocumentLineMatchReview left,
    DocumentLineMatchReview right,
  ) {
    final leftHasCandidates = left.candidates.isNotEmpty;
    final rightHasCandidates = right.candidates.isNotEmpty;
    if (leftHasCandidates != rightHasCandidates) {
      return leftHasCandidates ? -1 : 1;
    }
    final scoreCompare = (right.bestCandidate?.score ?? -1)
        .compareTo(left.bestCandidate?.score ?? -1);
    if (scoreCompare != 0) return scoreCompare;
    return left.match.lineIndex.compareTo(right.match.lineIndex);
  }

  Future<void> _refreshMatching({required bool onlyUnresolved}) async {
    setState(() {
      _isRefreshingMatches = true;
      _errorMessage = null;
      _statusMessage = null;
    });
    try {
      final result = await _service.refreshLineMatching(
        limit: 500,
        onlyUnresolved: onlyUnresolved,
      );
      if (!mounted) return;
      setState(() {
        _statusMessage =
            'Re-run: ${result['matched'] ?? 0} matched, ${result['unmatched'] ?? 0} pendientes.';
      });
      await _load(keepStatus: true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'No se pudo re-run matching: $error';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isRefreshingMatches = false;
        });
      }
    }
  }

  Future<void> _openAliasEditorForMatch(
    DocumentLineMatchReview review,
    DocumentProductCandidate product,
  ) async {
    DocumentIngestion? ingestion;
    try {
      ingestion = await _service.getIngestionById(review.match.ingestionId);
    } catch (_) {
      ingestion = null;
    }
    if (!mounted) return;
    final changed = await showDialog<bool>(
      context: context,
      builder: (context) => _MappingAliasEditorDialog(
        service: _service,
        product: product,
        suppliers: _suppliers,
        sourceMatch: review.match,
        initialAlias: review.match.rawDescription,
        initialSupplierId: ingestion?.supplierId,
        initialSupplierName: ingestion?.displaySupplierName,
        initialMethod: ingestion?.sourceType.name,
      ),
    );
    if (changed == true) await _load();
  }

  Future<void> _openProductCompatEditor(
      DocumentProductCandidate product) async {
    final changed = await showDialog<bool>(
      context: context,
      builder: (context) => _MappingProductCompatDialog(
        service: _service,
        product: product,
      ),
    );
    if (changed == true) await _load();
  }

  Future<void> _openResolveDialog(DocumentLineMatchReview review) async {
    final resolved = await showDialog<bool>(
      context: context,
      builder: (context) => _ProductResolveDialog(
        service: _service,
        review: review,
      ),
    );
    if (resolved == true) await _load();
  }

  Future<void> _acceptSuggestion(DocumentLineMatchReview review) async {
    final candidate = review.bestCandidate;
    if (candidate == null) return;
    await _acceptCandidate(review, candidate,
        notes: 'Aceptado desde sugerencia OCR');
  }

  Future<void> _acceptCandidate(
    DocumentLineMatchReview review,
    DocumentMatchCandidate candidate, {
    String? notes,
  }) async {
    setState(() {
      _isResolving = true;
      _errorMessage = null;
    });
    try {
      await _service.resolveLineMatch(
        matchId: review.match.id,
        product: candidate.product,
        score: candidate.score,
        notes: notes ?? 'Aceptado desde matching',
      );
      await _load();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'No se pudo aceptar sugerencia: $error';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isResolving = false;
        });
      }
    }
  }

  Future<void> _reopenMatch(DocumentLineMatch match) async {
    setState(() {
      _isResolving = true;
      _errorMessage = null;
    });
    try {
      await _service.reopenLineMatch(match.id);
      await _load();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'No se pudo deshacer match: $error';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isResolving = false;
        });
      }
    }
  }

  Future<void> _openPackSizeEditor(DocumentLineMatchReview review) async {
    final product = review.matchedProduct;
    if (product == null) return;
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => _MatchPackSizeDialog(
        service: _service,
        review: review,
        product: product,
      ),
    );
    if (saved == true) await _load();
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

  Future<void> _saveMatchingConfig() async {
    setState(() {
      _isSavingConfig = true;
      _errorMessage = null;
    });
    try {
      await _service.saveMatchingConfig(_matchingConfig);
      await _load();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'No se pudo guardar reglas: $error';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isSavingConfig = false;
        });
      }
    }
  }
}

class _MatchingConfigCard extends StatelessWidget {
  const _MatchingConfigCard({
    required this.config,
    required this.isSaving,
    required this.onConfigChanged,
    required this.onSave,
  });

  final DocumentMatchingConfig config;
  final bool isSaving;
  final ValueChanged<DocumentMatchingConfig> onConfigChanged;
  final VoidCallback onSave;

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
              'Reglas matching',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            const SizedBox(height: 8),
            Text(
              'Paridad Test-2: umbrales, guardrails y fuentes de candidatos.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                SizedBox(
                  width: 220,
                  child: TextFormField(
                    initialValue: config.autoMatchThreshold.toStringAsFixed(2),
                    decoration: const InputDecoration(
                      labelText: 'Auto match threshold',
                      border: OutlineInputBorder(),
                    ),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    onChanged: (value) => onConfigChanged(
                      config.copyWith(
                        autoMatchThreshold:
                            double.tryParse(value) ?? config.autoMatchThreshold,
                      ),
                    ),
                  ),
                ),
                SizedBox(
                  width: 220,
                  child: TextFormField(
                    initialValue: config.reviewThreshold.toStringAsFixed(2),
                    decoration: const InputDecoration(
                      labelText: 'Review threshold',
                      border: OutlineInputBorder(),
                    ),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    onChanged: (value) => onConfigChanged(
                      config.copyWith(
                        reviewThreshold:
                            double.tryParse(value) ?? config.reviewThreshold,
                      ),
                    ),
                  ),
                ),
                SizedBox(
                  width: 220,
                  child: TextFormField(
                    initialValue: config.minGapToSecondBest.toStringAsFixed(2),
                    decoration: const InputDecoration(
                      labelText: 'Gap to second best',
                      border: OutlineInputBorder(),
                    ),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    onChanged: (value) => onConfigChanged(
                      config.copyWith(
                        minGapToSecondBest:
                            double.tryParse(value) ?? config.minGapToSecondBest,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 16,
              runSpacing: 8,
              children: [
                FilterChip(
                  label: const Text('Nombre producto'),
                  selected: config.includeProductName,
                  onSelected: (value) => onConfigChanged(
                      config.copyWith(includeProductName: value)),
                ),
                FilterChip(
                  label: const Text('Alias vendor'),
                  selected: config.includeVendorAliases,
                  onSelected: (value) => onConfigChanged(
                    config.copyWith(includeVendorAliases: value),
                  ),
                ),
                FilterChip(
                  label: const Text('Bloquear conflicto numerico'),
                  selected: config.blockAutoIfNumericConflict,
                  onSelected: (value) => onConfigChanged(
                    config.copyWith(blockAutoIfNumericConflict: value),
                  ),
                ),
                FilterChip(
                  label: const Text('Bloquear conflicto unidad'),
                  selected: config.blockAutoIfUnitConflict,
                  onSelected: (value) => onConfigChanged(
                    config.copyWith(blockAutoIfUnitConflict: value),
                  ),
                ),
                FilterChip(
                  label: const Text('Aprender alias manual'),
                  selected: config.autoSaveAliasOnManualConfirm,
                  onSelected: (value) => onConfigChanged(
                    config.copyWith(autoSaveAliasOnManualConfirm: value),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                onPressed: isSaving ? null : onSave,
                icon: const Icon(Icons.save_outlined),
                label: Text(isSaving ? 'Guardando...' : 'Guardar reglas'),
              ),
            ),
          ],
        ),
      ),
    );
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
    required this.status,
    required this.statusTone,
    required this.detail,
  });

  final String title;
  final String description;
  final String route;
  final String originRoute;
  final IconData icon;
  final String status;
  final _ModuleStatusTone statusTone;
  final String detail;
}

enum _ModuleStatusTone { ready, pending, warning }

class _WorkspaceModuleCard extends StatelessWidget {
  const _WorkspaceModuleCard({required this.data});

  final _WorkspaceModuleCardData data;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statusColor = switch (data.statusTone) {
      _ModuleStatusTone.ready => Colors.green,
      _ModuleStatusTone.warning => Colors.orange,
      _ModuleStatusTone.pending => theme.colorScheme.onSurfaceVariant,
    };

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
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            data.title,
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        _StatusPill(
                          label: data.status,
                          color: statusColor,
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      data.description,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _TagChip(label: data.detail),
                        _TagChip(label: 'Origen Test-2: ${data.originRoute}'),
                      ],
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

class _StatusPill extends StatelessWidget {
  const _StatusPill({
    required this.label,
    required this.color,
  });

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
            ),
      ),
    );
  }
}

class _ReadinessPanel extends StatelessWidget {
  const _ReadinessPanel({
    required this.readiness,
    required this.summary,
    required this.suggestedRoute,
    required this.suggestedLabel,
    required this.isChecking,
    required this.onRunCheck,
  });

  final int readiness;
  final DocumentIntelligenceWorkspaceSummary summary;
  final String suggestedRoute;
  final String suggestedLabel;
  final bool isChecking;
  final VoidCallback onRunCheck;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final checks = <_ReadinessCheck>[
      _ReadinessCheck(
        label: 'ERP source',
        ready: summary.productCount > 0,
        detail: '${summary.productCount} productos',
      ),
      _ReadinessCheck(
        label: 'ERP output',
        ready: summary.productCount > 0,
        detail: 'columnas destino',
      ),
      _ReadinessCheck(
        label: 'Vendor',
        ready: summary.supplierCount > 0,
        detail: '${summary.supplierCount} proveedores',
      ),
      _ReadinessCheck(
        label: 'Extraction Config',
        ready: summary.configCount > 0,
        detail: '${summary.configCount} configs',
      ),
      _ReadinessCheck(
        label: 'Read & Transform',
        ready: summary.ingestionCount > 0,
        detail: '${summary.ingestionCount} ingestas',
      ),
    ];

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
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
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Setup Readiness',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Paridad Test-2 con fuente ERP integrada.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                '$readiness%',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          LinearProgressIndicator(value: readiness / 100),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: checks
                .map(
                  (check) => _ReadinessChip(check: check),
                )
                .toList(growable: false),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              FilledButton.icon(
                onPressed: () => context.go(suggestedRoute),
                icon: const Icon(Icons.arrow_forward),
                label: Text(suggestedLabel),
              ),
              OutlinedButton.icon(
                onPressed: isChecking ? null : onRunCheck,
                icon: isChecking
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.health_and_safety_outlined),
                label: Text(isChecking ? 'Probando...' : 'Probar pipeline'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ReadinessCheckDialog extends StatelessWidget {
  const _ReadinessCheckDialog({required this.checks});

  final List<DocumentIntelligenceReadinessCheck> checks;

  @override
  Widget build(BuildContext context) {
    final failed = checks.where((check) => !check.ok).toList(growable: false);
    return AlertDialog(
      title: Text(
        failed.isEmpty ? 'Pipeline listo' : 'Pipeline con pendientes',
      ),
      content: SizedBox(
        width: 720,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: checks
                .map(
                  (check) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      check.ok
                          ? Icons.check_circle_outline
                          : Icons.error_outline,
                      color: check.ok ? Colors.green : Colors.red,
                    ),
                    title: Text(check.label),
                    subtitle: Text(check.detail),
                  ),
                )
                .toList(growable: false),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cerrar'),
        ),
      ],
    );
  }
}

class _ReadinessCheck {
  const _ReadinessCheck({
    required this.label,
    required this.ready,
    required this.detail,
  });

  final String label;
  final bool ready;
  final String detail;
}

class _ReadinessChip extends StatelessWidget {
  const _ReadinessChip({required this.check});

  final _ReadinessCheck check;

  @override
  Widget build(BuildContext context) {
    final color = check.ready ? Colors.green : Colors.orange;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            check.ready ? Icons.check_circle_outline : Icons.pending_outlined,
            size: 16,
            color: color,
          ),
          const SizedBox(width: 6),
          Text('${check.label}: ${check.detail}'),
        ],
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

class _InfoBanner extends StatelessWidget {
  const _InfoBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      color: theme.colorScheme.primaryContainer.withValues(alpha: 0.55),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Text(
          message,
          style: TextStyle(color: theme.colorScheme.onPrimaryContainer),
        ),
      ),
    );
  }
}

class _VendorProfileCard extends StatelessWidget {
  const _VendorProfileCard({
    required this.vendor,
    this.onEdit,
    this.onDelete,
  });

  final DocumentIntelligenceVendorProfile vendor;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final methods = vendor.methods.keys.toList()..sort();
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
            const Icon(Icons.storefront_outlined),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    vendor.name,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                  const SizedBox(height: 4),
                  Text(vendor.invoiceName ?? 'Sin invoiceName'),
                  const SizedBox(height: 4),
                  Text(vendor.rut ?? 'Sin RUT'),
                  const SizedBox(height: 10),
                  if (methods.isEmpty)
                    const _TagChip(label: 'Sin métodos')
                  else
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: methods
                          .map((method) => _TagChip(label: method))
                          .toList(),
                    ),
                ],
              ),
            ),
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

class _ConfigCard extends StatelessWidget {
  const _ConfigCard({
    required this.config,
    required this.supplierName,
    required this.erpName,
    this.onEdit,
    this.onDelete,
  });

  final SupplierDocumentConfig config;
  final String supplierName;
  final String erpName;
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
                    'ERP: $erpName',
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
    required this.erps,
    required this.service,
    this.config,
  });

  final List<DocumentIntelligenceSupplierOverview> suppliers;
  final List<DocumentIntelligenceErpProfile> erps;
  final DocumentIntelligenceService service;
  final SupplierDocumentConfig? config;

  @override
  State<_ConfigEditorDialog> createState() => _ConfigEditorDialogState();
}

class _ConfigEditorDialogState extends State<_ConfigEditorDialog> {
  static const List<String> _canonicalErpColumns = [
    'SKU',
    'Nombre Interno',
    'Cantidad',
    'Costo Unitario',
  ];
  static const List<String> _coreMappingColumns = [
    'sku',
    'name',
    'vendorName',
    'vendorSupplier',
    'vendorPackSize',
    'vendorUoM',
    'vendorMethod',
  ];

  late final TextEditingController _nameController;
  late final TextEditingController _postPromptController;
  late final TextEditingController _columnConfigController;
  late final TextEditingController _newFilterValueController;

  String? _supplierId;
  String? _erpId;
  SupplierDocumentMethod _method = SupplierDocumentMethod.image;
  bool _isActive = true;
  bool _showTable = true;
  bool _isSaving = false;
  String? _error;
  String _matchingSelection = '';
  String _uomSelection = '';
  String _thousandsSeparator = '.';
  String _decimalSeparator = ',';
  String _newFilterColumn = '';
  String _newFilterCondition = 'equals';
  List<DocumentTemplateField> _fields = const <DocumentTemplateField>[];
  List<DocumentRowFilter> _rowFilters = const <DocumentRowFilter>[];
  List<DocumentExtractionVariable> _variables =
      const <DocumentExtractionVariable>[];
  List<DocumentColumnMapping> _columnMappings = const <DocumentColumnMapping>[];
  List<String> _totalValueColumns = const <String>[];
  DocumentIntelligenceVendorProfile? _vendorProfile;

  @override
  void initState() {
    super.initState();
    final config = widget.config;
    final template = config == null
        ? const DocumentTemplateConfig()
        : DocumentTemplateConfig.fromJson(config.configJson);

    _supplierId = config?.supplierId ??
        (widget.suppliers.isNotEmpty ? widget.suppliers.first.id : null);
    _erpId =
        config?.erpId ?? (widget.erps.isNotEmpty ? widget.erps.first.id : null);
    _method = config?.method ?? SupplierDocumentMethod.image;
    _isActive = config?.isActive ?? true;
    _showTable = template.showTable;
    _nameController = TextEditingController(text: template.name);
    _postPromptController = TextEditingController(text: template.postPrompt);
    _columnConfigController = TextEditingController(
      text: const JsonEncoder.withIndent(
        '  ',
      ).convert(template.columnConfig.toJson()),
    );
    _newFilterValueController = TextEditingController();
    _fields = List<DocumentTemplateField>.from(template.fields);
    _rowFilters = List<DocumentRowFilter>.from(template.rowFilters);
    _variables = List<DocumentExtractionVariable>.from(template.variables);
    _columnMappings = List<DocumentColumnMapping>.from(template.columnMappings);
    _totalValueColumns = List<String>.from(template.totalValueColumns);
    _matchingSelection = _sourceRefToSelection(template.matchingSource);
    _uomSelection = _sourceRefToSelection(template.uomSource);
    _thousandsSeparator = template.thousandsSeparator;
    _decimalSeparator = template.decimalSeparator;
    _loadVendorProfile();
    _syncMappingsToErp();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _postPromptController.dispose();
    _columnConfigController.dispose();
    _newFilterValueController.dispose();
    super.dispose();
  }

  List<String> get _invoiceColumns {
    final methodColumns = _vendorProfile?.methods[_method.name]?.outputColumns;
    return methodColumns ?? const <String>[];
  }

  List<DocumentExtractionVariable> get _availableExtractedVariables =>
      _variables
          .where((variable) => variable.category != 'custom_numeric')
          .toList(growable: false);

  List<String> get _mappingColumns {
    final columns = <String>{..._coreMappingColumns};
    try {
      final decoded = jsonDecode(_columnConfigController.text.trim());
      if (decoded is! Map) return columns.toList(growable: false);
      final config = DocumentColumnConfig.fromJson(
        Map<String, dynamic>.from(decoded),
      );
      columns.addAll(config.columns
          .where((column) => column.selected)
          .map((column) =>
              column.newName.isEmpty ? column.originalName : column.newName)
          .where((column) => column.trim().isNotEmpty));
    } catch (_) {}
    columns.addAll(_columnMappings
        .map((mapping) => mapping.mappingColumn)
        .whereType<String>()
        .where((column) => column.trim().isNotEmpty));
    return columns.toList(growable: false);
  }

  Future<void> _loadVendorProfile() async {
    final supplierId = _supplierId;
    if (supplierId == null || supplierId.isEmpty) {
      if (mounted) {
        setState(() {
          _vendorProfile = null;
        });
      }
      return;
    }

    try {
      final vendor = await widget.service.getVendorProfile(supplierId);
      if (!mounted) return;
      setState(() {
        _vendorProfile = vendor;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _vendorProfile = null;
      });
    }
  }

  void _syncMappingsToErp() {
    final byColumn = {
      for (final mapping in _columnMappings) mapping.erpColumn: mapping,
    };
    _columnMappings = _canonicalErpColumns
        .map(
          (column) => byColumn[column] ?? _defaultCanonicalMapping(column),
        )
        .toList(growable: false);
    _totalValueColumns = _totalValueColumns
        .where((column) => _canonicalErpColumns.contains(column))
        .toList(growable: false);
  }

  DocumentColumnMapping _defaultCanonicalMapping(String column) {
    if (column == 'SKU') {
      return DocumentColumnMapping(
        erpColumn: column,
        type: 'mapping',
        mappingColumn: 'sku',
      );
    }
    if (column == 'Nombre Interno') {
      return DocumentColumnMapping(
        erpColumn: column,
        type: 'mapping',
        mappingColumn: 'name',
      );
    }
    return DocumentColumnMapping(
      erpColumn: column,
      type: 'blank',
    );
  }

  String _sourceRefToSelection(DocumentTemplateSourceRef ref) {
    if (ref.variable != null && ref.variable!.trim().isNotEmpty) {
      return 'var:${ref.variable!}';
    }
    if (ref.invoiceColumn != null && ref.invoiceColumn!.trim().isNotEmpty) {
      return 'col:${ref.invoiceColumn!}';
    }
    return '';
  }

  DocumentTemplateSourceRef _selectionToSourceRef(String value) {
    if (value.startsWith('var:')) {
      return DocumentTemplateSourceRef(variable: value.substring(4));
    }
    if (value.startsWith('col:')) {
      return DocumentTemplateSourceRef(invoiceColumn: value.substring(4));
    }
    final trimmed = value.trim();
    if (trimmed.isEmpty) return const DocumentTemplateSourceRef();
    return DocumentTemplateSourceRef(invoiceColumn: trimmed);
  }

  Future<void> _save() async {
    final supplierId = _supplierId;
    if (supplierId == null || supplierId.isEmpty) {
      setState(() => _error = 'Elige un proveedor.');
      return;
    }
    final erpId = _erpId;

    setState(() {
      _isSaving = true;
      _error = null;
    });

    try {
      final template = DocumentTemplateConfig(
        name: _nameController.text.trim(),
        fields: _fields,
        showTable: _showTable,
        postPrompt: _postPromptController.text.trim(),
        columnConfig: DocumentColumnConfig.fromJson(
          _parseJsonMap(_columnConfigController.text),
        ),
        rowFilters: _rowFilters,
        matchingSource: _selectionToSourceRef(_matchingSelection),
        uomSource: _selectionToSourceRef(_uomSelection),
        thousandsSeparator: _thousandsSeparator,
        decimalSeparator: _decimalSeparator,
        variables: _variables,
        columnMappings: _columnMappings,
        totalValueColumns: _totalValueColumns,
      );

      await widget.service.saveSupplierConfig(
        id: widget.config?.id,
        supplierId: supplierId,
        erpId: erpId?.isEmpty == true ? null : erpId,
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

  Map<String, dynamic> _parseJsonMap(String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) return const <String, dynamic>{};
    final decoded = jsonDecode(trimmed);
    if (decoded is! Map) {
      throw const FormatException('Se esperaba un objeto JSON.');
    }
    return Map<String, dynamic>.from(decoded);
  }

  Future<void> _openVariableDialog({
    DocumentExtractionVariable? variable,
    int? index,
  }) async {
    final saved = await showDialog<DocumentExtractionVariable>(
      context: context,
      builder: (context) => _VariableEditorDialog(
        variable: variable,
        invoiceColumns: _invoiceColumns,
      ),
    );
    if (saved == null) return;
    setState(() {
      final next = List<DocumentExtractionVariable>.from(_variables);
      if (index != null && index >= 0 && index < next.length) {
        next[index] = saved;
      } else {
        next.add(saved);
      }
      _variables = next;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return AlertDialog(
      title:
          Text(widget.config == null ? 'Crear plantilla' : 'Editar plantilla'),
      content: SizedBox(
        width: 1040,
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
                      onChanged: (value) {
                        setState(() {
                          _supplierId = value;
                          _matchingSelection = '';
                          _uomSelection = '';
                        });
                        _loadVendorProfile();
                      },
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
                      onChanged: (value) {
                        setState(() {
                          if (value != null) _method = value;
                          _matchingSelection = '';
                          _uomSelection = '';
                        });
                        _loadVendorProfile();
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _erpId,
                decoration: const InputDecoration(
                  labelText: 'ERP',
                  border: OutlineInputBorder(),
                ),
                items: widget.erps
                    .map(
                      (erp) => DropdownMenuItem(
                        value: erp.id,
                        child: Text(erp.name),
                      ),
                    )
                    .toList(growable: false),
                onChanged: (value) => setState(() {
                  _erpId = value;
                  _syncMappingsToErp();
                }),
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
              if (_invoiceColumns.isEmpty) ...[
                const SizedBox(height: 12),
                _ErrorBanner(
                  message:
                      'Este vendor no tiene outputColumns para ${_method.name.toUpperCase()}. Configúralo primero en Vendor.',
                ),
              ],
              const SizedBox(height: 12),
              _ConfigSectionCard(
                title: 'Campos Header',
                subtitle: 'Igual que Test-2: key + etiqueta para el header.',
                child: Column(
                  children: [
                    ..._fields.asMap().entries.map((entry) {
                      final index = entry.key;
                      final field = entry.value;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Row(
                          children: [
                            Expanded(
                              child: TextFormField(
                                key: ValueKey('field-key-$index-${field.key}'),
                                initialValue: field.key,
                                decoration: const InputDecoration(
                                  labelText: 'Key',
                                  border: OutlineInputBorder(),
                                ),
                                onChanged: (value) => setState(() {
                                  _fields[index] = DocumentTemplateField(
                                    key: value,
                                    label: _fields[index].label,
                                  );
                                }),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: TextFormField(
                                key: ValueKey(
                                    'field-label-$index-${field.label}'),
                                initialValue: field.label,
                                decoration: const InputDecoration(
                                  labelText: 'Etiqueta',
                                  border: OutlineInputBorder(),
                                ),
                                onChanged: (value) => setState(() {
                                  _fields[index] = DocumentTemplateField(
                                    key: _fields[index].key,
                                    label: value,
                                  );
                                }),
                              ),
                            ),
                            IconButton(
                              onPressed: () => setState(() {
                                _fields = _fields
                                    .where((item) => item != field)
                                    .toList(growable: false);
                              }),
                              icon: const Icon(Icons.delete_outline),
                            ),
                          ],
                        ),
                      );
                    }),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton.icon(
                        onPressed: () => setState(() {
                          _fields = [
                            ..._fields,
                            const DocumentTemplateField(
                              key: '',
                              label: '',
                            ),
                          ];
                        }),
                        icon: const Icon(Icons.add),
                        label: const Text('Agregar campo'),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              _ConfigSectionCard(
                title: 'Matching',
                subtitle:
                    'Escoge la columna o variable que se compara contra productos.',
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: _matchingSelection.isEmpty
                                ? null
                                : _matchingSelection,
                            decoration: const InputDecoration(
                              labelText: 'Matching Column',
                              border: OutlineInputBorder(),
                            ),
                            items: [
                              const DropdownMenuItem(
                                value: '',
                                child: Text('Sin definir'),
                              ),
                              ..._invoiceColumns.map(
                                (column) => DropdownMenuItem(
                                  value: 'col:$column',
                                  child: Text(column),
                                ),
                              ),
                              ..._availableExtractedVariables.map(
                                (variable) => DropdownMenuItem(
                                  value: 'var:${variable.name}',
                                  child: Text('Variable: ${variable.name}'),
                                ),
                              ),
                            ],
                            onChanged: (value) => setState(() {
                              _matchingSelection = value ?? '';
                            }),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue:
                                _uomSelection.isEmpty ? null : _uomSelection,
                            decoration: const InputDecoration(
                              labelText: 'UOM Column',
                              border: OutlineInputBorder(),
                            ),
                            items: [
                              const DropdownMenuItem(
                                value: '',
                                child: Text('Sin definir'),
                              ),
                              ..._invoiceColumns.map(
                                (column) => DropdownMenuItem(
                                  value: 'col:$column',
                                  child: Text(column),
                                ),
                              ),
                              ..._availableExtractedVariables.map(
                                (variable) => DropdownMenuItem(
                                  value: 'var:${variable.name}',
                                  child: Text('Variable: ${variable.name}'),
                                ),
                              ),
                            ],
                            onChanged: (value) => setState(() {
                              _uomSelection = value ?? '';
                            }),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            initialValue: _thousandsSeparator,
                            decoration: const InputDecoration(
                              labelText: 'Separador miles',
                              border: OutlineInputBorder(),
                            ),
                            onChanged: (value) => _thousandsSeparator = value,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextFormField(
                            initialValue: _decimalSeparator,
                            decoration: const InputDecoration(
                              labelText: 'Separador decimal',
                              border: OutlineInputBorder(),
                            ),
                            onChanged: (value) => _decimalSeparator = value,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              _ConfigSectionCard(
                title: 'Variables',
                subtitle:
                    'Variables IA, regex, value map, formula o numéricas fijas.',
                trailing: FilledButton.icon(
                  onPressed: () => _openVariableDialog(),
                  icon: const Icon(Icons.add),
                  label: const Text('Agregar'),
                ),
                child: Column(
                  children: _variables.isEmpty
                      ? const [
                          _EmptyPanel(
                            title: 'Sin variables',
                            description:
                                'Agrega variables para acercarte al flujo de extracción de Test-2.',
                          ),
                        ]
                      : _variables.asMap().entries.map((entry) {
                          final index = entry.key;
                          final variable = entry.value;
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: ListTile(
                              tileColor: theme
                                  .colorScheme.surfaceContainerHighest
                                  .withValues(alpha: 0.35),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              title: Text(variable.name),
                              subtitle: Text(
                                [
                                  variable.category,
                                  variable.method,
                                  variable.type,
                                  if (variable.sourceColumn?.isNotEmpty == true)
                                    'from ${variable.sourceColumn}',
                                ].join(' · '),
                              ),
                              trailing: Wrap(
                                spacing: 8,
                                children: [
                                  IconButton(
                                    onPressed: () => _openVariableDialog(
                                      variable: variable,
                                      index: index,
                                    ),
                                    icon: const Icon(Icons.edit_outlined),
                                  ),
                                  IconButton(
                                    onPressed: () => setState(() {
                                      _variables = _variables
                                          .where((item) => item != variable)
                                          .toList(growable: false);
                                    }),
                                    icon: const Icon(Icons.delete_outline),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }).toList(growable: false),
                ),
              ),
              const SizedBox(height: 12),
              _ConfigSectionCard(
                title: 'Column Mappings',
                subtitle:
                    'Mapeo ERP igual a Test-2: invoice, mapping, variable, formula o blank.',
                child: Column(
                  children: _columnMappings.isEmpty
                      ? const [
                          _EmptyPanel(
                            title: 'Sin columnas ERP',
                            description:
                                'Crea o elige un ERP para editar sus columnas de salida.',
                          ),
                        ]
                      : _columnMappings.asMap().entries.map((entry) {
                          final index = entry.key;
                          final mapping = entry.value;
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Column(
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      flex: 2,
                                      child: Text(
                                        mapping.erpColumn,
                                        style: theme.textTheme.titleSmall
                                            ?.copyWith(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    Expanded(
                                      flex: 2,
                                      child: DropdownButtonFormField<String>(
                                        initialValue: mapping.type,
                                        decoration: const InputDecoration(
                                          labelText: 'Tipo',
                                          border: OutlineInputBorder(),
                                        ),
                                        items: const [
                                          DropdownMenuItem(
                                            value: 'blank',
                                            child: Text('Blank'),
                                          ),
                                          DropdownMenuItem(
                                            value: 'invoice',
                                            child: Text('Invoice'),
                                          ),
                                          DropdownMenuItem(
                                            value: 'mapping',
                                            child: Text('Mapping'),
                                          ),
                                          DropdownMenuItem(
                                            value: 'variable',
                                            child: Text('Variable'),
                                          ),
                                          DropdownMenuItem(
                                            value: 'formula',
                                            child: Text('Formula'),
                                          ),
                                        ],
                                        onChanged: (value) => setState(() {
                                          _columnMappings[index] =
                                              DocumentColumnMapping(
                                            erpColumn: mapping.erpColumn,
                                            type: value ?? 'blank',
                                            invoiceColumn:
                                                mapping.invoiceColumn,
                                            mappingColumn:
                                                mapping.mappingColumn,
                                            variableName: mapping.variableName,
                                            formula: mapping.formula,
                                            decimals: mapping.decimals,
                                          );
                                        }),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    SizedBox(
                                      width: 110,
                                      child: TextFormField(
                                        initialValue:
                                            mapping.decimals?.toString() ?? '',
                                        decoration: const InputDecoration(
                                          labelText: 'Decimals',
                                          border: OutlineInputBorder(),
                                        ),
                                        keyboardType: TextInputType.number,
                                        onChanged: (value) => setState(() {
                                          _columnMappings[index] =
                                              DocumentColumnMapping(
                                            erpColumn: mapping.erpColumn,
                                            type: mapping.type,
                                            invoiceColumn:
                                                mapping.invoiceColumn,
                                            mappingColumn:
                                                mapping.mappingColumn,
                                            variableName: mapping.variableName,
                                            formula: mapping.formula,
                                            decimals:
                                                int.tryParse(value.trim()),
                                          );
                                        }),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                if (mapping.type == 'invoice')
                                  DropdownButtonFormField<String>(
                                    initialValue: mapping.invoiceColumn,
                                    decoration: const InputDecoration(
                                      labelText: 'Invoice Column',
                                      border: OutlineInputBorder(),
                                    ),
                                    items: _invoiceColumns
                                        .map(
                                          (column) => DropdownMenuItem(
                                            value: column,
                                            child: Text(column),
                                          ),
                                        )
                                        .toList(growable: false),
                                    onChanged: (value) => setState(() {
                                      _columnMappings[index] =
                                          DocumentColumnMapping(
                                        erpColumn: mapping.erpColumn,
                                        type: mapping.type,
                                        invoiceColumn: value,
                                        mappingColumn: mapping.mappingColumn,
                                        variableName: mapping.variableName,
                                        formula: mapping.formula,
                                        decimals: mapping.decimals,
                                      );
                                    }),
                                  ),
                                if (mapping.type == 'mapping')
                                  DropdownButtonFormField<String>(
                                    initialValue: mapping.mappingColumn,
                                    decoration: const InputDecoration(
                                      labelText: 'Mapping Column',
                                      border: OutlineInputBorder(),
                                    ),
                                    items: _mappingColumns
                                        .map(
                                          (column) => DropdownMenuItem(
                                            value: column,
                                            child: Text(column),
                                          ),
                                        )
                                        .toList(growable: false),
                                    onChanged: (value) => setState(() {
                                      _columnMappings[index] =
                                          DocumentColumnMapping(
                                        erpColumn: mapping.erpColumn,
                                        type: mapping.type,
                                        invoiceColumn: mapping.invoiceColumn,
                                        mappingColumn: value,
                                        variableName: mapping.variableName,
                                        formula: mapping.formula,
                                        decimals: mapping.decimals,
                                      );
                                    }),
                                  ),
                                if (mapping.type == 'variable')
                                  DropdownButtonFormField<String>(
                                    initialValue: mapping.variableName,
                                    decoration: const InputDecoration(
                                      labelText: 'Variable',
                                      border: OutlineInputBorder(),
                                    ),
                                    items: _variables
                                        .map(
                                          (variable) => DropdownMenuItem(
                                            value: variable.name,
                                            child: Text(variable.name),
                                          ),
                                        )
                                        .toList(growable: false),
                                    onChanged: (value) => setState(() {
                                      _columnMappings[index] =
                                          DocumentColumnMapping(
                                        erpColumn: mapping.erpColumn,
                                        type: mapping.type,
                                        invoiceColumn: mapping.invoiceColumn,
                                        mappingColumn: mapping.mappingColumn,
                                        variableName: value,
                                        formula: mapping.formula,
                                        decimals: mapping.decimals,
                                      );
                                    }),
                                  ),
                                if (mapping.type == 'formula')
                                  TextFormField(
                                    initialValue: mapping.formula ?? '',
                                    decoration: const InputDecoration(
                                      labelText: 'Formula',
                                      border: OutlineInputBorder(),
                                    ),
                                    onChanged: (value) => setState(() {
                                      _columnMappings[index] =
                                          DocumentColumnMapping(
                                        erpColumn: mapping.erpColumn,
                                        type: mapping.type,
                                        invoiceColumn: mapping.invoiceColumn,
                                        mappingColumn: mapping.mappingColumn,
                                        variableName: mapping.variableName,
                                        formula: value,
                                        decimals: mapping.decimals,
                                      );
                                    }),
                                  ),
                              ],
                            ),
                          );
                        }).toList(growable: false),
                ),
              ),
              const SizedBox(height: 12),
              _ConfigSectionCard(
                title: 'Row Filters',
                subtitle: 'Filtros de filas igual al flujo Test-2.',
                child: Column(
                  children: [
                    ..._rowFilters.asMap().entries.map((entry) {
                      final index = entry.key;
                      final filter = entry.value;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Row(
                          children: [
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                initialValue: filter.column,
                                decoration: const InputDecoration(
                                  labelText: 'Columna',
                                  border: OutlineInputBorder(),
                                ),
                                items: _invoiceColumns
                                    .map(
                                      (column) => DropdownMenuItem(
                                        value: column,
                                        child: Text(column),
                                      ),
                                    )
                                    .toList(growable: false),
                                onChanged: (value) => setState(() {
                                  _rowFilters[index] = DocumentRowFilter(
                                    column: value ?? '',
                                    condition: filter.condition,
                                    value: filter.value,
                                  );
                                }),
                              ),
                            ),
                            const SizedBox(width: 12),
                            SizedBox(
                              width: 140,
                              child: DropdownButtonFormField<String>(
                                initialValue: filter.condition,
                                decoration: const InputDecoration(
                                  labelText: 'Condición',
                                  border: OutlineInputBorder(),
                                ),
                                items: const [
                                  DropdownMenuItem(
                                    value: 'equals',
                                    child: Text('equals'),
                                  ),
                                  DropdownMenuItem(
                                    value: 'contains',
                                    child: Text('contains'),
                                  ),
                                ],
                                onChanged: (value) => setState(() {
                                  _rowFilters[index] = DocumentRowFilter(
                                    column: filter.column,
                                    condition: value ?? 'equals',
                                    value: filter.value,
                                  );
                                }),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: TextFormField(
                                key: ValueKey('filter-$index-${filter.value}'),
                                initialValue: filter.value,
                                decoration: const InputDecoration(
                                  labelText: 'Valor',
                                  border: OutlineInputBorder(),
                                ),
                                onChanged: (value) => setState(() {
                                  _rowFilters[index] = DocumentRowFilter(
                                    column: filter.column,
                                    condition: filter.condition,
                                    value: value,
                                  );
                                }),
                              ),
                            ),
                            IconButton(
                              onPressed: () => setState(() {
                                _rowFilters = _rowFilters
                                    .where((item) => item != filter)
                                    .toList(growable: false);
                              }),
                              icon: const Icon(Icons.delete_outline),
                            ),
                          ],
                        ),
                      );
                    }),
                    const Divider(),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: _newFilterColumn.isEmpty
                                ? null
                                : _newFilterColumn,
                            decoration: const InputDecoration(
                              labelText: 'Nueva columna',
                              border: OutlineInputBorder(),
                            ),
                            items: _invoiceColumns
                                .map(
                                  (column) => DropdownMenuItem(
                                    value: column,
                                    child: Text(column),
                                  ),
                                )
                                .toList(growable: false),
                            onChanged: (value) => setState(() {
                              _newFilterColumn = value ?? '';
                            }),
                          ),
                        ),
                        const SizedBox(width: 12),
                        SizedBox(
                          width: 140,
                          child: DropdownButtonFormField<String>(
                            initialValue: _newFilterCondition,
                            decoration: const InputDecoration(
                              labelText: 'Condición',
                              border: OutlineInputBorder(),
                            ),
                            items: const [
                              DropdownMenuItem(
                                value: 'equals',
                                child: Text('equals'),
                              ),
                              DropdownMenuItem(
                                value: 'contains',
                                child: Text('contains'),
                              ),
                            ],
                            onChanged: (value) => setState(() {
                              _newFilterCondition = value ?? 'equals';
                            }),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: _newFilterValueController,
                            decoration: const InputDecoration(
                              labelText: 'Valor',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        FilledButton(
                          onPressed: () {
                            if (_newFilterColumn.trim().isEmpty ||
                                _newFilterValueController.text.trim().isEmpty) {
                              return;
                            }
                            setState(() {
                              _rowFilters = [
                                ..._rowFilters,
                                DocumentRowFilter(
                                  column: _newFilterColumn,
                                  condition: _newFilterCondition,
                                  value: _newFilterValueController.text.trim(),
                                ),
                              ];
                              _newFilterValueController.clear();
                            });
                          },
                          child: const Text('Agregar'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              _ConfigSectionCard(
                title: 'Total Value Columns',
                subtitle:
                    'Marca columnas ERP que representan totales calculados.',
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _columnMappings
                      .map((mapping) => FilterChip(
                            label: Text(mapping.erpColumn),
                            selected:
                                _totalValueColumns.contains(mapping.erpColumn),
                            onSelected: (selected) => setState(() {
                              if (selected) {
                                _totalValueColumns = [
                                  ..._totalValueColumns,
                                  mapping.erpColumn,
                                ];
                              } else {
                                _totalValueColumns = _totalValueColumns
                                    .where((item) => item != mapping.erpColumn)
                                    .toList(growable: false);
                              }
                            }),
                          ))
                      .toList(growable: false),
                ),
              ),
              const SizedBox(height: 12),
              _ConfigSectionCard(
                title: 'Advanced',
                subtitle:
                    'Solo deja JSON donde todavía hace falta: column_config y post prompt.',
                child: Column(
                  children: [
                    TextField(
                      controller: _postPromptController,
                      minLines: 2,
                      maxLines: 5,
                      decoration: const InputDecoration(
                        labelText: 'Ajuste post-extracción',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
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
                  ],
                ),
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

class _ConfigSectionCard extends StatelessWidget {
  const _ConfigSectionCard({
    required this.title,
    required this.subtitle,
    required this.child,
    this.trailing,
  });

  final String title;
  final String subtitle;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.45),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
          const SizedBox(height: 16),
          child,
        ],
      ),
    );
  }
}

class _VariableEditorDialog extends StatefulWidget {
  const _VariableEditorDialog({
    required this.invoiceColumns,
    this.variable,
  });

  final List<String> invoiceColumns;
  final DocumentExtractionVariable? variable;

  @override
  State<_VariableEditorDialog> createState() => _VariableEditorDialogState();
}

class _VariableEditorDialogState extends State<_VariableEditorDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _promptController;
  late final TextEditingController _regexController;
  late final TextEditingController _formulaController;
  late final TextEditingController _numericController;
  late final TextEditingController _fallbackPromptController;
  late final TextEditingController _fallbackRegexController;

  String _category = 'extracted';
  String _method = 'ai';
  String _type = 'text';
  String _sourceColumn = '';
  bool _active = true;
  List<DocumentVariableExample> _examples = const <DocumentVariableExample>[];
  List<DocumentValueMapRule> _valueMap = const <DocumentValueMapRule>[];
  bool _useFallback = false;
  String _fallbackMethod = 'ai';
  String _fallbackSourceColumn = '';
  List<DocumentVariableExample> _fallbackExamples =
      const <DocumentVariableExample>[];

  @override
  void initState() {
    super.initState();
    final variable = widget.variable;
    _category = variable?.category ?? 'extracted';
    _method = variable?.method ?? 'ai';
    _type = variable?.type ?? 'text';
    _sourceColumn = variable?.sourceColumn ?? '';
    _active = variable?.active ?? true;
    _examples = List<DocumentVariableExample>.from(
      variable?.examples ?? const <DocumentVariableExample>[],
    );
    _valueMap = List<DocumentValueMapRule>.from(
      variable?.valueMap ?? const <DocumentValueMapRule>[],
    );
    _useFallback = variable?.fallback != null;
    _fallbackMethod = variable?.fallback?.method ?? 'ai';
    _fallbackSourceColumn = variable?.fallback?.sourceColumn ?? '';
    _fallbackExamples = List<DocumentVariableExample>.from(
      variable?.fallback?.examples ?? const <DocumentVariableExample>[],
    );
    _nameController = TextEditingController(text: variable?.name ?? '');
    _promptController = TextEditingController(text: variable?.prompt ?? '');
    _regexController =
        TextEditingController(text: variable?.regexPattern ?? '');
    _formulaController = TextEditingController(text: variable?.formula ?? '');
    _numericController = TextEditingController(
      text: variable?.numericValue?.toString() ?? '',
    );
    _fallbackPromptController = TextEditingController(
      text: variable?.fallback?.prompt ?? '',
    );
    _fallbackRegexController = TextEditingController(
      text: variable?.fallback?.regexPattern ?? '',
    );
    if (_examples.isEmpty) {
      _examples = const <DocumentVariableExample>[
        DocumentVariableExample(),
      ];
    }
    if (_valueMap.isEmpty) {
      _valueMap = const <DocumentValueMapRule>[
        DocumentValueMapRule(),
      ];
    }
    if (_fallbackExamples.isEmpty) {
      _fallbackExamples = const <DocumentVariableExample>[
        DocumentVariableExample(),
      ];
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _promptController.dispose();
    _regexController.dispose();
    _formulaController.dispose();
    _numericController.dispose();
    _fallbackPromptController.dispose();
    _fallbackRegexController.dispose();
    super.dispose();
  }

  void _save() {
    final name = _nameController.text.trim();
    if (name.isEmpty) return;
    Navigator.of(context).pop(
      DocumentExtractionVariable(
        name: name,
        category: _category,
        method: _category == 'custom_numeric' ? 'custom_numeric' : _method,
        type: _type,
        active: _active,
        numericValue: _category == 'custom_numeric'
            ? num.tryParse(_numericController.text.trim())
            : null,
        sourceColumn: _category == 'custom_numeric'
            ? null
            : (_sourceColumn.trim().isEmpty ? null : _sourceColumn),
        regexPattern: _method == 'regex' ? _regexController.text.trim() : null,
        prompt: _method == 'ai' ? _promptController.text.trim() : null,
        formula: _method == 'formula' ? _formulaController.text.trim() : null,
        examples: _method == 'ai'
            ? _examples
                .where((example) =>
                    example.input.trim().isNotEmpty ||
                    example.output.trim().isNotEmpty)
                .toList(growable: false)
            : const <DocumentVariableExample>[],
        valueMap: _method == 'value_map'
            ? _valueMap
                .where((rule) => rule.key.trim().isNotEmpty)
                .toList(growable: false)
            : const <DocumentValueMapRule>[],
        fallback: !_useFallback
            ? null
            : DocumentVariableFallback(
                method: _fallbackMethod,
                prompt: _fallbackMethod == 'ai'
                    ? _fallbackPromptController.text.trim()
                    : null,
                regexPattern: _fallbackMethod == 'regex'
                    ? _fallbackRegexController.text.trim()
                    : null,
                sourceColumn: _fallbackSourceColumn.trim().isEmpty
                    ? null
                    : _fallbackSourceColumn,
                examples: _fallbackMethod == 'ai'
                    ? _fallbackExamples
                        .where((example) =>
                            example.input.trim().isNotEmpty ||
                            example.output.trim().isNotEmpty)
                        .toList(growable: false)
                    : const <DocumentVariableExample>[],
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
          widget.variable == null ? 'Agregar variable' : 'Editar variable'),
      content: SizedBox(
        width: 820,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _category,
                      decoration: const InputDecoration(
                        labelText: 'Category',
                        border: OutlineInputBorder(),
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'extracted',
                          child: Text('Extracted'),
                        ),
                        DropdownMenuItem(
                          value: 'custom_numeric',
                          child: Text('Custom Numeric'),
                        ),
                      ],
                      onChanged: (value) => setState(() {
                        _category = value ?? 'extracted';
                      }),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: _nameController,
                      decoration: const InputDecoration(
                        labelText: 'Variable name',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SwitchListTile(
                value: _active,
                onChanged: (value) => setState(() => _active = value),
                title: const Text('Variable activa'),
                contentPadding: EdgeInsets.zero,
              ),
              if (_category == 'custom_numeric') ...[
                TextField(
                  controller: _numericController,
                  decoration: const InputDecoration(
                    labelText: 'Numeric value',
                    border: OutlineInputBorder(),
                  ),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                ),
              ] else ...[
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _method,
                        decoration: const InputDecoration(
                          labelText: 'Method',
                          border: OutlineInputBorder(),
                        ),
                        items: const [
                          DropdownMenuItem(value: 'ai', child: Text('AI')),
                          DropdownMenuItem(
                              value: 'regex', child: Text('Regex')),
                          DropdownMenuItem(
                            value: 'value_map',
                            child: Text('Value Map'),
                          ),
                          DropdownMenuItem(
                            value: 'formula',
                            child: Text('Formula'),
                          ),
                        ],
                        onChanged: (value) => setState(() {
                          _method = value ?? 'ai';
                        }),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _type,
                        decoration: const InputDecoration(
                          labelText: 'Type',
                          border: OutlineInputBorder(),
                        ),
                        items: const [
                          DropdownMenuItem(value: 'text', child: Text('Text')),
                          DropdownMenuItem(
                            value: 'integer',
                            child: Text('Integer'),
                          ),
                          DropdownMenuItem(
                              value: 'float', child: Text('Float')),
                          DropdownMenuItem(
                            value: 'boolean',
                            child: Text('Boolean'),
                          ),
                        ],
                        onChanged: (value) => setState(() {
                          _type = value ?? 'text';
                        }),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _sourceColumn.isEmpty ? null : _sourceColumn,
                  decoration: const InputDecoration(
                    labelText: 'Invoice column',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    const DropdownMenuItem(
                      value: '',
                      child: Text('Fila completa'),
                    ),
                    ...widget.invoiceColumns.map(
                      (column) => DropdownMenuItem(
                        value: column,
                        child: Text(column),
                      ),
                    ),
                  ],
                  onChanged: (value) => setState(() {
                    _sourceColumn = value ?? '';
                  }),
                ),
                const SizedBox(height: 12),
                if (_method == 'ai')
                  TextField(
                    controller: _promptController,
                    minLines: 2,
                    maxLines: 4,
                    decoration: const InputDecoration(
                      labelText: 'Prompt',
                      border: OutlineInputBorder(),
                    ),
                  ),
                if (_method == 'regex')
                  TextField(
                    controller: _regexController,
                    decoration: const InputDecoration(
                      labelText: 'Regex',
                      border: OutlineInputBorder(),
                    ),
                  ),
                if (_method == 'formula')
                  TextField(
                    controller: _formulaController,
                    decoration: const InputDecoration(
                      labelText: 'Formula',
                      border: OutlineInputBorder(),
                    ),
                  ),
                if (_method == 'value_map')
                  Column(
                    children: _valueMap.asMap().entries.map((entry) {
                      final index = entry.key;
                      final rule = entry.value;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 130,
                              child: DropdownButtonFormField<String>(
                                initialValue: rule.matchType,
                                decoration: const InputDecoration(
                                  labelText: 'Match',
                                  border: OutlineInputBorder(),
                                ),
                                items: const [
                                  DropdownMenuItem(
                                    value: 'exact',
                                    child: Text('Exact'),
                                  ),
                                  DropdownMenuItem(
                                    value: 'contains',
                                    child: Text('Contains'),
                                  ),
                                ],
                                onChanged: (value) => setState(() {
                                  _valueMap[index] = DocumentValueMapRule(
                                    key: rule.key,
                                    value: rule.value,
                                    matchType: value ?? 'exact',
                                  );
                                }),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: TextFormField(
                                initialValue: rule.key,
                                decoration: const InputDecoration(
                                  labelText: 'Key',
                                  border: OutlineInputBorder(),
                                ),
                                onChanged: (value) => setState(() {
                                  _valueMap[index] = DocumentValueMapRule(
                                    key: value,
                                    value: rule.value,
                                    matchType: rule.matchType,
                                  );
                                }),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: TextFormField(
                                initialValue: rule.value,
                                decoration: const InputDecoration(
                                  labelText: 'Value',
                                  border: OutlineInputBorder(),
                                ),
                                onChanged: (value) => setState(() {
                                  _valueMap[index] = DocumentValueMapRule(
                                    key: rule.key,
                                    value: value,
                                    matchType: rule.matchType,
                                  );
                                }),
                              ),
                            ),
                            IconButton(
                              onPressed: () => setState(() {
                                _valueMap = _valueMap
                                    .where((item) => item != rule)
                                    .toList(growable: false);
                              }),
                              icon: const Icon(Icons.delete_outline),
                            ),
                          ],
                        ),
                      );
                    }).toList(growable: false),
                  ),
                if (_method == 'value_map')
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      onPressed: () => setState(() {
                        _valueMap = [
                          ..._valueMap,
                          const DocumentValueMapRule(),
                        ];
                      }),
                      icon: const Icon(Icons.add),
                      label: const Text('Agregar fila value map'),
                    ),
                  ),
                if (_method == 'ai') ...[
                  const SizedBox(height: 12),
                  ..._examples.asMap().entries.map((entry) {
                    final index = entry.key;
                    final example = entry.value;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              initialValue: example.input,
                              decoration: const InputDecoration(
                                labelText: 'Input',
                                border: OutlineInputBorder(),
                              ),
                              onChanged: (value) => setState(() {
                                _examples[index] = DocumentVariableExample(
                                  input: value,
                                  output: example.output,
                                );
                              }),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextFormField(
                              initialValue: example.output,
                              decoration: const InputDecoration(
                                labelText: 'Output',
                                border: OutlineInputBorder(),
                              ),
                              onChanged: (value) => setState(() {
                                _examples[index] = DocumentVariableExample(
                                  input: example.input,
                                  output: value,
                                );
                              }),
                            ),
                          ),
                          IconButton(
                            onPressed: () => setState(() {
                              _examples = _examples
                                  .where((item) => item != example)
                                  .toList(growable: false);
                            }),
                            icon: const Icon(Icons.delete_outline),
                          ),
                        ],
                      ),
                    );
                  }),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      onPressed: () => setState(() {
                        _examples = [
                          ..._examples,
                          const DocumentVariableExample(),
                        ];
                      }),
                      icon: const Icon(Icons.add),
                      label: const Text('Agregar ejemplo'),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                SwitchListTile(
                  value: _useFallback,
                  onChanged: (value) => setState(() => _useFallback = value),
                  title: const Text('Usar fallback'),
                  contentPadding: EdgeInsets.zero,
                ),
                if (_useFallback) ...[
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: _fallbackMethod,
                          decoration: const InputDecoration(
                            labelText: 'Fallback method',
                            border: OutlineInputBorder(),
                          ),
                          items: const [
                            DropdownMenuItem(value: 'ai', child: Text('AI')),
                            DropdownMenuItem(
                              value: 'regex',
                              child: Text('Regex'),
                            ),
                          ],
                          onChanged: (value) => setState(() {
                            _fallbackMethod = value ?? 'ai';
                          }),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: _fallbackSourceColumn.isEmpty
                              ? null
                              : _fallbackSourceColumn,
                          decoration: const InputDecoration(
                            labelText: 'Fallback source',
                            border: OutlineInputBorder(),
                          ),
                          items: [
                            const DropdownMenuItem(
                              value: '',
                              child: Text('Fila completa'),
                            ),
                            ...widget.invoiceColumns.map(
                              (column) => DropdownMenuItem(
                                value: column,
                                child: Text(column),
                              ),
                            ),
                          ],
                          onChanged: (value) => setState(() {
                            _fallbackSourceColumn = value ?? '';
                          }),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (_fallbackMethod == 'ai')
                    TextField(
                      controller: _fallbackPromptController,
                      minLines: 2,
                      maxLines: 4,
                      decoration: const InputDecoration(
                        labelText: 'Fallback prompt',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  if (_fallbackMethod == 'regex')
                    TextField(
                      controller: _fallbackRegexController,
                      decoration: const InputDecoration(
                        labelText: 'Fallback regex',
                        border: OutlineInputBorder(),
                      ),
                    ),
                ],
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _save,
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}

class _VendorEditorDialog extends StatefulWidget {
  const _VendorEditorDialog({
    required this.service,
    this.vendor,
  });

  final DocumentIntelligenceService service;
  final DocumentIntelligenceVendorProfile? vendor;

  @override
  State<_VendorEditorDialog> createState() => _VendorEditorDialogState();
}

class _VendorEditorDialogState extends State<_VendorEditorDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _invoiceNameController;
  late final TextEditingController _rutController;

  bool _isLoading = true;
  bool _isSaving = false;
  String? _error;
  List<DocumentIntelligenceSupplierOverview> _suppliers =
      const <DocumentIntelligenceSupplierOverview>[];
  String? _supplierId;
  Map<String, List<String>> _methodColumns = const <String, List<String>>{};

  @override
  void initState() {
    super.initState();
    final vendor = widget.vendor;
    _supplierId = vendor?.supplierId;
    _nameController = TextEditingController(text: vendor?.name ?? '');
    _invoiceNameController =
        TextEditingController(text: vendor?.invoiceName ?? '');
    _rutController = TextEditingController(text: vendor?.rut ?? '');
    _methodColumns = {
      'image': List<String>.from(
        vendor?.methods['image']?.outputColumns ?? const <String>[],
      ),
      'xml': List<String>.from(
        vendor?.methods['xml']?.outputColumns ?? const <String>[],
      ),
      'pdf': List<String>.from(
        vendor?.methods['pdf']?.outputColumns ?? const <String>[],
      ),
    };
    _loadSuppliers();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _invoiceNameController.dispose();
    _rutController.dispose();
    super.dispose();
  }

  Future<void> _loadSuppliers() async {
    try {
      final suppliers = await widget.service.listSupplierOverviews(limit: 500);
      if (!mounted) return;
      setState(() {
        _suppliers = suppliers;
        _supplierId ??= suppliers.isNotEmpty ? suppliers.first.id : null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = 'No se pudieron cargar proveedores: $error';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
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
      final methods = <String, DocumentIntelligenceVendorMethod>{};
      for (final method in const ['image', 'xml', 'pdf']) {
        final cols = (_methodColumns[method] ?? const <String>[])
            .map((item) => item.trim())
            .where((item) => item.isNotEmpty)
            .toList(growable: false);
        if (cols.isNotEmpty) {
          methods[method] = DocumentIntelligenceVendorMethod(
            outputColumns: cols,
          );
        }
      }

      await widget.service.saveVendorProfile(
        id: widget.vendor?.id.isEmpty == true ? null : widget.vendor?.id,
        supplierId: supplierId,
        name: _nameController.text.trim(),
        invoiceName: _invoiceNameController.text.trim(),
        rut: _rutController.text.trim(),
        methods: methods,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = 'No se pudo guardar vendor: $error';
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
      title:
          Text(widget.vendor == null ? 'Configurar vendor' : 'Editar vendor'),
      content: SizedBox(
        width: 760,
        child: _isLoading
            ? const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: BrandedLoading()),
              )
            : SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_error != null) ...[
                      _ErrorBanner(message: _error!),
                      const SizedBox(height: 12),
                    ],
                    DropdownButtonFormField<String>(
                      initialValue: _supplierId,
                      decoration: const InputDecoration(
                        labelText: 'Proveedor',
                        border: OutlineInputBorder(),
                      ),
                      items: _suppliers
                          .map(
                            (supplier) => DropdownMenuItem(
                              value: supplier.id,
                              child: Text(supplier.name),
                            ),
                          )
                          .toList(growable: false),
                      onChanged: (value) => setState(() => _supplierId = value),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _nameController,
                      decoration: const InputDecoration(
                        labelText: 'Vendor Name (Internal)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _invoiceNameController,
                      decoration: const InputDecoration(
                        labelText: 'Vendor Name (Invoice)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _rutController,
                      decoration: const InputDecoration(
                        labelText: 'Vendor RUT',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    ...const ['image', 'xml', 'pdf'].map((method) {
                      final columns =
                          _methodColumns[method] ?? const <String>[];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _ConfigSectionCard(
                          title: '${method.toUpperCase()} outputColumns',
                          subtitle:
                              'Columnas detectables para este método, como en Test-2.',
                          trailing: OutlinedButton.icon(
                            onPressed: () => setState(() {
                              _methodColumns = {
                                ..._methodColumns,
                                method: [...columns, ''],
                              };
                            }),
                            icon: const Icon(Icons.add),
                            label: const Text('Agregar'),
                          ),
                          child: Column(
                            children: [
                              if (columns.isEmpty)
                                const _EmptyPanel(
                                  title: 'Sin columnas',
                                  description:
                                      'Agrega output columns para este método.',
                                )
                              else
                                ...columns.asMap().entries.map((entry) {
                                  final index = entry.key;
                                  final column = entry.value;
                                  return Padding(
                                    padding: const EdgeInsets.only(bottom: 12),
                                    child: Row(
                                      children: [
                                        SizedBox(
                                          width: 36,
                                          child: Text('${index + 1}'),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: TextFormField(
                                            key: ValueKey(
                                              '$method-col-$index-$column',
                                            ),
                                            initialValue: column,
                                            decoration: const InputDecoration(
                                              labelText: 'Nombre columna',
                                              border: OutlineInputBorder(),
                                            ),
                                            onChanged: (value) => setState(() {
                                              final next =
                                                  List<String>.from(columns);
                                              next[index] = value;
                                              _methodColumns = {
                                                ..._methodColumns,
                                                method: next,
                                              };
                                            }),
                                          ),
                                        ),
                                        IconButton(
                                          onPressed: () => setState(() {
                                            final next =
                                                List<String>.from(columns);
                                            next.removeAt(index);
                                            _methodColumns = {
                                              ..._methodColumns,
                                              method: next,
                                            };
                                          }),
                                          icon:
                                              const Icon(Icons.delete_outline),
                                        ),
                                      ],
                                    ),
                                  );
                                }),
                            ],
                          ),
                        ),
                      );
                    }),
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
    this.review,
    this.onResolve,
    this.onAcceptSuggested,
    this.onIgnore,
    this.onAcceptCandidate,
    this.onEditPackSizes,
    this.onEditAlias,
    this.onEditProductCompat,
    this.onEditCandidateAlias,
    this.onEditCandidateCompat,
    this.onUndo,
    this.queuePosition,
    this.usedProductIds = const <String>{},
    this.productsWithAliases = const <String>{},
  });

  final DocumentLineMatch match;
  final DocumentLineMatchReview? review;
  final VoidCallback? onResolve;
  final VoidCallback? onAcceptSuggested;
  final VoidCallback? onIgnore;
  final ValueChanged<DocumentMatchCandidate>? onAcceptCandidate;
  final VoidCallback? onEditPackSizes;
  final VoidCallback? onEditAlias;
  final VoidCallback? onEditProductCompat;
  final ValueChanged<DocumentMatchCandidate>? onEditCandidateAlias;
  final ValueChanged<DocumentMatchCandidate>? onEditCandidateCompat;
  final VoidCallback? onUndo;
  final int? queuePosition;
  final Set<String> usedProductIds;
  final Set<String> productsWithAliases;

  @override
  Widget build(BuildContext context) {
    final matchedProduct = review?.matchedProduct;
    final candidates = review?.candidates ?? const <DocumentMatchCandidate>[];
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
                if (queuePosition != null)
                  _TagChip(
                    label: queuePosition == 1
                        ? 'Siguiente'
                        : 'Queue $queuePosition',
                  ),
                if (review != null)
                  _TagChip(label: 'Decision: ${review!.decision}'),
                if (review != null)
                  _TagChip(label: 'Gap: ${review!.gap.toStringAsFixed(2)}'),
                if (match.matchScore != null)
                  _TagChip(
                    label: 'Score: ${match.matchScore!.toStringAsFixed(2)}',
                  ),
                if (match.matchedProductId != null)
                  _TagChip(label: 'Producto: ${match.matchedProductId}'),
              ],
            ),
            if (matchedProduct != null) ...[
              const SizedBox(height: 12),
              _ResolvedProductPanel(
                product: matchedProduct,
                score: match.matchScore,
                rawAlias: match.rawDescription,
              ),
            ],
            if (candidates.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                candidates.length == 1 ? 'Mejor candidato' : 'Candidatos',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 8),
              ...candidates.take(3).map(
                    (candidate) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: _CandidatePreviewCard(
                        candidate: candidate,
                        inUse: usedProductIds.contains(candidate.product.id) ||
                            productsWithAliases.contains(candidate.product.id),
                        onAccept: onAcceptCandidate == null
                            ? null
                            : () => onAcceptCandidate!(candidate),
                        onEditAlias: onEditCandidateAlias == null
                            ? null
                            : () => onEditCandidateAlias!(candidate),
                        onEditProductCompat: onEditCandidateCompat == null
                            ? null
                            : () => onEditCandidateCompat!(candidate),
                      ),
                    ),
                  ),
            ],
            if (onResolve != null ||
                onIgnore != null ||
                onEditPackSizes != null ||
                onEditAlias != null ||
                onEditProductCompat != null ||
                onUndo != null) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (onAcceptSuggested != null)
                    FilledButton.icon(
                      onPressed: onAcceptSuggested,
                      icon: const Icon(Icons.auto_fix_high_outlined),
                      label: const Text('Aceptar sugerido'),
                    ),
                  if (onResolve != null)
                    OutlinedButton.icon(
                      onPressed: onResolve,
                      icon: const Icon(Icons.link),
                      label: const Text('Resolver'),
                    ),
                  if (onEditPackSizes != null)
                    OutlinedButton.icon(
                      onPressed: onEditPackSizes,
                      icon: const Icon(Icons.straighten_outlined),
                      label: const Text('Editar UOM'),
                    ),
                  if (onEditAlias != null)
                    OutlinedButton.icon(
                      onPressed: onEditAlias,
                      icon: const Icon(Icons.sell_outlined),
                      label: const Text('Alias'),
                    ),
                  if (onEditProductCompat != null)
                    OutlinedButton.icon(
                      onPressed: onEditProductCompat,
                      icon: const Icon(Icons.tune_outlined),
                      label: const Text('Compat'),
                    ),
                  if (onUndo != null)
                    OutlinedButton.icon(
                      onPressed: onUndo,
                      icon: const Icon(Icons.undo_outlined),
                      label: const Text('Deshacer'),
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

class _ResolvedProductPanel extends StatelessWidget {
  const _ResolvedProductPanel({
    required this.product,
    this.score,
    this.rawAlias,
  });

  final DocumentProductCandidate product;
  final double? score;
  final String? rawAlias;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context)
            .colorScheme
            .surfaceContainerHighest
            .withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.inventory_2_outlined, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  product.name,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (product.sku.isNotEmpty)
                      _TagChip(label: 'SKU ${product.sku}'),
                    if (product.supplierCode?.isNotEmpty == true)
                      _TagChip(label: 'Cod ${product.supplierCode}'),
                    if (product.supplierName?.isNotEmpty == true)
                      _TagChip(label: product.supplierName!),
                    if (score != null)
                      _TagChip(label: 'Score ${score!.toStringAsFixed(2)}'),
                    _TagChip(label: '${product.vendorNames.length} aliases'),
                    if (rawAlias?.trim().isNotEmpty == true)
                      _TagChip(label: 'Alias "${rawAlias!.trim()}"'),
                  ],
                ),
                if (product.vendorNames.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    product.vendorNames
                        .take(2)
                        .map(
                          (alias) => [
                            alias.name,
                            if (alias.packSizes.isNotEmpty)
                              _formatPackSizes(alias.packSizes),
                          ].join(' · '),
                        )
                        .join('  |  '),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CandidatePreviewCard extends StatelessWidget {
  const _CandidatePreviewCard({
    required this.candidate,
    this.inUse = false,
    this.onAccept,
    this.onEditAlias,
    this.onEditProductCompat,
  });

  final DocumentMatchCandidate candidate;
  final bool inUse;
  final VoidCallback? onAccept;
  final VoidCallback? onEditAlias;
  final VoidCallback? onEditProductCompat;

  @override
  Widget build(BuildContext context) {
    final product = candidate.product;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context)
            .colorScheme
            .surfaceContainerHighest
            .withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: Theme.of(context)
              .colorScheme
              .outlineVariant
              .withValues(alpha: 0.3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      product.name,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      [
                        'score ${candidate.score.toStringAsFixed(2)}',
                        candidate.sourceLabel,
                        if (product.matchLabel?.isNotEmpty == true)
                          'match "${product.matchLabel}"',
                      ].join(' · '),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${(candidate.score * 100).round()}%',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (product.sku.isNotEmpty) _TagChip(label: 'SKU ${product.sku}'),
              if (product.supplierName?.isNotEmpty == true)
                _TagChip(label: product.supplierName!),
              if (candidate.exact) const _TagChip(label: 'exacto'),
              if (candidate.numericConflict) const _TagChip(label: 'conf num'),
              if (candidate.unitConflict) const _TagChip(label: 'conf uom'),
              if (candidate.autoBlocked)
                const _TagChip(label: 'auto bloqueado'),
              if (inUse) const _TagChip(label: 'en uso'),
              if (product.vendorNames.isNotEmpty)
                _TagChip(label: '${product.vendorNames.length} aliases'),
            ],
          ),
          if (product.vendorNames.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              product.vendorNames
                  .take(2)
                  .map(
                    (alias) => [
                      alias.name,
                      if (alias.packSizes.isNotEmpty)
                        _formatPackSizes(alias.packSizes),
                    ].join(' · '),
                  )
                  .join('  |  '),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
          ],
          if (onAccept != null ||
              onEditAlias != null ||
              onEditProductCompat != null) ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (onEditAlias != null)
                    OutlinedButton.icon(
                      onPressed: onEditAlias,
                      icon: const Icon(Icons.sell_outlined),
                      label: const Text('Alias'),
                    ),
                  if (onEditProductCompat != null)
                    OutlinedButton.icon(
                      onPressed: onEditProductCompat,
                      icon: const Icon(Icons.tune_outlined),
                      label: const Text('Compat'),
                    ),
                  if (onAccept != null)
                    FilledButton.icon(
                      onPressed: onAccept,
                      icon: const Icon(Icons.check_circle_outline),
                      label: const Text('Aceptar'),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

String _formatPackSizes(List<DocumentProductPackSize> packSizes) {
  return packSizes
      .take(3)
      .map(
        (packSize) => [
          if (packSize.unitType.isNotEmpty) packSize.unitType else 'base',
          if (packSize.quantity != null) 'x${packSize.quantity}',
        ].join(' '),
      )
      .join(' · ');
}

class _MatchPackSizeDialog extends StatefulWidget {
  const _MatchPackSizeDialog({
    required this.service,
    required this.review,
    required this.product,
  });

  final DocumentIntelligenceService service;
  final DocumentLineMatchReview review;
  final DocumentProductCandidate product;

  @override
  State<_MatchPackSizeDialog> createState() => _MatchPackSizeDialogState();
}

class _MatchPackSizeDialogState extends State<_MatchPackSizeDialog> {
  bool _isSaving = false;
  String? _error;
  late List<DocumentProductPackSize> _packSizes;

  @override
  void initState() {
    super.initState();
    final aliasName = widget.review.match.rawDescription.trim().toLowerCase();
    final alias = widget.product.vendorNames.where((entry) {
      return entry.name.trim().toLowerCase() == aliasName;
    }).fold<DocumentProductVendorAlias?>(
      null,
      (current, entry) => current ?? entry,
    );
    _packSizes = alias?.packSizes.isNotEmpty == true
        ? List<DocumentProductPackSize>.from(alias!.packSizes)
        : <DocumentProductPackSize>[
            const DocumentProductPackSize(unitType: '', quantity: null),
          ];
  }

  Future<void> _save() async {
    setState(() {
      _isSaving = true;
      _error = null;
    });
    try {
      await widget.service.saveMatchAliasPackSizes(
        match: widget.review.match,
        product: widget.product,
        packSizes: _packSizes,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = 'No se pudo guardar UOM: $error';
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
      title: const Text('Editar UOM alias'),
      content: SizedBox(
        width: 720,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.review.match.rawDescription,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 8),
              Text(
                widget.product.name,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                _ErrorBanner(message: _error!),
              ],
              const SizedBox(height: 12),
              FilledButton.tonalIcon(
                onPressed: _isSaving
                    ? null
                    : () => setState(() {
                          _packSizes = [
                            ..._packSizes,
                            const DocumentProductPackSize(
                              unitType: '',
                              quantity: null,
                            ),
                          ];
                        }),
                icon: const Icon(Icons.add),
                label: const Text('Agregar UOM'),
              ),
              const SizedBox(height: 12),
              ..._packSizes.asMap().entries.map((entry) {
                final index = entry.key;
                final packSize = entry.value;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          initialValue: packSize.unitType,
                          decoration: const InputDecoration(
                            labelText: 'UOM',
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (value) => setState(() {
                            _packSizes[index] = DocumentProductPackSize(
                              unitType: value,
                              quantity: _packSizes[index].quantity,
                              otrosCostos: _packSizes[index].otrosCostos,
                            );
                          }),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextFormField(
                          initialValue: packSize.quantity?.toString() ?? '',
                          decoration: const InputDecoration(
                            labelText: 'Cantidad',
                            border: OutlineInputBorder(),
                          ),
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          onChanged: (value) => setState(() {
                            _packSizes[index] = DocumentProductPackSize(
                              unitType: _packSizes[index].unitType,
                              quantity: value.trim().isEmpty
                                  ? null
                                  : double.tryParse(value),
                              otrosCostos: _packSizes[index].otrosCostos,
                            );
                          }),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        onPressed: _isSaving || _packSizes.length <= 1
                            ? null
                            : () => setState(() {
                                  _packSizes =
                                      List<DocumentProductPackSize>.from(
                                    _packSizes,
                                  )..removeAt(index);
                                }),
                        icon: const Icon(Icons.delete_outline),
                      ),
                    ],
                  ),
                );
              }),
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
          child: Text(_isSaving ? 'Guardando...' : 'Guardar UOM'),
        ),
      ],
    );
  }
}

class _ProductResolveDialog extends StatefulWidget {
  const _ProductResolveDialog({
    required this.service,
    required this.review,
  });

  final DocumentIntelligenceService service;
  final DocumentLineMatchReview review;

  @override
  State<_ProductResolveDialog> createState() => _ProductResolveDialogState();
}

class _ProductResolveDialogState extends State<_ProductResolveDialog> {
  late final TextEditingController _searchController;
  late final TextEditingController _createNameController;
  late final TextEditingController _createSkuController;
  late final TextEditingController _createSupplierCodeController;
  bool _isLoading = true;
  bool _isSaving = false;
  String? _error;
  List<DocumentProductCandidate> _products = const <DocumentProductCandidate>[];
  List<DocumentMatchCandidate> _suggestions = const <DocumentMatchCandidate>[];

  @override
  void initState() {
    super.initState();
    _searchController =
        TextEditingController(text: widget.review.match.rawDescription);
    _createNameController =
        TextEditingController(text: widget.review.match.rawDescription);
    _createSkuController = TextEditingController();
    _createSupplierCodeController = TextEditingController();
    _search(initialLoad: true);
  }

  @override
  void dispose() {
    _searchController.dispose();
    _createNameController.dispose();
    _createSkuController.dispose();
    _createSupplierCodeController.dispose();
    super.dispose();
  }

  Future<void> _search({bool initialLoad = false}) async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        widget.service.searchProducts(_searchController.text),
        initialLoad
            ? Future<DocumentLineMatchReview>.value(widget.review)
            : widget.service.getLineMatchReview(widget.review.match),
      ]);
      if (!mounted) return;
      setState(() {
        _products = results[0] as List<DocumentProductCandidate>;
        _suggestions = (results[1] as DocumentLineMatchReview).candidates;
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
        matchId: widget.review.match.id,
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
      await widget.service.createProductFromLineMatch(
        widget.review.match.id,
        name: _createNameController.text.trim(),
        sku: _createSkuController.text.trim(),
        supplierCode: _createSupplierCodeController.text.trim(),
      );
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
        width: 820,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.review.match.rawDescription,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _TagChip(label: 'Linea ${widget.review.match.lineIndex + 1}'),
                if (widget.review.bestCandidate != null)
                  _TagChip(
                    label:
                        'Top ${widget.review.bestCandidate!.score.toStringAsFixed(2)}',
                  ),
                _TagChip(label: 'Gap ${widget.review.gap.toStringAsFixed(2)}'),
              ],
            ),
            if (_suggestions.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                'Sugerencias',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 8),
              ..._suggestions.take(3).map((candidate) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _ResolveCandidateTile(
                      candidate: candidate,
                      isSaving: _isSaving,
                      onUse: () => _resolve(candidate.product),
                    ),
                  )),
              const Divider(height: 24),
            ],
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextField(
                    controller: _searchController,
                    decoration: const InputDecoration(
                      labelText: 'Buscar producto o alias',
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
                description:
                    'Prueba con menos palabras, SKU o alias de proveedor.',
              )
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: _products.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final product = _products[index];
                    return _ProductSearchTile(
                      product: product,
                      isSaving: _isSaving,
                      onUse: () => _resolve(product),
                    );
                  },
                ),
              ),
            const SizedBox(height: 16),
            Text(
              'Crear producto nuevo',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: _createNameController,
                    decoration: const InputDecoration(
                      labelText: 'Nombre',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _createSkuController,
                    decoration: const InputDecoration(
                      labelText: 'SKU',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _createSupplierCodeController,
                    decoration: const InputDecoration(
                      labelText: 'Cod proveedor',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        FilledButton.icon(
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

class _ResolveCandidateTile extends StatelessWidget {
  const _ResolveCandidateTile({
    required this.candidate,
    required this.isSaving,
    required this.onUse,
  });

  final DocumentMatchCandidate candidate;
  final bool isSaving;
  final VoidCallback onUse;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context)
            .colorScheme
            .surfaceContainerHighest
            .withValues(alpha: 0.25),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: _CandidatePreviewCard(candidate: candidate)),
          const SizedBox(width: 12),
          FilledButton(
            onPressed: isSaving ? null : onUse,
            child: const Text('Usar'),
          ),
        ],
      ),
    );
  }
}

class _ProductSearchTile extends StatelessWidget {
  const _ProductSearchTile({
    required this.product,
    required this.isSaving,
    required this.onUse,
  });

  final DocumentProductCandidate product;
  final bool isSaving;
  final VoidCallback onUse;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(vertical: 8),
      title: Text(product.name),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 4),
          Text(
            [
              if (product.sku.isNotEmpty) 'SKU ${product.sku}',
              if (product.supplierCode?.isNotEmpty == true)
                'Cod ${product.supplierCode}',
              if (product.supplierName?.isNotEmpty == true)
                product.supplierName!,
              'Costo ${product.cost.toStringAsFixed(0)}',
            ].join(' · '),
          ),
          if (product.vendorNames.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _TagChip(label: '${product.vendorNames.length} aliases'),
                if (product.vendorNames.first.packSizes.isNotEmpty)
                  _TagChip(
                    label:
                        _formatPackSizes(product.vendorNames.first.packSizes),
                  ),
              ],
            ),
          ],
        ],
      ),
      trailing: FilledButton(
        onPressed: isSaving ? null : onUse,
        child: const Text('Usar'),
      ),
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
