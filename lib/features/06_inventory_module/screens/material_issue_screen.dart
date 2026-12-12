import 'package:flutter/material.dart';
import '../models/inventory_models.dart';
import '../models/project_models.dart';
import '../services/inventory_service.dart';
import '../services/project_service.dart';
import '../theme/erp_confirm_popup.dart';
import '../theme/inventory_theme.dart';
import 'project_management_screen.dart';

enum _OperationMode { materialIssue, damageScrap, projectReturn, materialRequest }

class MaterialIssueScreen extends StatefulWidget {
  final InventoryService service;

  const MaterialIssueScreen({super.key, required this.service});

  @override
  State<MaterialIssueScreen> createState() => _MaterialIssueScreenState();
}

class _MaterialIssueScreenState extends State<MaterialIssueScreen> {
  final ProjectService _projectService = ProjectService.instance;

  _OperationMode _activeMode = _OperationMode.materialIssue;
  bool _isSubmitting = false;

  static const List<String> _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  static const List<String> _uomOptions = [
    'Pcs',
    'Kg',
    'Box',
    'Ltr',
    'Mtr',
    'Set',
    'Roll',
  ];

  // ---------------- Shared Project Auto-Select Helper ----------------
  bool _autoSelectNextCreatedProject = false;
  _OperationMode _projectAddTargetMode = _OperationMode.materialIssue;
  int _projectCountBeforeAdd = 0;

  // ---------------- Material Issue (Stock Out) State ----------------
  String? _issueProductId;
  String? _selectedIssueProjectId;
  late TextEditingController _slipNoCtrl;
  final TextEditingController _issueSkuCtrl = TextEditingController();
  final FocusNode _issueSkuFocusNode = FocusNode();
  final TextEditingController _issueProjectCtrl = TextEditingController();
  final FocusNode _issueProjectFocusNode = FocusNode();
  final TextEditingController _issueNameCtrl = TextEditingController();
  final TextEditingController _requestedByCtrl = TextEditingController();
  final TextEditingController _issueQtyCtrl = TextEditingController();
  final TextEditingController _issueRemarksCtrl = TextEditingController();

  // ---------------- Damage / Scrap (Stock -) State ----------------
  String? _damageProductId;
  late TextEditingController _damageVoucherCtrl;
  final TextEditingController _damageSkuCtrl = TextEditingController();
  final FocusNode _damageSkuFocusNode = FocusNode();
  final TextEditingController _damagePersonCtrl = TextEditingController();
  final TextEditingController _damageQtyCtrl = TextEditingController();
  final TextEditingController _damageRemarksCtrl = TextEditingController();

  // ---------------- Project Return (Stock +) State ----------------
  String? _returnProductId;
  String? _selectedReturnProjectId;
  late TextEditingController _returnVoucherCtrl;
  final TextEditingController _returnSkuCtrl = TextEditingController();
  final FocusNode _returnSkuFocusNode = FocusNode();
  final TextEditingController _returnProjectCtrl = TextEditingController();
  final FocusNode _returnProjectFocusNode = FocusNode();
  final TextEditingController _returnPersonCtrl = TextEditingController();
  final TextEditingController _returnTotalIssuedCtrl = TextEditingController();
  final TextEditingController _returnDamagedQtyCtrl = TextEditingController();
  final TextEditingController _returnRemarksCtrl = TextEditingController();

  // ---------------- Material Request (Missing Item -> Inv Mgr -> Purchase) ----------------
  String? _selectedMatReqProjectId;
  late TextEditingController _matReqVoucherCtrl;
  final TextEditingController _matReqItemNameCtrl = TextEditingController();
  final TextEditingController _matReqRequestedByCtrl = TextEditingController();
  final TextEditingController _matReqDeptCtrl = TextEditingController();
  final TextEditingController _matReqProjectCtrl = TextEditingController();
  final FocusNode _matReqProjectFocusNode = FocusNode();
  final TextEditingController _matReqQtyCtrl = TextEditingController();
  final TextEditingController _matReqEstPriceCtrl = TextEditingController();
  final TextEditingController _matReqRemarksCtrl = TextEditingController();
  String _matReqUom = 'Pcs';
  RequestPriority _matReqPriority = RequestPriority.normal;
  DateTime _matReqRequiredDate = DateTime.now().add(const Duration(days: 7));

  InventoryService get _service => widget.service;

  String _formatProductDisplay(ProductModel p) =>
      '${p.skuCode} — ${p.productName}';

  String _formatProjectDisplay(ProjectModel p) =>
      '${p.projectCode} — ${p.name}';

  String _formatDate(DateTime dt) =>
      '${dt.day.toString().padLeft(2, '0')} ${_months[dt.month - 1]} ${dt.year}';

  @override
  void initState() {
    super.initState();
    _projectService.addListener(_onProjectsChanged);

    _slipNoCtrl = TextEditingController(text: _service.generateNextIssueSlip());
    final nextAdj = _service.generateNextAdjustmentSlip();
    _damageVoucherCtrl = TextEditingController(text: nextAdj);
    _returnVoucherCtrl = TextEditingController(text: nextAdj);
    _matReqVoucherCtrl = TextEditingController(
      text: _service.generateNextMaterialRequestSlip(),
    );

    if (_service.products.isEmpty) {
      _activeMode = _OperationMode.materialRequest;
    }
  }

  void _onProjectsChanged() {
    if (_autoSelectNextCreatedProject &&
        _projectService.projects.length > _projectCountBeforeAdd) {
      final newlyCreated = _projectService.projects.first;
      switch (_projectAddTargetMode) {
        case _OperationMode.projectReturn:
          _selectedReturnProjectId = newlyCreated.id;
          _returnProjectCtrl.text = _formatProjectDisplay(newlyCreated);
          break;
        case _OperationMode.materialRequest:
          _selectedMatReqProjectId = newlyCreated.id;
          _matReqProjectCtrl.text = _formatProjectDisplay(newlyCreated);
          break;
        default:
          _selectedIssueProjectId = newlyCreated.id;
          _issueProjectCtrl.text = _formatProjectDisplay(newlyCreated);
          break;
      }
      _autoSelectNextCreatedProject = false;
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _projectService.removeListener(_onProjectsChanged);

    _slipNoCtrl.dispose();
    _issueSkuCtrl.dispose();
    _issueSkuFocusNode.dispose();
    _issueProjectCtrl.dispose();
    _issueProjectFocusNode.dispose();
    _issueNameCtrl.dispose();
    _requestedByCtrl.dispose();
    _issueQtyCtrl.dispose();
    _issueRemarksCtrl.dispose();

    _damageVoucherCtrl.dispose();
    _damageSkuCtrl.dispose();
    _damageSkuFocusNode.dispose();
    _damagePersonCtrl.dispose();
    _damageQtyCtrl.dispose();
    _damageRemarksCtrl.dispose();

    _returnVoucherCtrl.dispose();
    _returnSkuCtrl.dispose();
    _returnSkuFocusNode.dispose();
    _returnProjectCtrl.dispose();
    _returnProjectFocusNode.dispose();
    _returnPersonCtrl.dispose();
    _returnTotalIssuedCtrl.dispose();
    _returnDamagedQtyCtrl.dispose();
    _returnRemarksCtrl.dispose();

    _matReqVoucherCtrl.dispose();
    _matReqItemNameCtrl.dispose();
    _matReqRequestedByCtrl.dispose();
    _matReqDeptCtrl.dispose();
    _matReqProjectCtrl.dispose();
    _matReqProjectFocusNode.dispose();
    _matReqQtyCtrl.dispose();
    _matReqEstPriceCtrl.dispose();
    _matReqRemarksCtrl.dispose();
    super.dispose();
  }

  void _openQuickAddProject(BuildContext context, _OperationMode targetMode) {
    _projectCountBeforeAdd = _projectService.projects.length;
    _autoSelectNextCreatedProject = true;
    _projectAddTargetMode = targetMode;
    ProjectManagementScreen.showAddProjectModal(context, _service);
  }

  ProductModel? _resolveProduct(String? id) {
    if (id == null || id.isEmpty) return null;
    for (final p in _service.products) {
      if (p.id == id) return p;
    }
    return null;
  }

  /// Returns only those inventory products that have been issued to [projectId].
  List<ProductModel> _getProductsForProject(String projectId) {
    final issueLogs = _projectService
        .getLogsForProject(projectId)
        .where((l) => l.type == ProjectTxnType.materialIssue)
        .toList();

    if (issueLogs.isEmpty) return const [];

    final Set<String> issuedIds = {};
    final Set<String> issuedSkus = {};
    final Set<String> issuedNames = {};

    for (final log in issueLogs) {
      if (log.productId.trim().isNotEmpty) {
        issuedIds.add(log.productId.trim());
      }
      if (log.skuCode.trim().isNotEmpty) {
        issuedSkus.add(log.skuCode.trim().toLowerCase());
      }
      if (log.productName.trim().isNotEmpty) {
        issuedNames.add(log.productName.trim().toLowerCase());
      }
    }

    return _service.products.where((p) {
      return issuedIds.contains(p.id.trim()) ||
          issuedSkus.contains(p.skuCode.trim().toLowerCase()) ||
          issuedNames.contains(p.productName.trim().toLowerCase());
    }).toList();
  }

  /// Returns total quantity issued to [projectId] for a specific [product].
  int _getProjectIssuedQtyForProduct(String projectId, ProductModel product) {
    final pId = product.id.trim();
    final pSku = product.skuCode.trim().toLowerCase();
    final pName = product.productName.trim().toLowerCase();

    int totalIssued = 0;
    for (final log in _projectService.getLogsForProject(projectId)) {
      if (log.type != ProjectTxnType.materialIssue) continue;
      final bool matches = log.productId.trim() == pId ||
          (pSku.isNotEmpty && log.skuCode.trim().toLowerCase() == pSku) ||
          (pName.isNotEmpty && log.productName.trim().toLowerCase() == pName);
      if (matches) {
        totalIssued += log.quantity;
      }
    }
    return totalIssued;
  }

  void _clearMaterialIssueForm() {
    _slipNoCtrl.text = _service.generateNextIssueSlip();
    _issueProductId = null;
    _issueSkuCtrl.clear();
    _selectedIssueProjectId = null;
    _issueProjectCtrl.clear();
    _issueNameCtrl.clear();
    _requestedByCtrl.clear();
    _issueQtyCtrl.clear();
    _issueRemarksCtrl.clear();
  }

  void _clearDamageForm() {
    final nextAdj = _service.generateNextAdjustmentSlip();
    _damageVoucherCtrl.text = nextAdj;
    _returnVoucherCtrl.text = nextAdj;
    _damageProductId = null;
    _damageSkuCtrl.clear();
    _damagePersonCtrl.clear();
    _damageQtyCtrl.clear();
    _damageRemarksCtrl.clear();
  }

  void _clearProjectReturnForm() {
    final nextAdj = _service.generateNextAdjustmentSlip();
    _damageVoucherCtrl.text = nextAdj;
    _returnVoucherCtrl.text = nextAdj;
    _returnProductId = null;
    _returnSkuCtrl.clear();
    _selectedReturnProjectId = null;
    _returnProjectCtrl.clear();
    _returnPersonCtrl.clear();
    _returnTotalIssuedCtrl.clear();
    _returnDamagedQtyCtrl.clear();
    _returnRemarksCtrl.clear();
  }

  void _clearMaterialRequestForm() {
    _matReqVoucherCtrl.text = _service.generateNextMaterialRequestSlip();
    _matReqItemNameCtrl.clear();
    _matReqRequestedByCtrl.clear();
    _matReqDeptCtrl.clear();
    _selectedMatReqProjectId = null;
    _matReqProjectCtrl.clear();
    _matReqQtyCtrl.clear();
    _matReqEstPriceCtrl.clear();
    _matReqRemarksCtrl.clear();
    _matReqUom = 'Pcs';
    _matReqPriority = RequestPriority.normal;
    _matReqRequiredDate = DateTime.now().add(const Duration(days: 7));
  }

  InputDecoration _inputDeco(
      InvPalette palette, {
        required String label,
        String? hint,
        String? errorText,
        Widget? prefixIcon,
        Widget? suffixIcon,
      }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      errorText: errorText,
      prefixIcon: prefixIcon,
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: palette.cardElevated,
      labelStyle: TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w600,
        color: palette.textSecondary,
      ),
      hintStyle: TextStyle(
        fontSize: 12.5,
        color: palette.textMuted,
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: palette.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: palette.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(
          color: InvPalette.primaryIndigo,
          width: 1.5,
        ),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: palette.rosePillText),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: palette.rosePillText, width: 1.5),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = _service.palette;
    final bool hasInventoryProducts = _service.products.isNotEmpty;
    final issueProd = _resolveProduct(_issueProductId);
    final damageProd = _resolveProduct(_damageProductId);
    final returnProd = _resolveProduct(_returnProductId);

    return LayoutBuilder(
      builder: (context, constraints) {
        final bool isDesktop = constraints.maxWidth >= 980;
        final bool isMobile = constraints.maxWidth < 640;

        Widget buildNoStockPrompt(String actionTitle) {
          return BentoCard(
            palette: palette,
            padding: const EdgeInsets.all(32),
            child: Column(
              children: [
                Icon(
                  Icons.inventory_2_outlined,
                  size: 42,
                  color: palette.textMuted,
                ),
                const SizedBox(height: 10),
                Text(
                  'No Products in Inventory for $actionTitle',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: palette.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Need a product that is not in stock? Send a Material Request to the Inventory Manager.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12.5, color: palette.textSecondary),
                ),
                const SizedBox(height: 16),
                ElevatedButton.icon(
                  onPressed: () => setState(
                        () => _activeMode = _OperationMode.materialRequest,
                  ),
                  icon: const Icon(Icons.add_shopping_cart_rounded, size: 17),
                  label: const Text('Raise Material Request'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: InvPalette.primaryIndigo,
                    foregroundColor: Colors.white,
                    elevation: 0,
                  ),
                ),
              ],
            ),
          );
        }

        final Widget activeFormCard = switch (_activeMode) {
          _OperationMode.materialIssue => !hasInventoryProducts
              ? buildNoStockPrompt('Material Issue')
              : _buildMaterialIssueForm(
            context,
            palette: palette,
            product: issueProd,
            isMobile: isMobile,
          ),
          _OperationMode.damageScrap => !hasInventoryProducts
              ? buildNoStockPrompt('Damage / Scrap')
              : _buildDamageForm(
            context,
            palette: palette,
            product: damageProd,
            isMobile: isMobile,
          ),
          _OperationMode.projectReturn => !hasInventoryProducts
              ? buildNoStockPrompt('Project Return')
              : _buildProjectReturnForm(
            context,
            palette: palette,
            product: returnProd,
            isMobile: isMobile,
          ),
          _OperationMode.materialRequest => _buildMaterialRequestForm(
            context,
            palette: palette,
            isMobile: isMobile,
          ),
        };

        final Widget liveImpactCard =
        _activeMode == _OperationMode.materialRequest
            ? _buildMaterialRequestSummaryCard(palette: palette)
            : (hasInventoryProducts
            ? _buildDynamicStockPreviewCard(
          palette: palette,
          issueProd: issueProd,
          damageProd: damageProd,
          returnProd: returnProd,
        )
            : const SizedBox.shrink());

        final Widget recentRequestsCard =
        _buildRecentRequestsCard(palette: palette);

        return SingleChildScrollView(
          padding: EdgeInsets.all(isMobile ? 16 : 24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1360),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // TOP 4-CARD MODE SWITCHER
                  _buildTopModeSelector(palette: palette),
                  const SizedBox(height: 20),

                  // MAIN 2-COLUMN WORKSPACE
                  if (isDesktop)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 7, child: activeFormCard),
                        const SizedBox(width: 20),
                        Expanded(
                          flex: 5,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (liveImpactCard is! SizedBox) ...[
                                liveImpactCard,
                                const SizedBox(height: 16),
                              ],
                              recentRequestsCard,
                            ],
                          ),
                        ),
                      ],
                    )
                  else ...[
                    activeFormCard,
                    if (liveImpactCard is! SizedBox) ...[
                      const SizedBox(height: 16),
                      liveImpactCard,
                    ],
                    const SizedBox(height: 16),
                    recentRequestsCard,
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  // ===========================================================================
  // TOP 4-CARD OPERATION MODE SELECTOR
  // ===========================================================================
  Widget _buildTopModeSelector({required InvPalette palette}) {
    final items = [
      (
      mode: _OperationMode.materialIssue,
      title: 'Material Issue',
      subtitle: 'BOM dispatch & outward slip',
      badge: 'Stock -',
      icon: Icons.outbox_rounded,
      color: palette.rosePillText,
      softBg: palette.rosePillBg,
      ),
      (
      mode: _OperationMode.damageScrap,
      title: 'Damage / Scrap',
      subtitle: 'Write-off damaged stock',
      badge: 'Stock -',
      icon: Icons.report_problem_outlined,
      color: palette.amberPillText,
      softBg: palette.amberPillBg,
      ),
      (
      mode: _OperationMode.projectReturn,
      title: 'Project Return',
      subtitle: 'Return unused material',
      badge: 'Stock +',
      icon: Icons.assignment_return_outlined,
      color: palette.emeraldPillText,
      softBg: palette.emeraldPillBg,
      ),
      (
      mode: _OperationMode.materialRequest,
      title: 'Material Request',
      subtitle: 'Request unavailable item',
      badge: 'New / PO',
      icon: Icons.add_shopping_cart_rounded,
      color: ErpColors.sky,
      softBg: ErpColors.skySoft,
      ),
    ];

    return LayoutBuilder(
      builder: (context, box) {
        final int cols =
        box.maxWidth < 620 ? 1 : (box.maxWidth < 1120 ? 2 : 4);
        const double gap = 12.0;
        final double cardW = (box.maxWidth - (gap * (cols - 1))) / cols;

        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: items.map((item) {
            final bool isActive = _activeMode == item.mode;
            return SizedBox(
              width: cardW,
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => setState(() => _activeMode = item.mode),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    color: palette.cardBg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: isActive ? item.color : palette.border,
                      width: isActive ? 1.8 : 1.0,
                    ),
                    boxShadow: isActive
                        ? [
                      BoxShadow(
                        color: item.color.withValues(alpha: 0.12),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ]
                        : [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.03),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: isActive ? item.color : item.softBg,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          item.icon,
                          size: 19,
                          color: isActive ? Colors.white : item.color,
                        ),
                      ),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    item.title,
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w800,
                                      color: palette.textPrimary,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: item.softBg,
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Text(
                                    item.badge,
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      color: item.color,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 3),
                            Text(
                              item.subtitle,
                              style: TextStyle(
                                fontSize: 11,
                                color: palette.textSecondary,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }

  Widget _buildSectionLabel(InvPalette palette, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(
        text.toUpperCase(),
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.7,
          color: palette.textMuted,
        ),
      ),
    );
  }

  Widget _buildResponsivePair(bool isMobile, Widget first, Widget second) {
    if (isMobile) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          first,
          const SizedBox(height: 14),
          second,
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: first),
        const SizedBox(width: 14),
        Expanded(child: second),
      ],
    );
  }

  // ===========================================================================
  // FORM 1: MATERIAL ISSUE (STOCK OUT)
  // ===========================================================================
  Widget _buildMaterialIssueForm(
      BuildContext context, {
        required InvPalette palette,
        required ProductModel? product,
        required bool isMobile,
      }) {
    final int qty = int.tryParse(_issueQtyCtrl.text.trim()) ?? 0;
    final int available = product?.currentStock ?? 0;
    final bool exceeds = product != null && qty > available;
    final bool disabled =
        product == null || qty <= 0 || exceeds || _isSubmitting;

    return BentoCard(
      key: const ValueKey('form_issue'),
      palette: palette,
      topStripeColor: palette.rosePillText,
      padding: EdgeInsets.all(isMobile ? 18 : 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildFormHeader(
            palette: palette,
            icon: Icons.outbox_rounded,
            iconColor: palette.rosePillText,
            iconBg: palette.rosePillBg,
            title: 'Material Issue Requisition',
            subtitle:
            'Request goes to the Requests screen first — bin stock deducts only after approval.',
          ),
          Divider(height: 28, color: palette.border),

          _buildSectionLabel(palette, '1. Voucher & Assignment'),
          _buildResponsivePair(
            isMobile,
            TextFormField(
              controller: _slipNoCtrl,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: palette.textPrimary,
              ),
              decoration: _inputDeco(
                palette,
                label: 'Issue Slip Voucher No. *',
                hint: 'ISS-2026-1101',
              ),
            ),
            TextFormField(
              controller: _issueNameCtrl,
              style: TextStyle(fontSize: 13.5, color: palette.textPrimary),
              decoration: _inputDeco(
                palette,
                label: 'Issue Name / Department *',
                hint: 'e.g. Assembly Line / R&D Lab',
              ),
            ),
          ),
          const SizedBox(height: 14),
          _buildResponsivePair(
            isMobile,
            TextFormField(
              controller: _requestedByCtrl,
              style: TextStyle(fontSize: 13.5, color: palette.textPrimary),
              decoration: _inputDeco(
                palette,
                label: 'Requested / Authorized Engineer *',
                hint: 'e.g. Suresh Nair',
              ),
            ),
            _buildProjectSearchAutocomplete(
              context: context,
              palette: palette,
              label: 'Project Name (Optional)',
              selectedProjectId: _selectedIssueProjectId,
              controller: _issueProjectCtrl,
              focusNode: _issueProjectFocusNode,
              showAddButton: true,
              targetMode: _OperationMode.materialIssue,
              onProjectChanged: (proj) {
                setState(() => _selectedIssueProjectId = proj?.id);
              },
            ),
          ),
          const SizedBox(height: 22),

          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _buildSectionLabel(palette, '2. Material & Quantity'),
              InkWell(
                onTap: () => setState(
                      () => _activeMode = _OperationMode.materialRequest,
                ),
                child: const Padding(
                  padding: EdgeInsets.only(bottom: 10),
                  child: Text(
                    "Item not listed? Raise Material Request →",
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: ErpColors.sky,
                    ),
                  ),
                ),
              ),
            ],
          ),
          _buildProductSearchAutocomplete(
            palette: palette,
            selectedProduct: product,
            controller: _issueSkuCtrl,
            focusNode: _issueSkuFocusNode,
            labelText: 'Select Material SKU to Issue *',
            onProductSelected: (prod) {
              setState(() {
                _issueProductId = prod.id;
                _issueSkuCtrl.text = _formatProductDisplay(prod);
              });
              _issueSkuFocusNode.unfocus();
            },
            onProductCleared: () {
              setState(() => _issueProductId = null);
            },
          ),
          const SizedBox(height: 14),
          _buildResponsivePair(
            isMobile,
            TextFormField(
              controller: _issueQtyCtrl,
              keyboardType: TextInputType.number,
              onChanged: (_) => setState(() {}),
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w800,
                color: palette.textPrimary,
              ),
              decoration: _inputDeco(
                palette,
                label: product != null
                    ? 'Quantity to Issue (${product.uom}) *'
                    : 'Quantity to Issue *',
                hint: 'Enter quantity',
                errorText: exceeds
                    ? 'Exceeds bin stock ($available ${product.uom})'
                    : null,
              ),
            ),
            _buildReadOnlyBinBox(palette: palette, product: product),
          ),
          const SizedBox(height: 22),

          _buildSectionLabel(palette, '3. Reference Notes'),
          TextFormField(
            controller: _issueRemarksCtrl,
            maxLines: 2,
            style: TextStyle(fontSize: 13.5, color: palette.textPrimary),
            decoration: _inputDeco(
              palette,
              label: 'Work Order / BOM Remarks (Optional)',
              hint: 'e.g. Issued against Work Order #WO-2026-418',
            ),
          ),
          const SizedBox(height: 22),

          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton.icon(
              onPressed: disabled
                  ? null
                  : () async {
                final prod = product;
                if (prod == null) return;

                final voucherNo = _slipNoCtrl.text.trim();
                final dept = _issueNameCtrl.text.trim();
                final ProjectModel? selectedProj =
                _projectService.findById(_selectedIssueProjectId);

                setState(() => _isSubmitting = true);
                try {
                  final result =
                  await _service.submitMaterialIssueRequest(
                    product: prod,
                    qtyToIssue: qty,
                    issueSlipNo: voucherNo,
                    issueToDepartment: dept,
                    requestedBy: _requestedByCtrl.text.trim(),
                    projectId: selectedProj?.id,
                    projectName: selectedProj?.name ?? '',
                    remarks: _issueRemarksCtrl.text.trim(),
                  );

                  if (!mounted) return;
                  setState(() {
                    _isSubmitting = false;
                    if (result.success) {
                      _clearMaterialIssueForm();
                    }
                  });

                  if (!context.mounted) return;
                  if (result.success) {
                    FocusScope.of(context).unfocus();
                  }

                  await ErpConfirmPopup.show(
                    context,
                    title: result.success
                        ? 'Issue Request Sent!'
                        : 'Request Failed',
                    message: result.message,
                    isSuccess: result.success,
                    details: result.success
                        ? {
                      'Voucher No.': voucherNo,
                      'SKU': prod.skuCode,
                      'Product': prod.productName,
                      'Quantity': '-$qty ${prod.uom}',
                      'Location':
                      '${prod.warehouseName} (${prod.binCode})',
                      if (selectedProj != null)
                        'Project': selectedProj.name,
                    }
                        : null,
                  );
                } finally {
                  if (mounted && _isSubmitting) {
                    setState(() => _isSubmitting = false);
                  }
                }
              },
              icon: _isSubmitting
                  ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
                  : const Icon(Icons.send_rounded, size: 17),
              label: Text(
                _isSubmitting
                    ? 'Sending Request...'
                    : (product != null && qty > 0
                    ? 'Send Material Issue Request (-$qty ${product.uom})'
                    : 'Send Material Issue Request'),
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: InvPalette.primaryIndigo,
                foregroundColor: Colors.white,
                disabledBackgroundColor: palette.borderStrong,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // FORM 2: DAMAGE / SCRAP (STOCK -)
  // ===========================================================================
  Widget _buildDamageForm(
      BuildContext context, {
        required InvPalette palette,
        required ProductModel? product,
        required bool isMobile,
      }) {
    final int qty = int.tryParse(_damageQtyCtrl.text.trim()) ?? 0;
    final int available = product?.currentStock ?? 0;
    final bool exceeds = product != null && qty > available;
    final bool disabled =
        product == null || qty <= 0 || exceeds || _isSubmitting;

    return BentoCard(
      key: const ValueKey('form_damage'),
      palette: palette,
      topStripeColor: palette.amberPillText,
      padding: EdgeInsets.all(isMobile ? 18 : 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildFormHeader(
            palette: palette,
            icon: Icons.report_problem_outlined,
            iconColor: palette.amberPillText,
            iconBg: palette.amberPillBg,
            title: 'Damage / Scrap Stock Deduction',
            subtitle:
            'Log broken, expired, or unusable items — stock deducts once approved in Requests.',
          ),
          Divider(height: 28, color: palette.border),

          _buildSectionLabel(palette, '1. Voucher & Verification'),
          _buildResponsivePair(
            isMobile,
            TextFormField(
              controller: _damageVoucherCtrl,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: palette.textPrimary,
              ),
              decoration: _inputDeco(
                palette,
                label: 'Adjustment Voucher No. *',
                hint: 'ADJ-2026-101',
              ),
            ),
            TextFormField(
              controller: _damagePersonCtrl,
              style: TextStyle(fontSize: 13.5, color: palette.textPrimary),
              decoration: _inputDeco(
                palette,
                label: 'Reported / Verified By *',
                hint: 'e.g. Kiran Deshmukh',
              ),
            ),
          ),
          const SizedBox(height: 22),

          _buildSectionLabel(palette, '2. Damaged Item Details'),
          _buildProductSearchAutocomplete(
            palette: palette,
            selectedProduct: product,
            controller: _damageSkuCtrl,
            focusNode: _damageSkuFocusNode,
            labelText: 'Select Material SKU *',
            onProductSelected: (prod) {
              setState(() {
                _damageProductId = prod.id;
                _damageSkuCtrl.text = _formatProductDisplay(prod);
              });
              _damageSkuFocusNode.unfocus();
            },
            onProductCleared: () {
              setState(() => _damageProductId = null);
            },
          ),
          const SizedBox(height: 14),
          _buildResponsivePair(
            isMobile,
            TextFormField(
              controller: _damageQtyCtrl,
              keyboardType: TextInputType.number,
              onChanged: (_) => setState(() {}),
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w800,
                color: palette.textPrimary,
              ),
              decoration: _inputDeco(
                palette,
                label: product != null
                    ? 'Damaged Quantity (${product.uom}) *'
                    : 'Damaged Quantity *',
                hint: 'Enter damaged count',
                errorText: exceeds
                    ? 'Exceeds bin stock ($available ${product.uom})'
                    : null,
              ),
            ),
            _buildReadOnlyBinBox(palette: palette, product: product),
          ),
          const SizedBox(height: 22),

          _buildSectionLabel(palette, '3. Damage Reason'),
          TextFormField(
            controller: _damageRemarksCtrl,
            maxLines: 2,
            style: TextStyle(fontSize: 13.5, color: palette.textPrimary),
            decoration: _inputDeco(
              palette,
              label: 'Damage Reason / Remarks (Optional)',
              hint: 'e.g. Transit breakage, moisture damage, or shelf expiry',
            ),
          ),
          const SizedBox(height: 22),

          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton.icon(
              onPressed: disabled
                  ? null
                  : () async {
                final prod = product;
                if (prod == null) return;

                final voucherNo = _damageVoucherCtrl.text.trim();
                setState(() => _isSubmitting = true);
                try {
                  final result =
                  await _service.submitDamageAdjustmentRequest(
                    product: prod,
                    qtyToDeduct: qty,
                    voucherNo: voucherNo,
                    reportedBy: _damagePersonCtrl.text.trim(),
                    remarks: _damageRemarksCtrl.text.trim(),
                  );

                  if (!mounted) return;
                  setState(() {
                    _isSubmitting = false;
                    if (result.success) {
                      _clearDamageForm();
                    }
                  });

                  if (!context.mounted) return;
                  if (result.success) {
                    FocusScope.of(context).unfocus();
                  }

                  await ErpConfirmPopup.show(
                    context,
                    title: result.success
                        ? 'Damage Request Sent!'
                        : 'Request Failed',
                    message: result.message,
                    isSuccess: result.success,
                    details: result.success
                        ? {
                      'Voucher No.': voucherNo,
                      'SKU': prod.skuCode,
                      'Product': prod.productName,
                      'Damaged Qty': '-$qty ${prod.uom}',
                      'Location':
                      '${prod.warehouseName} (${prod.binCode})',
                    }
                        : null,
                  );
                } finally {
                  if (mounted && _isSubmitting) {
                    setState(() => _isSubmitting = false);
                  }
                }
              },
              icon: _isSubmitting
                  ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
                  : const Icon(Icons.remove_circle_outline_rounded, size: 18),
              label: Text(
                _isSubmitting
                    ? 'Sending Request...'
                    : (product != null && qty > 0
                    ? 'Send Damage Request for Approval (-$qty ${product.uom})'
                    : 'Send Damage Request for Approval'),
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.orange.shade700,
                foregroundColor: Colors.white,
                disabledBackgroundColor: palette.borderStrong,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // FORM 3: PROJECT RETURN (STOCK +)
  // ===========================================================================
  Widget _buildProjectReturnForm(
      BuildContext context, {
        required InvPalette palette,
        required ProductModel? product,
        required bool isMobile,
      }) {
    final String? selectedProjId = _selectedReturnProjectId;
    final ProjectModel? selectedProj =
    _projectService.findById(selectedProjId);
    final List<ProductModel> returnableProducts = selectedProjId != null
        ? _getProductsForProject(selectedProjId)
        : _service.products;
    final bool projectHasNoItems =
        selectedProj != null && returnableProducts.isEmpty;

    final int totalIssued =
        int.tryParse(_returnTotalIssuedCtrl.text.trim()) ?? 0;
    final int damagedCount =
        int.tryParse(_returnDamagedQtyCtrl.text.trim()) ?? 0;
    final int goodToAdd = totalIssued - damagedCount;
    final bool damagedExceeds = totalIssued > 0 && damagedCount > totalIssued;
    final bool disabled = product == null ||
        totalIssued <= 0 ||
        damagedCount < 0 ||
        damagedExceeds ||
        _isSubmitting;

    return BentoCard(
      key: const ValueKey('form_return'),
      palette: palette,
      topStripeColor: palette.emeraldPillText,
      padding: EdgeInsets.all(isMobile ? 18 : 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildFormHeader(
            palette: palette,
            icon: Icons.assignment_return_outlined,
            iconColor: palette.emeraldPillText,
            iconBg: palette.emeraldPillBg,
            title: 'Project Material Return',
            subtitle:
            'Subtracts damaged count from issued items and adds good units back upon approval.',
          ),
          Divider(height: 28, color: palette.border),

          _buildSectionLabel(palette, '1. Return Voucher & Project'),
          _buildResponsivePair(
            isMobile,
            TextFormField(
              controller: _returnVoucherCtrl,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: palette.textPrimary,
              ),
              decoration: _inputDeco(
                palette,
                label: 'Return Voucher No. *',
                hint: 'ADJ-2026-101',
              ),
            ),
            TextFormField(
              controller: _returnPersonCtrl,
              style: TextStyle(fontSize: 13.5, color: palette.textPrimary),
              decoration: _inputDeco(
                palette,
                label: 'Returned By (Engineer / Staff) *',
                hint: 'e.g. Rahul Patel',
              ),
            ),
          ),
          const SizedBox(height: 14),
          _buildProjectSearchAutocomplete(
            context: context,
            palette: palette,
            label: 'Project Name (Optional)',
            selectedProjectId: _selectedReturnProjectId,
            controller: _returnProjectCtrl,
            focusNode: _returnProjectFocusNode,
            showAddButton: false,
            targetMode: _OperationMode.projectReturn,
            onProjectChanged: (proj) {
              setState(() {
                final String? newId = proj?.id;
                if (_selectedReturnProjectId != newId) {
                  _selectedReturnProjectId = newId;
                  // Reset previously picked SKU so only valid items for this project can be returned
                  _returnProductId = null;
                  _returnSkuCtrl.clear();
                  _returnTotalIssuedCtrl.clear();
                }
              });
            },
          ),
          if (selectedProj != null) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: projectHasNoItems
                    ? palette.amberPillBg
                    : InvPalette.primaryIndigoSoft,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: (projectHasNoItems
                      ? palette.amberPillText
                      : InvPalette.primaryIndigo)
                      .withValues(alpha: 0.28),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    projectHasNoItems
                        ? Icons.info_outline_rounded
                        : Icons.filter_list_rounded,
                    size: 15,
                    color: projectHasNoItems
                        ? palette.amberPillText
                        : InvPalette.primaryIndigo,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      projectHasNoItems
                          ? 'No materials have been issued to "${selectedProj.name}" yet.'
                          : 'Showing ${returnableProducts.length} material(s) issued to "${selectedProj.name}".',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: projectHasNoItems
                            ? palette.amberPillText
                            : InvPalette.primaryIndigo,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 22),

          _buildSectionLabel(palette, '2. Returned Material & Condition'),
          _buildProductSearchAutocomplete(
            palette: palette,
            selectedProduct: product,
            controller: _returnSkuCtrl,
            focusNode: _returnSkuFocusNode,
            labelText: 'Select Material SKU *',
            availableProducts: returnableProducts,
            hintText: projectHasNoItems
                ? 'No issued materials found for this project'
                : (selectedProj != null
                ? 'Search materials issued to ${selectedProj.name}...'
                : 'Search by SKU code, product name, bin or warehouse...'),
            projectIssuedQtyBuilder: selectedProjId != null
                ? (prod) => _getProjectIssuedQtyForProduct(selectedProjId, prod)
                : null,
            onProductSelected: (prod) {
              setState(() {
                _returnProductId = prod.id;
                _returnSkuCtrl.text = _formatProductDisplay(prod);
                if (selectedProjId != null) {
                  final issuedQty =
                  _getProjectIssuedQtyForProduct(selectedProjId, prod);
                  if (issuedQty > 0) {
                    _returnTotalIssuedCtrl.text = '$issuedQty';
                  }
                }
              });
              _returnSkuFocusNode.unfocus();
            },
            onProductCleared: () {
              setState(() => _returnProductId = null);
            },
          ),
          const SizedBox(height: 14),
          _buildResponsivePair(
            isMobile,
            TextFormField(
              controller: _returnTotalIssuedCtrl,
              keyboardType: TextInputType.number,
              onChanged: (_) => setState(() {}),
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w800,
                color: palette.textPrimary,
              ),
              decoration: _inputDeco(
                palette,
                label: product != null
                    ? 'Total Issued for Project (${product.uom}) *'
                    : 'Total Issued for Project *',
                hint: 'e.g. 20',
              ),
            ),
            TextFormField(
              controller: _returnDamagedQtyCtrl,
              keyboardType: TextInputType.number,
              onChanged: (_) => setState(() {}),
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w800,
                color: palette.textPrimary,
              ),
              decoration: _inputDeco(
                palette,
                label: product != null
                    ? 'Damaged Count (${product.uom})'
                    : 'Damaged Count (Optional)',
                hint: '0',
                errorText: damagedExceeds
                    ? 'Cannot exceed issued ($totalIssued${product != null ? ' ${product.uom}' : ''})'
                    : null,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              color: damagedExceeds
                  ? palette.rosePillBg
                  : palette.emeraldPillBg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: (damagedExceeds
                    ? palette.rosePillText
                    : palette.emeraldPillText)
                    .withValues(alpha: 0.28),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Good Stock to Add Back ($totalIssued - $damagedCount)',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: damagedExceeds
                        ? palette.rosePillText
                        : palette.emeraldPillText,
                  ),
                ),
                Text(
                  '+${goodToAdd < 0 ? 0 : goodToAdd}${product != null ? ' ${product.uom}' : ''}',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: damagedExceeds
                        ? palette.rosePillText
                        : palette.emeraldPillText,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),

          _buildSectionLabel(palette, '3. Return Notes'),
          TextFormField(
            controller: _returnRemarksCtrl,
            maxLines: 2,
            style: TextStyle(fontSize: 13.5, color: palette.textPrimary),
            decoration: _inputDeco(
              palette,
              label: 'Return / Condition Remarks (Optional)',
              hint: 'e.g. Surplus unused units returned after testing',
            ),
          ),
          const SizedBox(height: 22),

          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton.icon(
              onPressed: disabled
                  ? null
                  : () async {
                final prod = product;
                if (prod == null) return;

                final voucherNo = _returnVoucherCtrl.text.trim();
                final ProjectModel? returnProj =
                _projectService.findById(_selectedReturnProjectId);

                setState(() => _isSubmitting = true);
                try {
                  final result =
                  await _service.submitProjectReturnRequest(
                    product: prod,
                    goodQty: goodToAdd,
                    damagedQty: damagedCount,
                    voucherNo: voucherNo,
                    returnedBy: _returnPersonCtrl.text.trim(),
                    projectId: returnProj?.id,
                    projectName: returnProj?.name ?? '',
                    remarks: _returnRemarksCtrl.text.trim(),
                  );

                  if (!mounted) return;
                  setState(() {
                    _isSubmitting = false;
                    if (result.success) {
                      _clearProjectReturnForm();
                    }
                  });

                  if (!context.mounted) return;
                  if (result.success) {
                    FocusScope.of(context).unfocus();
                  }

                  await ErpConfirmPopup.show(
                    context,
                    title: result.success
                        ? 'Return Request Sent!'
                        : 'Request Failed',
                    message: result.message,
                    isSuccess: result.success,
                    details: result.success
                        ? {
                      'Voucher No.': voucherNo,
                      'SKU': prod.skuCode,
                      'Good Stock': '+$goodToAdd ${prod.uom}',
                      if (damagedCount > 0)
                        'Damaged Qty':
                        '$damagedCount ${prod.uom}',
                      'Location':
                      '${prod.warehouseName} (${prod.binCode})',
                      if (returnProj != null)
                        'Project': returnProj.name,
                    }
                        : null,
                  );
                } finally {
                  if (mounted && _isSubmitting) {
                    setState(() => _isSubmitting = false);
                  }
                }
              },
              icon: _isSubmitting
                  ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
                  : const Icon(Icons.add_circle_outline_rounded, size: 18),
              label: Text(
                _isSubmitting
                    ? 'Sending Request...'
                    : (product != null && totalIssued > 0
                    ? 'Send Return Request for Approval (+${goodToAdd < 0 ? 0 : goodToAdd} ${product.uom})'
                    : 'Send Return Request for Approval'),
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: InvPalette.emeraldText,
                foregroundColor: Colors.white,
                disabledBackgroundColor: palette.borderStrong,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // FORM 4: MATERIAL REQUEST (UNAVAILABLE ITEM -> INV MANAGER -> PURCHASE)
  // ===========================================================================
  Widget _buildMaterialRequestForm(
      BuildContext context, {
        required InvPalette palette,
        required bool isMobile,
      }) {
    final int reqQty = int.tryParse(_matReqQtyCtrl.text.trim()) ?? 0;
    final double estPrice =
        double.tryParse(_matReqEstPriceCtrl.text.trim()) ?? 0.0;
    final bool disabled =
        _matReqItemNameCtrl.text.trim().isEmpty || reqQty <= 0 || _isSubmitting;

    return BentoCard(
      key: const ValueKey('form_material_request'),
      palette: palette,
      topStripeColor: ErpColors.sky,
      padding: EdgeInsets.all(isMobile ? 18 : 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildFormHeader(
            palette: palette,
            icon: Icons.add_shopping_cart_rounded,
            iconColor: ErpColors.sky,
            iconBg: ErpColors.skySoft,
            title: 'Material Request (Not in Stock)',
            subtitle:
            'Request goes to the Inventory Manager in Requests screen, who can forward it to Purchase Order.',
          ),
          Divider(height: 28, color: palette.border),

          _buildSectionLabel(palette, '1. Requester & Project Info'),
          _buildResponsivePair(
            isMobile,
            TextFormField(
              controller: _matReqVoucherCtrl,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: palette.textPrimary,
              ),
              decoration: _inputDeco(
                palette,
                label: 'Material Request No. *',
                hint: 'MRQ-2026-101',
              ),
            ),
            TextFormField(
              controller: _matReqRequestedByCtrl,
              onChanged: (_) => setState(() {}),
              style: TextStyle(fontSize: 13.5, color: palette.textPrimary),
              decoration: _inputDeco(
                palette,
                label: 'Requested By (Engineer / Staff) *',
                hint: 'e.g. Harsh / Jatin',
              ),
            ),
          ),
          const SizedBox(height: 14),
          _buildResponsivePair(
            isMobile,
            TextFormField(
              controller: _matReqDeptCtrl,
              onChanged: (_) => setState(() {}),
              style: TextStyle(fontSize: 13.5, color: palette.textPrimary),
              decoration: _inputDeco(
                palette,
                label: 'Department / Lab (Optional)',
                hint: 'e.g. Hardware R&D / Assembly',
              ),
            ),
            _buildProjectSearchAutocomplete(
              context: context,
              palette: palette,
              label: 'Project Name (Optional)',
              selectedProjectId: _selectedMatReqProjectId,
              controller: _matReqProjectCtrl,
              focusNode: _matReqProjectFocusNode,
              showAddButton: true,
              targetMode: _OperationMode.materialRequest,
              onProjectChanged: (proj) {
                setState(() => _selectedMatReqProjectId = proj?.id);
              },
            ),
          ),
          const SizedBox(height: 22),

          _buildSectionLabel(palette, '2. Required Material Details'),
          TextFormField(
            controller: _matReqItemNameCtrl,
            onChanged: (_) => setState(() {}),
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: palette.textPrimary,
            ),
            decoration: _inputDeco(
              palette,
              label: 'Material / Product Name *',
              hint: 'e.g. ESP32-S3 DevKit / 10uF Tantalum Capacitor',
            ),
          ),
          const SizedBox(height: 14),
          _buildResponsivePair(
            isMobile,
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 3,
                  child: TextFormField(
                    controller: _matReqQtyCtrl,
                    keyboardType: TextInputType.number,
                    onChanged: (_) => setState(() {}),
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                      color: palette.textPrimary,
                    ),
                    decoration: _inputDeco(
                      palette,
                      label: 'Required Qty *',
                      hint: 'e.g. 10',
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: DropdownButtonFormField<String>(
                    value: _matReqUom,
                    isExpanded: true,
                    dropdownColor: palette.cardBg,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: palette.textPrimary,
                    ),
                    decoration: _inputDeco(palette, label: 'Unit'),
                    items: _uomOptions
                        .map((u) => DropdownMenuItem(value: u, child: Text(u)))
                        .toList(),
                    onChanged: (val) {
                      if (val != null) setState(() => _matReqUom = val);
                    },
                  ),
                ),
              ],
            ),
            TextFormField(
              controller: _matReqEstPriceCtrl,
              keyboardType:
              const TextInputType.numberWithOptions(decimal: true),
              onChanged: (_) => setState(() {}),
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: palette.textPrimary,
              ),
              decoration: _inputDeco(
                palette,
                label: 'Estimated Unit Price in ₹ (Optional)',
                hint: 'e.g. 450',
              ),
            ),
          ),
          const SizedBox(height: 14),
          _buildResponsivePair(
            isMobile,
            DropdownButtonFormField<RequestPriority>(
              value: _matReqPriority,
              isExpanded: true,
              dropdownColor: palette.cardBg,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: palette.textPrimary,
              ),
              decoration: _inputDeco(palette, label: 'Priority *'),
              items: const [
                DropdownMenuItem(
                  value: RequestPriority.normal,
                  child: Text('Normal'),
                ),
                DropdownMenuItem(
                  value: RequestPriority.urgent,
                  child: Text('Urgent'),
                ),
                DropdownMenuItem(
                  value: RequestPriority.critical,
                  child: Text('Critical'),
                ),
              ],
              onChanged: (val) {
                if (val != null) setState(() => _matReqPriority = val);
              },
            ),
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: _matReqRequiredDate,
                  firstDate: DateTime.now(),
                  lastDate: DateTime.now().add(const Duration(days: 365)),
                );
                if (picked != null) {
                  setState(() => _matReqRequiredDate = picked);
                }
              },
              child: InputDecorator(
                decoration: _inputDeco(
                  palette,
                  label: 'Required By Date *',
                  suffixIcon: Icon(
                    Icons.calendar_today_outlined,
                    size: 17,
                    color: palette.textSecondary,
                  ),
                ),
                child: Text(
                  _formatDate(_matReqRequiredDate),
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: palette.textPrimary,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 22),

          _buildSectionLabel(palette, '3. Specification / Purchase Notes'),
          TextFormField(
            controller: _matReqRemarksCtrl,
            maxLines: 2,
            style: TextStyle(fontSize: 13.5, color: palette.textPrimary),
            decoration: _inputDeco(
              palette,
              label: 'Specification, Brand, or Reference Link (Optional)',
              hint: 'e.g. Package 0603 SMD, Mouser/Robu link or exact part no.',
            ),
          ),
          const SizedBox(height: 22),

          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton.icon(
              onPressed: disabled
                  ? null
                  : () async {
                final voucherNo = _matReqVoucherCtrl.text.trim();
                final itemName = _matReqItemNameCtrl.text.trim();
                final uom = _matReqUom;
                final priority = _matReqPriority;
                final reqDate = _matReqRequiredDate;
                final ProjectModel? selectedProj =
                _projectService.findById(_selectedMatReqProjectId);

                setState(() => _isSubmitting = true);
                try {
                  final result = await _service.submitNewMaterialRequest(
                    requestVoucherNo: voucherNo,
                    productName: itemName,
                    category: 'General',
                    requestedQty: reqQty,
                    uom: uom,
                    estimatedUnitPrice: estPrice,
                    priority: priority,
                    requiredByDate: reqDate,
                    requestedBy: _matReqRequestedByCtrl.text.trim(),
                    department: _matReqDeptCtrl.text.trim(),
                    projectId: selectedProj?.id,
                    projectName: selectedProj?.name ?? '',
                    remarks: _matReqRemarksCtrl.text.trim(),
                  );

                  if (!mounted) return;
                  setState(() {
                    _isSubmitting = false;
                    if (result.success) {
                      _clearMaterialRequestForm();
                    }
                  });

                  if (!context.mounted) return;
                  if (result.success) {
                    FocusScope.of(context).unfocus();
                  }

                  final String prioLabel = switch (priority) {
                    RequestPriority.critical => 'Critical',
                    RequestPriority.urgent => 'Urgent',
                    RequestPriority.normal => 'Normal',
                  };

                  await ErpConfirmPopup.show(
                    context,
                    title: result.success
                        ? 'Material Request Sent!'
                        : 'Request Failed',
                    message: result.message,
                    isSuccess: result.success,
                    details: result.success
                        ? {
                      'Request No.': voucherNo,
                      'Item': itemName,
                      'Quantity': '$reqQty $uom',
                      'Priority': prioLabel,
                      'Required By': _formatDate(reqDate),
                      if (selectedProj != null)
                        'Project': selectedProj.name,
                    }
                        : null,
                  );
                } finally {
                  if (mounted && _isSubmitting) {
                    setState(() => _isSubmitting = false);
                  }
                }
              },
              icon: _isSubmitting
                  ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
                  : const Icon(Icons.send_rounded, size: 17),
              label: Text(
                _isSubmitting
                    ? 'Sending Request...'
                    : (reqQty > 0
                    ? 'Send Material Request to Inventory Manager ($reqQty $_matReqUom)'
                    : 'Send Material Request to Inventory Manager'),
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: InvPalette.primaryIndigo,
                foregroundColor: Colors.white,
                disabledBackgroundColor: palette.borderStrong,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFormHeader({
    required InvPalette palette,
    required IconData icon,
    required Color iconColor,
    required Color iconBg,
    required String title,
    required String subtitle,
  }) {
    return Row(
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: iconBg,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: iconColor, size: 20),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w800,
                  color: palette.textPrimary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 12,
                  color: palette.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildReadOnlyBinBox({
    required InvPalette palette,
    required ProductModel? product,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: palette.cardElevated,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Assigned Warehouse & Bin',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: palette.textSecondary,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Icon(
                Icons.warehouse_outlined,
                size: 15,
                color: product != null
                    ? InvPalette.primaryIndigo
                    : palette.textMuted,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  product != null
                      ? '${product.warehouseName} • ${product.binCode}'
                      : 'Select a SKU first',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: product != null
                        ? palette.textPrimary
                        : palette.textMuted,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // RIGHT COLUMN TOP: MATERIAL REQUEST WORKFLOW SUMMARY CARD
  // ===========================================================================
  Widget _buildMaterialRequestSummaryCard({required InvPalette palette}) {
    final itemName = _matReqItemNameCtrl.text.trim();
    final qty = int.tryParse(_matReqQtyCtrl.text.trim()) ?? 0;
    final price = double.tryParse(_matReqEstPriceCtrl.text.trim()) ?? 0.0;
    final linkedProj = _projectService.findById(_selectedMatReqProjectId);

    final (String pLabel, Color pColor, Color pBg) = switch (_matReqPriority) {
      RequestPriority.critical => (
      'Critical',
      palette.rosePillText,
      palette.rosePillBg,
      ),
      RequestPriority.urgent => (
      'Urgent',
      palette.amberPillText,
      palette.amberPillBg,
      ),
      RequestPriority.normal => (
      'Normal',
      ErpColors.sky,
      ErpColors.skySoft,
      ),
    };

    return BentoCard(
      palette: palette,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Procurement Request Preview',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: palette.textPrimary,
                ),
              ),
              GlowingStatusBadge(
                label: pLabel,
                textColor: pColor,
                bgColor: pBg,
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(
              color: palette.cardElevated,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: palette.border),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _flowStep(
                  palette: palette,
                  step: '1',
                  label: 'Staff Request',
                  active: true,
                ),
                Icon(
                  Icons.arrow_forward_rounded,
                  size: 15,
                  color: palette.textMuted,
                ),
                _flowStep(
                  palette: palette,
                  step: '2',
                  label: 'Inv. Manager',
                  active: false,
                ),
                Icon(
                  Icons.arrow_forward_rounded,
                  size: 15,
                  color: palette.textMuted,
                ),
                _flowStep(
                  palette: palette,
                  step: '3',
                  label: 'Purchase PO',
                  active: false,
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _buildVerifyRow(
            palette,
            'Item Requested',
            itemName.isEmpty ? 'Enter item name...' : itemName,
            bold: true,
          ),
          _buildVerifyRow(
            palette,
            'Quantity',
            qty > 0 ? '$qty $_matReqUom' : '—',
            valueColor: qty > 0 ? ErpColors.sky : palette.textMuted,
            bold: true,
          ),
          _buildVerifyRow(
            palette,
            'Required By',
            _formatDate(_matReqRequiredDate),
          ),
          if (linkedProj != null)
            _buildVerifyRow(
              palette,
              'Linked Project',
              '${linkedProj.projectCode} — ${linkedProj.name}',
              valueColor: InvPalette.primaryIndigo,
              bold: true,
            ),
          _buildVerifyRow(
            palette,
            'Est. Total Cost',
            (qty > 0 && price > 0)
                ? InvFormatters.formatInrFull(qty * price)
                : 'To be quoted',
            bold: true,
          ),
        ],
      ),
    );
  }

  Widget _flowStep({
    required InvPalette palette,
    required String step,
    required String label,
    required bool active,
  }) {
    return Column(
      children: [
        Container(
          width: 24,
          height: 24,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active ? ErpColors.sky : palette.border,
            shape: BoxShape.circle,
          ),
          child: Text(
            step,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: active ? Colors.white : palette.textSecondary,
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: active ? FontWeight.w800 : FontWeight.w600,
            color: active ? palette.textPrimary : palette.textSecondary,
          ),
        ),
      ],
    );
  }

  // ===========================================================================
  // RIGHT COLUMN TOP: DYNAMIC LIVE STOCK IMPACT CARD
  // ===========================================================================
  Widget _buildDynamicStockPreviewCard({
    required InvPalette palette,
    required ProductModel? issueProd,
    required ProductModel? damageProd,
    required ProductModel? returnProd,
  }) {
    ProductModel? product;
    late int delta;
    late String impactTitle;
    late Color accentColor;
    late Color accentBg;
    ProjectModel? linkedProj;
    bool hasError = false;
    String errorBanner = '';

    switch (_activeMode) {
      case _OperationMode.materialIssue:
        product = issueProd;
        final qty = int.tryParse(_issueQtyCtrl.text.trim()) ?? 0;
        delta = -qty;
        impactTitle = 'Material Issue Impact';
        accentColor = palette.rosePillText;
        accentBg = palette.rosePillBg;
        linkedProj = _projectService.findById(_selectedIssueProjectId);
        if (product != null && qty > product.currentStock) {
          hasError = true;
          errorBanner =
          'Cannot issue $qty ${product.uom} — only ${product.currentStock} ${product.uom} available in bin.';
        }
        break;

      case _OperationMode.damageScrap:
        product = damageProd;
        final qty = int.tryParse(_damageQtyCtrl.text.trim()) ?? 0;
        delta = -qty;
        impactTitle = 'Damage Deduction Impact';
        accentColor = palette.amberPillText;
        accentBg = palette.amberPillBg;
        if (product != null && qty > product.currentStock) {
          hasError = true;
          errorBanner =
          'Cannot deduct $qty ${product.uom} — only ${product.currentStock} ${product.uom} available in bin.';
        }
        break;

      case _OperationMode.projectReturn:
        product = returnProd;
        final issued = int.tryParse(_returnTotalIssuedCtrl.text.trim()) ?? 0;
        final damaged = int.tryParse(_returnDamagedQtyCtrl.text.trim()) ?? 0;
        delta = (issued - damaged).clamp(0, 999999);
        impactTitle = 'Project Return Impact';
        accentColor = palette.emeraldPillText;
        accentBg = palette.emeraldPillBg;
        linkedProj = _projectService.findById(_selectedReturnProjectId);
        if (issued > 0 && damaged > issued) {
          hasError = true;
          errorBanner =
          'Damaged count ($damaged) cannot exceed total issued ($issued).';
        }
        break;

      case _OperationMode.materialRequest:
        return _buildMaterialRequestSummaryCard(palette: palette);
    }

    if (product == null) {
      return BentoCard(
        palette: palette,
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              impactTitle,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: palette.textPrimary,
              ),
            ),
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 26, horizontal: 16),
              decoration: BoxDecoration(
                color: palette.cardElevated,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: palette.border),
              ),
              child: Column(
                children: [
                  Icon(
                    Icons.inventory_2_outlined,
                    size: 28,
                    color: palette.textMuted,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Select a Material SKU to preview live stock impact.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: palette.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    final int currentStock = product.currentStock;
    final int projectedStock = currentStock + delta;
    final double estValue = delta.abs() * product.purchasePrice;
    final String deltaText = delta > 0 ? '+$delta' : '$delta';

    return BentoCard(
      palette: palette,
      accentBorderColor: hasError ? InvPalette.roseBorder : null,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  impactTitle,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: palette.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              GlowingStatusBadge.fromHealth(product.health, palette),
            ],
          ),
          const SizedBox(height: 14),

          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: palette.cardElevated,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: palette.border),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'CURRENT STOCK',
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                          color: palette.textMuted,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '$currentStock ${product.uom}',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: palette.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: accentBg,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '$deltaText ${product.uom}',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: accentColor,
                        ),
                      ),
                      const SizedBox(width: 3),
                      Icon(
                        Icons.arrow_forward_rounded,
                        size: 13,
                        color: accentColor,
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        'AFTER APPROVAL',
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                          color: palette.textMuted,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '$projectedStock ${product.uom}',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: projectedStock < 0
                              ? palette.rosePillText
                              : (projectedStock <= product.minReorderLevel
                              ? palette.amberPillText
                              : palette.emeraldPillText),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 14),
          _buildVerifyRow(palette, 'SKU Code', product.skuCode, bold: true),
          _buildVerifyRow(palette, 'Product', product.productName),
          _buildVerifyRow(
            palette,
            'Location',
            '${product.warehouseName} (${product.binCode})',
          ),
          if (linkedProj != null)
            _buildVerifyRow(
              palette,
              'Linked Project',
              '${linkedProj.projectCode} — ${linkedProj.name}',
              valueColor: InvPalette.primaryIndigo,
              bold: true,
            ),
          _buildVerifyRow(
            palette,
            'Estimated Valuation',
            InvFormatters.formatInrFull(estValue),
            bold: true,
          ),

          if (hasError) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: palette.rosePillBg,
                borderRadius: BorderRadius.circular(9),
                border: Border.all(
                  color: palette.rosePillText.withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.block_rounded,
                    size: 17,
                    color: palette.rosePillText,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      errorBanner,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: palette.rosePillText,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ===========================================================================
  // RIGHT COLUMN BOTTOM: RECENT REQUESTS QUEUE
  // ===========================================================================
  Widget _buildRecentRequestsCard({required InvPalette palette}) {
    final pendingCount = _service.pendingStockRequestCount;
    final recentRequests = _service.stockRequests.take(5).toList();

    return BentoCard(
      palette: palette,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'Recent Requests',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: palette.textPrimary,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: () => _service.navigateToTab(9),
                icon: const Icon(Icons.pending_actions_rounded, size: 15),
                label: Text(
                  pendingCount > 0 ? 'Pending ($pendingCount)' : 'View All',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (recentRequests.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 12),
              decoration: BoxDecoration(
                color: palette.cardElevated,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: palette.border),
              ),
              child: Text(
                'No issue, adjustment, or material requests submitted yet.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12.5, color: palette.textSecondary),
              ),
            )
          else
            ...recentRequests.map((req) {
              final bool isMatReq =
                  req.type == StockRequestType.materialRequest;
              final int delta = req.signedStockDelta;
              final bool isPositive = delta > 0;
              final Color qtyColor = isMatReq
                  ? ErpColors.sky
                  : (isPositive
                  ? palette.emeraldPillText
                  : (req.type == StockRequestType.damageAdjustment
                  ? palette.amberPillText
                  : palette.rosePillText));
              final String qtyLabel = isMatReq
                  ? 'Req ${req.quantity} ${req.uom}'
                  : (isPositive ? '+$delta ${req.uom}' : '$delta ${req.uom}');

              final (Color sText, Color sBg, String sLabel) =
              switch (req.status) {
                StockApprovalStatus.pending => (
                palette.amberPillText,
                palette.amberPillBg,
                'Pending',
                ),
                StockApprovalStatus.approved => isMatReq
                    ? (ErpColors.sky, ErpColors.skySoft, 'Sent to PO')
                    : (
                palette.emeraldPillText,
                palette.emeraldPillBg,
                'Approved',
                ),
                StockApprovalStatus.rejected => (
                palette.rosePillText,
                palette.rosePillBg,
                'Rejected',
                ),
              };

              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: palette.cardElevated,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: palette.border),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${req.voucherNo} • ${req.productName}',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: palette.textPrimary,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${req.typeLabel} • ${req.requestedBy}',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: palette.textSecondary,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          qtyLabel,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: qtyColor,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: sBg,
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Text(
                            sLabel,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: sText,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  // ===========================================================================
  // AUTOCOMPLETE WIDGETS (SKU & PROJECT)
  // ===========================================================================
  Widget _buildProductSearchAutocomplete({
    required InvPalette palette,
    required ProductModel? selectedProduct,
    required TextEditingController controller,
    required FocusNode focusNode,
    required String labelText,
    required ValueChanged<ProductModel> onProductSelected,
    required VoidCallback onProductCleared,
    List<ProductModel>? availableProducts,
    String? hintText,
    int Function(ProductModel)? projectIssuedQtyBuilder,
  }) {
    final products = availableProducts ?? _service.products;
    final selectedDisplay =
    selectedProduct != null ? _formatProductDisplay(selectedProduct) : '';

    return LayoutBuilder(
      builder: (context, constraints) {
        return RawAutocomplete<ProductModel>(
          textEditingController: controller,
          focusNode: focusNode,
          displayStringForOption: _formatProductDisplay,
          optionsBuilder: (TextEditingValue textEditingValue) {
            final query = textEditingValue.text.trim().toLowerCase();
            if (query.isEmpty ||
                (selectedDisplay.isNotEmpty &&
                    query == selectedDisplay.toLowerCase())) {
              return products;
            }
            return products.where((p) {
              return p.skuCode.toLowerCase().contains(query) ||
                  p.productName.toLowerCase().contains(query) ||
                  p.binCode.toLowerCase().contains(query) ||
                  p.warehouseName.toLowerCase().contains(query) ||
                  p.category.toLowerCase().contains(query);
            });
          },
          onSelected: onProductSelected,
          fieldViewBuilder: (
              context,
              textEditingController,
              fieldFocusNode,
              onFieldSubmitted,
              ) {
            return TextFormField(
              controller: textEditingController,
              focusNode: fieldFocusNode,
              onChanged: (val) {
                if (selectedProduct != null &&
                    val.trim().toLowerCase() != selectedDisplay.toLowerCase()) {
                  onProductCleared();
                } else {
                  setState(() {});
                }
              },
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: palette.textPrimary,
              ),
              decoration: _inputDeco(
                palette,
                label: labelText,
                hint: hintText ??
                    'Search by SKU code, product name, bin or warehouse...',
                prefixIcon: Icon(
                  Icons.search_rounded,
                  size: 18,
                  color: palette.textSecondary,
                ),
                suffixIcon: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (textEditingController.text.isNotEmpty)
                      IconButton(
                        tooltip: 'Clear & search SKU',
                        icon: Icon(
                          Icons.close_rounded,
                          size: 17,
                          color: palette.textSecondary,
                        ),
                        onPressed: () {
                          textEditingController.clear();
                          onProductCleared();
                          fieldFocusNode.requestFocus();
                        },
                      ),
                    Icon(
                      Icons.arrow_drop_down_rounded,
                      color: palette.textSecondary,
                    ),
                    const SizedBox(width: 6),
                  ],
                ),
              ),
            );
          },
          optionsViewBuilder: (context, onSelected, options) {
            return Align(
              alignment: Alignment.topLeft,
              child: Material(
                elevation: 8,
                color: palette.cardBg,
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  width: constraints.maxWidth,
                  constraints: const BoxConstraints(maxHeight: 260),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: palette.border),
                  ),
                  child: ListView.separated(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    shrinkWrap: true,
                    itemCount: options.length,
                    separatorBuilder: (_, __) =>
                        Divider(height: 1, color: palette.border),
                    itemBuilder: (context, index) {
                      final p = options.elementAt(index);
                      final bool isSelected =
                          selectedProduct != null && p.id == selectedProduct.id;
                      final int? projectIssuedQty =
                      projectIssuedQtyBuilder != null
                          ? projectIssuedQtyBuilder(p)
                          : null;
                      final Color stockColor = p.currentStock <= 0
                          ? palette.rosePillText
                          : (p.currentStock <= p.minReorderLevel
                          ? palette.amberPillText
                          : palette.emeraldPillText);

                      return ListTile(
                        dense: true,
                        selected: isSelected,
                        selectedTileColor:
                        InvPalette.primaryIndigo.withValues(alpha: 0.08),
                        title: Text(
                          '${p.skuCode} — ${p.productName}',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: isSelected
                                ? InvPalette.primaryIndigo
                                : palette.textPrimary,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          projectIssuedQty != null
                              ? 'Issued to Project: $projectIssuedQty ${p.uom} • ${p.warehouseName} (${p.binCode})'
                              : '${p.warehouseName} • Bin: ${p.binCode}',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: palette.textSecondary,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: stockColor.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '${p.currentStock} ${p.uom}',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: stockColor,
                            ),
                          ),
                        ),
                        onTap: () => onSelected(p),
                      );
                    },
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildProjectSearchAutocomplete({
    required BuildContext context,
    required InvPalette palette,
    required String label,
    required String? selectedProjectId,
    required TextEditingController controller,
    required FocusNode focusNode,
    required ValueChanged<ProjectModel?> onProjectChanged,
    bool showAddButton = false,
    _OperationMode targetMode = _OperationMode.materialIssue,
  }) {
    final projects = _projectService.projects;
    final ProjectModel? selectedProj =
    _projectService.findById(selectedProjectId);
    final String selectedDisplay =
    selectedProj != null ? _formatProjectDisplay(selectedProj) : '';

    final Widget searchField = LayoutBuilder(
      builder: (context, constraints) {
        return RawAutocomplete<ProjectModel>(
          textEditingController: controller,
          focusNode: focusNode,
          displayStringForOption: _formatProjectDisplay,
          optionsBuilder: (TextEditingValue textEditingValue) {
            final query = textEditingValue.text.trim().toLowerCase();
            if (query.isEmpty ||
                (selectedDisplay.isNotEmpty &&
                    query == selectedDisplay.toLowerCase())) {
              return projects;
            }
            return projects.where((p) {
              return p.projectCode.toLowerCase().contains(query) ||
                  p.name.toLowerCase().contains(query) ||
                  p.clientOrSite.toLowerCase().contains(query) ||
                  p.managerName.toLowerCase().contains(query);
            });
          },
          onSelected: (proj) {
            controller.text = _formatProjectDisplay(proj);
            onProjectChanged(proj);
            focusNode.unfocus();
          },
          fieldViewBuilder: (
              context,
              textEditingController,
              fieldFocusNode,
              onFieldSubmitted,
              ) {
            return TextFormField(
              controller: textEditingController,
              focusNode: fieldFocusNode,
              onChanged: (val) {
                if (selectedProjectId != null &&
                    val.trim().toLowerCase() != selectedDisplay.toLowerCase()) {
                  onProjectChanged(null);
                } else {
                  setState(() {});
                }
              },
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: palette.textPrimary,
              ),
              decoration: _inputDeco(
                palette,
                label: label,
                hint: projects.isEmpty
                    ? 'No projects yet...'
                    : 'Search project code, name or site...',
                prefixIcon: Icon(
                  Icons.search_rounded,
                  size: 18,
                  color: palette.textSecondary,
                ),
                suffixIcon: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (textEditingController.text.isNotEmpty)
                      IconButton(
                        tooltip: 'Clear project',
                        icon: Icon(
                          Icons.close_rounded,
                          size: 16,
                          color: palette.textSecondary,
                        ),
                        onPressed: () {
                          textEditingController.clear();
                          onProjectChanged(null);
                          fieldFocusNode.requestFocus();
                        },
                      ),
                    Icon(
                      Icons.arrow_drop_down_rounded,
                      color: palette.textSecondary,
                    ),
                    const SizedBox(width: 4),
                  ],
                ),
              ),
            );
          },
          optionsViewBuilder: (context, onSelected, options) {
            return Align(
              alignment: Alignment.topLeft,
              child: Material(
                elevation: 8,
                color: palette.cardBg,
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  width: constraints.maxWidth,
                  constraints: const BoxConstraints(maxHeight: 240),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: palette.border),
                  ),
                  child: ListView.separated(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    shrinkWrap: true,
                    itemCount: options.length,
                    separatorBuilder: (_, __) =>
                        Divider(height: 1, color: palette.border),
                    itemBuilder: (context, index) {
                      final p = options.elementAt(index);
                      final bool isSelected = p.id == selectedProjectId;
                      return ListTile(
                        dense: true,
                        selected: isSelected,
                        selectedTileColor:
                        InvPalette.primaryIndigo.withValues(alpha: 0.08),
                        title: Text(
                          '${p.projectCode} — ${p.name}',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: isSelected
                                ? InvPalette.primaryIndigo
                                : palette.textPrimary,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          '${p.clientOrSite} • Lead: ${p.managerName}',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: palette.textSecondary,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        onTap: () => onSelected(p),
                      );
                    },
                  ),
                ),
              ),
            );
          },
        );
      },
    );

    if (!showAddButton) return searchField;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: searchField),
        const SizedBox(width: 8),
        Tooltip(
          message: 'Add New Project',
          child: SizedBox(
            height: 48,
            width: 46,
            child: Material(
              color: InvPalette.primaryIndigoSoft,
              borderRadius: BorderRadius.circular(10),
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => _openQuickAddProject(context, targetMode),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: InvPalette.primaryIndigo.withValues(alpha: 0.35),
                    ),
                  ),
                  child: const Icon(
                    Icons.add_rounded,
                    size: 22,
                    color: InvPalette.primaryIndigo,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildVerifyRow(
      InvPalette palette,
      String label,
      String value, {
        Color? valueColor,
        bool bold = false,
      }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Text(
              label,
              style: TextStyle(fontSize: 12.5, color: palette.textSecondary),
            ),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(
                fontSize: 13,
                fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
                color: valueColor ?? palette.textPrimary,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}