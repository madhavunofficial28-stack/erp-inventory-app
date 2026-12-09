import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import '../../06_inventory_module/models/inventory_models.dart';
import '../../06_inventory_module/services/inventory_service.dart';
import '../models/purchase_models.dart';
import '../services/purchase_excel_report_service.dart';
import '../services/purchase_service.dart';
import '../theme/purchase_theme.dart';
import 'purchase_requisition_screen.dart';
import 'purchase_orders_screen.dart';
import 'accounts_action_screen.dart';
import 'vendor_master_screen.dart';

/// Main Plug-and-Play Entry Widget for the Purchase Module.
/// Matches InventoryHubScreen's exact Bento UI, Launcher Grid & Dark/Light Theme.
class PurchaseHubScreen extends StatefulWidget {
  final String? apiBaseUrl;
  final String? authToken;

  const PurchaseHubScreen({
    super.key,
    this.apiBaseUrl,
    this.authToken,
  });

  @override
  State<PurchaseHubScreen> createState() => _PurchaseHubScreenState();
}

class _PurchaseHubScreenState extends State<PurchaseHubScreen> {
  final PurchaseService _service = PurchaseService.instance;
  final TextEditingController _searchCtrl = TextEditingController();

  bool _showLauncherHub = true;
  bool _isMobileHeaderVisible = true;

  // MIS Dashboard Excel Report Export State
  String _reportPeriod = 'Monthly'; // Weekly | Monthly | Yearly
  int _reportMonth = DateTime.now().month;
  int _reportYear = DateTime.now().year;
  String _reportScope =
      'All'; // All | Purchase Requisition | Purchase Orders | Action Screen
  bool _isExportingExcel = false;

  static const List<String> _monthNames = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  @override
  void initState() {
    super.initState();
    _service.addListener(_onServiceChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _syncWithBackend();
    });
  }

  Future<void> _syncWithBackend() async {
    await InventoryService.instance.configureAndSync(
      apiBaseUrl: widget.apiBaseUrl,
      authToken: widget.authToken,
    );
    await _service.syncFromBackend();
  }

  void _onServiceChanged() {
    if (_searchCtrl.text != _service.globalSearchQuery) {
      _searchCtrl.text = _service.globalSearchQuery;
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _service.removeListener(_onServiceChanged);
    _searchCtrl.dispose();
    super.dispose();
  }

  void _openModule(int tabIndex) {
    _service.navigateToTab(tabIndex);
    setState(() {
      _showLauncherHub = false;
      _isMobileHeaderVisible = true;
    });
  }

  /// Returns all incoming Purchase Requisitions created today (local time),
  /// with Pending items prioritized at the top and newest first.
  List<ProductRequestModel> _getTodayNewRequests() {
    final now = DateTime.now();
    final todayList = _service.inventoryRequests.where((r) {
      final dt = r.createdAt.toLocal();
      return dt.year == now.year &&
          dt.month == now.month &&
          dt.day == now.day;
    }).toList();

    todayList.sort((a, b) {
      final aPending = a.status == RequestStatus.pending ? 0 : 1;
      final bPending = b.status == RequestStatus.pending ? 0 : 1;
      if (aPending != bPending) return aPending.compareTo(bPending);
      return b.createdAt.compareTo(a.createdAt);
    });
    return todayList;
  }

  static String _formatTime12h(DateTime dt) {
    final local = dt.toLocal();
    final hour12 = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final minute = local.minute.toString().padLeft(2, '0');
    final period = local.hour >= 12 ? 'PM' : 'AM';
    return '$hour12:$minute $period';
  }

  static String _formatTodayHeaderDate(DateTime dt) {
    final d = dt.day.toString().padLeft(2, '0');
    return '$d ${_monthNames[dt.month - 1]} ${dt.year}';
  }

  Widget _buildNotificationBellButton(
      BuildContext context,
      InvPalette palette, {
        required bool isHubStyle,
      }) {
    final todayReqs = _getTodayNewRequests();
    final int pendingTodayCount =
        todayReqs.where((r) => r.status == RequestStatus.pending).length;
    final bool hasAlert = pendingTodayCount > 0;
    final String badgeText =
    pendingTodayCount > 99 ? '99+' : '$pendingTodayCount';

    return Tooltip(
      message: hasAlert
          ? '$pendingTodayCount new request(s) today'
          : "Today's New Requests",
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          IconButton(
            onPressed: () => _showTodayNotificationsPanel(context),
            style: IconButton.styleFrom(
              backgroundColor:
              isHubStyle ? palette.cardBg : palette.cardElevated,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(
                  isHubStyle ? ErpRadius.md : 9,
                ),
                side: BorderSide(
                  color: hasAlert
                      ? InvPalette.primaryIndigo.withValues(alpha: 0.45)
                      : palette.border,
                ),
              ),
            ),
            icon: Icon(
              hasAlert
                  ? Icons.notifications_active_outlined
                  : Icons.notifications_none_rounded,
              size: 19,
              color:
              hasAlert ? InvPalette.primaryIndigo : palette.textPrimary,
            ),
          ),
          if (hasAlert)
            Positioned(
              right: -3,
              top: -3,
              child: IgnorePointer(
                child: Container(
                  constraints: const BoxConstraints(
                    minWidth: 18,
                    minHeight: 18,
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 4.5),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: palette.rosePillText,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: palette.cardBg,
                      width: 1.5,
                    ),
                  ),
                  child: Text(
                    badgeText,
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                      height: 1.1,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  void _showTodayNotificationsPanel(BuildContext context) {
    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: "Today's Notifications",
      barrierColor: Colors.black.withValues(alpha: 0.28),
      transitionDuration: const Duration(milliseconds: 200),
      pageBuilder: (dialogCtx, _, __) {
        return AnimatedBuilder(
          animation: _service,
          builder: (ctx, _) {
            final palette = _service.palette;
            final todayReqs = _getTodayNewRequests();
            final int pendingToday = todayReqs
                .where((r) => r.status == RequestStatus.pending)
                .length;
            final screenW = MediaQuery.of(ctx).size.width;
            final bool isMobile = screenW < 600;
            final double panelWidth =
            isMobile ? screenW - 24 : 420;

            return SafeArea(
              child: Align(
                alignment: isMobile ? Alignment.topCenter : Alignment.topRight,
                child: Padding(
                  padding: EdgeInsets.only(
                    top: isMobile ? 16 : 68,
                    right: isMobile ? 12 : 28,
                    left: isMobile ? 12 : 0,
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: Container(
                      width: panelWidth,
                      constraints: const BoxConstraints(maxHeight: 520),
                      decoration: BoxDecoration(
                        color: palette.cardBg,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: palette.border),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.16),
                            blurRadius: 28,
                            offset: const Offset(0, 12),
                          ),
                        ],
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Panel Header
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 14, 10, 12),
                            child: Row(
                              children: [
                                Container(
                                  width: 36,
                                  height: 36,
                                  decoration: BoxDecoration(
                                    color: InvPalette.primaryIndigoSoft,
                                    borderRadius: BorderRadius.circular(9),
                                  ),
                                  child: const Icon(
                                    Icons.notifications_active_outlined,
                                    size: 19,
                                    color: InvPalette.primaryIndigo,
                                  ),
                                ),
                                const SizedBox(width: 11),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                    CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        "Today's New Requests",
                                        style: TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w800,
                                          color: palette.textPrimary,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${_formatTodayHeaderDate(DateTime.now())} • $pendingToday Pending (${todayReqs.length} Total Today)',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w600,
                                          color: palette.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  onPressed: () => Navigator.pop(dialogCtx),
                                  icon: Icon(
                                    Icons.close_rounded,
                                    size: 19,
                                    color: palette.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Divider(height: 1, color: palette.border),

                          // Notification Items List
                          if (todayReqs.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 24,
                                vertical: 38,
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.notifications_off_outlined,
                                    size: 38,
                                    color: palette.textMuted,
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    'No new requests today',
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                      color: palette.textPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'All new purchase requisitions raised today will appear here.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: palette.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            )
                          else
                            Flexible(
                              child: ListView.separated(
                                shrinkWrap: true,
                                padding: const EdgeInsets.all(12),
                                itemCount: todayReqs.length,
                                separatorBuilder: (_, __) =>
                                const SizedBox(height: 8),
                                itemBuilder: (_, index) {
                                  final req = todayReqs[index];
                                  final bool isPending =
                                      req.status == RequestStatus.pending;

                                  final Color prioText = switch (req.priority) {
                                    RequestPriority.critical =>
                                    palette.rosePillText,
                                    RequestPriority.urgent =>
                                    palette.amberPillText,
                                    RequestPriority.normal =>
                                    InvPalette.primaryIndigo,
                                  };
                                  final Color prioBg = switch (req.priority) {
                                    RequestPriority.critical =>
                                    palette.rosePillBg,
                                    RequestPriority.urgent =>
                                    palette.amberPillBg,
                                    RequestPriority.normal =>
                                    InvPalette.primaryIndigoSoft,
                                  };
                                  final String prioLabel =
                                  switch (req.priority) {
                                    RequestPriority.critical => 'CRITICAL',
                                    RequestPriority.urgent => 'URGENT',
                                    RequestPriority.normal => 'NORMAL',
                                  };

                                  final String statusLabel =
                                  switch (req.status) {
                                    RequestStatus.pending => 'Pending',
                                    RequestStatus.poCreated => 'Sent to PO',
                                    RequestStatus.received => 'Received',
                                    RequestStatus.rejected => 'Rejected',
                                  };
                                  final Color statusColor =
                                  switch (req.status) {
                                    RequestStatus.pending =>
                                    palette.amberPillText,
                                    RequestStatus.poCreated =>
                                    InvPalette.primaryIndigo,
                                    RequestStatus.received =>
                                    palette.emeraldPillText,
                                    RequestStatus.rejected =>
                                    palette.rosePillText,
                                  };
                                  final Color statusBg = switch (req.status) {
                                    RequestStatus.pending =>
                                    palette.amberPillBg,
                                    RequestStatus.poCreated =>
                                    InvPalette.primaryIndigoSoft,
                                    RequestStatus.received =>
                                    palette.emeraldPillBg,
                                    RequestStatus.rejected =>
                                    palette.rosePillBg,
                                  };

                                  return Material(
                                    color: palette.cardElevated,
                                    borderRadius: BorderRadius.circular(11),
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(11),
                                      onTap: () {
                                        Navigator.pop(dialogCtx);
                                        _openModule(1);
                                      },
                                      child: Container(
                                        padding: const EdgeInsets.all(12),
                                        decoration: BoxDecoration(
                                          borderRadius:
                                          BorderRadius.circular(11),
                                          border: Border.all(
                                            color: isPending
                                                ? InvPalette.primaryIndigo
                                                .withValues(alpha: 0.35)
                                                : palette.border,
                                          ),
                                        ),
                                        child: Column(
                                          crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                if (isPending) ...[
                                                  Container(
                                                    width: 7,
                                                    height: 7,
                                                    decoration: const BoxDecoration(
                                                      color: InvPalette
                                                          .primaryIndigo,
                                                      shape: BoxShape.circle,
                                                    ),
                                                  ),
                                                  const SizedBox(width: 6),
                                                ],
                                                Text(
                                                  req.requestNo,
                                                  style: const TextStyle(
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w800,
                                                    color: InvPalette
                                                        .primaryIndigo,
                                                  ),
                                                ),
                                                const SizedBox(width: 6),
                                                Container(
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                    horizontal: 6,
                                                    vertical: 2,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: prioBg,
                                                    borderRadius:
                                                    BorderRadius.circular(
                                                        5),
                                                  ),
                                                  child: Text(
                                                    prioLabel,
                                                    style: TextStyle(
                                                      fontSize: 9.5,
                                                      fontWeight:
                                                      FontWeight.w800,
                                                      color: prioText,
                                                    ),
                                                  ),
                                                ),
                                                const Spacer(),
                                                Text(
                                                  _formatTime12h(req.createdAt),
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w600,
                                                    color: palette.textMuted,
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 6),
                                            Text(
                                              req.productName,
                                              style: TextStyle(
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w700,
                                                color: palette.textPrimary,
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                            const SizedBox(height: 3),
                                            Text(
                                              '${req.skuCode} • Qty: ${req.requestedQty} ${req.uom} • ${req.warehouseName}',
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                color: palette.textSecondary,
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                            const SizedBox(height: 8),
                                            Row(
                                              mainAxisAlignment:
                                              MainAxisAlignment
                                                  .spaceBetween,
                                              children: [
                                                Expanded(
                                                  child: Text(
                                                    'By: ${req.requestedBy}',
                                                    style: TextStyle(
                                                      fontSize: 11,
                                                      fontWeight:
                                                      FontWeight.w600,
                                                      color: palette.textMuted,
                                                    ),
                                                    overflow:
                                                    TextOverflow.ellipsis,
                                                  ),
                                                ),
                                                Container(
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                    horizontal: 8,
                                                    vertical: 2.5,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: statusBg,
                                                    borderRadius:
                                                    BorderRadius.circular(
                                                        12),
                                                  ),
                                                  child: Text(
                                                    statusLabel,
                                                    style: TextStyle(
                                                      fontSize: 10.5,
                                                      fontWeight:
                                                      FontWeight.w700,
                                                      color: statusColor,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),

                          Divider(height: 1, color: palette.border),

                          // Panel Footer Action
                          Padding(
                            padding: const EdgeInsets.all(12),
                            child: SizedBox(
                              height: 38,
                              child: ElevatedButton.icon(
                                onPressed: () {
                                  Navigator.pop(dialogCtx);
                                  _openModule(1);
                                },
                                icon: const Icon(
                                  Icons.assignment_outlined,
                                  size: 16,
                                ),
                                label: const Text(
                                  'Open Purchase Requisition',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: InvPalette.primaryIndigo,
                                  foregroundColor: Colors.white,
                                  elevation: 0,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(9),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
      transitionBuilder: (ctx, anim, _, child) {
        final curved = CurvedAnimation(
          parent: anim,
          curve: Curves.easeOutCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, -0.04),
              end: Offset.zero,
            ).animate(curved),
            child: child,
          ),
        );
      },
    );
  }

  List<int> _getReportYearOptions() {
    final nowYear = DateTime.now().year;
    final years = <int>{
      nowYear - 2,
      nowYear - 1,
      nowYear,
      nowYear + 1,
      ..._service.purchaseOrders.map((o) => o.createdAt.year),
      ..._service.inventoryRequests.map((r) => r.createdAt.year),
    }.toList()
      ..sort();
    return years;
  }

  Future<void> _handleExcelExport(BuildContext context) async {
    if (_isExportingExcel) return;
    setState(() => _isExportingExcel = true);

    final result = await PurchaseExcelReportService.exportPurchaseReport(
      service: _service,
      period: _reportPeriod,
      month: _reportMonth,
      year: _reportYear,
      scope: _reportScope,
    );

    if (!mounted) return;
    setState(() => _isExportingExcel = false);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(result.message),
        backgroundColor:
        result.success ? InvPalette.emeraldText : InvPalette.roseText,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = _service.palette;

    return PopScope(
      canPop: _showLauncherHub,
      onPopInvokedWithResult: (bool didPop, dynamic result) {
        if (didPop) return;
        if (!_showLauncherHub) {
          setState(() {
            _showLauncherHub = true;
            _isMobileHeaderVisible = true;
          });
        }
      },
      child: SizedBox.expand(
        child: Material(
          color: palette.canvasBg,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final double width = constraints.maxWidth;
              final bool isDesktop = width >= 1100;
              final bool isMobile = width < 600;

              if (_showLauncherHub) {
                return _buildModuleLauncherHub(
                  context,
                  palette: palette,
                  isMobile: isMobile,
                );
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ClipRect(
                    child: AnimatedAlign(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      alignment: Alignment.bottomCenter,
                      heightFactor:
                      (!isMobile || _isMobileHeaderVisible) ? 1.0 : 0.0,
                      child: _buildStickyCommandHeader(
                        context,
                        palette: palette,
                        isDesktop: isDesktop,
                        isMobile: isMobile,
                      ),
                    ),
                  ),
                  Expanded(
                    child: NotificationListener<UserScrollNotification>(
                      onNotification: (notification) {
                        if (!isMobile ||
                            notification.metrics.axis != Axis.vertical) {
                          return false;
                        }
                        if (notification.direction == ScrollDirection.reverse &&
                            _isMobileHeaderVisible) {
                          setState(() => _isMobileHeaderVisible = false);
                        } else if (notification.direction ==
                            ScrollDirection.forward &&
                            !_isMobileHeaderVisible) {
                          setState(() => _isMobileHeaderVisible = true);
                        }
                        return false;
                      },
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 220),
                        switchInCurve: Curves.easeOutCubic,
                        layoutBuilder: (
                            Widget? currentChild,
                            List<Widget> previousChildren,
                            ) {
                          return Stack(
                            alignment: Alignment.topCenter,
                            fit: StackFit.expand,
                            children: <Widget>[
                              ...previousChildren,
                              if (currentChild != null) currentChild,
                            ],
                          );
                        },
                        child: KeyedSubtree(
                          key: ValueKey<int>(_service.activeTabIndex),
                          child: _buildActiveSubModule(
                            context,
                            palette: palette,
                            isMobile: isMobile,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  // ==========================================================================
  // ENTRY VIEW: PURCHASE MANAGEMENT LAUNCHER GRID (UNIFIED EMERALD/TEAL THEME)
  // ==========================================================================
  Widget _buildModuleLauncherHub(
      BuildContext context, {
        required InvPalette palette,
        required bool isMobile,
      }) {
    final bool isDark = _service.isDarkMode;
    final summary = _service.getDashboardSummary();
    final int waitingDeliveryCount = _service.purchaseOrders
        .where((o) =>
    !o.isReceivedInInventory &&
        !o.isRejectedByInventory &&
        o.approvalStatus != AccountsApprovalStatus.rejected)
        .length;

    final dashboardModule = _PurchaseLauncherItem(
      tabIndex: 0,
      title: 'Purchase MIS Dashboard',
      subtitle: 'Spend overview, Excel reports & order pipeline',
      icon: Icons.auto_graph_rounded,
      accentColor: ErpColors.teal,
      badgeText: waitingDeliveryCount > 0
          ? '$waitingDeliveryCount Waiting Delivery'
          : 'All Clear',
    );

    final List<_PurchaseLauncherItem> gridModules = [
      _PurchaseLauncherItem(
        tabIndex: 1,
        title: 'Purchase Requisition',
        subtitle: 'Incoming Inventory requests & low-stock alerts',
        icon: Icons.assignment_outlined,
        accentColor: ErpColors.teal,
        badgeText: '${summary.pendingRequisitions} Pending',
      ),
      _PurchaseLauncherItem(
        tabIndex: 2,
        title: 'Purchase Orders',
        subtitle: 'POP & online pricing, store/link & total cost',
        icon: Icons.shopping_bag_outlined,
        accentColor: ErpColors.teal,
        badgeText: '${_service.purchaseOrders.length} Orders',
      ),
      _PurchaseLauncherItem(
        tabIndex: 3,
        title: 'Action',
        subtitle: 'Order status, vendor/link details & inventory tracking',
        icon: Icons.verified_user_outlined,
        accentColor: ErpColors.teal,
        badgeText: '$waitingDeliveryCount Waiting',
      ),
      _PurchaseLauncherItem(
        tabIndex: 4,
        title: 'Vendor Master',
        subtitle: 'Suppliers directory, GSTIN & payment terms',
        icon: Icons.storefront_outlined,
        accentColor: ErpColors.teal,
        badgeText: '${summary.activeVendors} Vendors',
      ),
    ];

    return SingleChildScrollView(
      padding: EdgeInsets.all(isMobile ? 16 : 28),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1120),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      'Purchase Management',
                      style: TextStyle(
                        fontSize: isMobile ? 20 : 24,
                        fontWeight: FontWeight.w800,
                        color: palette.textPrimary,
                        letterSpacing: -0.4,
                      ),
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _buildNotificationBellButton(
                        context,
                        palette,
                        isHubStyle: true,
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        tooltip: 'Sync with MySQL Backend',
                        onPressed: _service.isSyncing ? null : _syncWithBackend,
                        style: IconButton.styleFrom(
                          backgroundColor: palette.cardBg,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(ErpRadius.md),
                            side: BorderSide(color: palette.border),
                          ),
                        ),
                        icon: _service.isSyncing
                            ? SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: palette.textPrimary,
                          ),
                        )
                            : Icon(
                          Icons.sync_rounded,
                          size: 18,
                          color: palette.textPrimary,
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        tooltip: isDark
                            ? 'Switch to Light Mode'
                            : 'Switch to Dark Mode',
                        onPressed: _service.toggleTheme,
                        style: IconButton.styleFrom(
                          backgroundColor: palette.cardBg,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(ErpRadius.md),
                            side: BorderSide(color: palette.border),
                          ),
                        ),
                        icon: Icon(
                          isDark
                              ? Icons.light_mode_outlined
                              : Icons.dark_mode_outlined,
                          size: 18,
                          color: palette.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 22),
              _PurchaseLauncherCard(
                item: dashboardModule,
                isDark: isDark,
                palette: palette,
                isFeatured: true,
                onTap: () => _openModule(dashboardModule.tabIndex),
              ),
              const SizedBox(height: 16),
              LayoutBuilder(
                builder: (context, box) {
                  final int cols = box.maxWidth < 620 ? 1 : 2;
                  const double gap = 16.0;
                  final double cardW =
                      (box.maxWidth - (gap * (cols - 1))) / cols;

                  return Wrap(
                    spacing: gap,
                    runSpacing: gap,
                    children: gridModules.map((item) {
                      return SizedBox(
                        width: cardW,
                        child: _PurchaseLauncherCard(
                          item: item,
                          isDark: isDark,
                          palette: palette,
                          onTap: () => _openModule(item.tabIndex),
                        ),
                      );
                    }).toList(),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ==========================================================================
  // STICKY COMMAND HEADER
  // ==========================================================================
  Widget _buildStickyCommandHeader(
      BuildContext context, {
        required InvPalette palette,
        required bool isDesktop,
        required bool isMobile,
      }) {
    const titles = [
      (
      title: 'Purchase MIS Dashboard',
      subtitle: 'Spend overview, Excel reports & order pipeline',
      ),
      (
      title: 'Purchase Requisition',
      subtitle: 'Incoming Inventory requests & low-stock alerts',
      ),
      (
      title: 'Purchase Orders',
      subtitle: 'POP & online pricing, store/link & total cost',
      ),
      (
      title: 'Action',
      subtitle: 'Order status, vendor/link details & inventory tracking',
      ),
      (
      title: 'Vendor Master',
      subtitle: 'Suppliers directory, GSTIN & payment terms',
      ),
    ];

    final idx = _service.activeTabIndex.clamp(0, titles.length - 1);
    final active = titles[idx];

    final bool showSearch = idx != 0;
    final bool showNewPurchase = idx == 0 || idx == 2;
    final bool showAddVendor = idx == 4;

    final Widget leftSection = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!isMobile) ...[
          OutlinedButton.icon(
            onPressed: () => setState(() => _showLauncherHub = true),
            icon: const Icon(Icons.arrow_back_rounded, size: 16),
            label: const Text('All Modules'),
            style: OutlinedButton.styleFrom(
              foregroundColor: palette.textPrimary,
              backgroundColor: palette.cardElevated,
              side: BorderSide(color: palette.border),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(9),
              ),
            ),
          ),
          const SizedBox(width: 13),
        ],
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                active.title,
                style: TextStyle(
                  fontSize: isMobile ? 17.5 : 19.5,
                  fontWeight: FontWeight.w800,
                  color: palette.textPrimary,
                  letterSpacing: -0.4,
                ),
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 2),
              Text(
                active.subtitle,
                style: TextStyle(fontSize: 12, color: palette.textSecondary),
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ],
    );

    final Widget searchBar = !showSearch
        ? const SizedBox.shrink()
        : SizedBox(
      width: isMobile ? double.infinity : 280,
      height: 38,
      child: TextField(
        controller: _searchCtrl,
        onChanged: _service.setGlobalSearch,
        style: TextStyle(fontSize: 13, color: palette.textPrimary),
        decoration: InputDecoration(
          hintText: 'Search PO, SKU, vendor...',
          hintStyle: TextStyle(fontSize: 12.5, color: palette.textMuted),
          prefixIcon: Icon(
            Icons.search_rounded,
            size: 18,
            color: palette.textSecondary,
          ),
          suffixIcon: _service.globalSearchQuery.isNotEmpty
              ? IconButton(
            icon: Icon(
              Icons.close_rounded,
              size: 15,
              color: palette.textSecondary,
            ),
            onPressed: () {
              _searchCtrl.clear();
              _service.setGlobalSearch('');
            },
          )
              : null,
          filled: true,
          fillColor: palette.cardElevated,
          contentPadding: EdgeInsets.zero,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(9),
            borderSide: BorderSide(color: palette.border),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(9),
            borderSide: BorderSide(color: palette.border),
          ),
        ),
      ),
    );

    final Widget rightActions = Wrap(
      alignment: WrapAlignment.end,
      spacing: 9,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (showNewPurchase)
          _buildActionBtn(
            label: '+ New Purchase',
            icon: Icons.add_shopping_cart_rounded,
            bgColor: InvPalette.primaryIndigo,
            textColor: Colors.white,
            onTap: () => PurchaseOrdersScreen.showCreateOrderModal(
              context,
              _service,
            ),
          ),
        if (showAddVendor)
          _buildActionBtn(
            label: '+ Add Vendor',
            icon: Icons.store_outlined,
            bgColor: InvPalette.primaryIndigo,
            textColor: Colors.white,
            onTap: () => VendorMasterScreen.showVendorFormModal(
              context,
              _service,
            ),
          ),
        _buildNotificationBellButton(
          context,
          palette,
          isHubStyle: false,
        ),
        IconButton(
          tooltip: 'Sync with MySQL Backend',
          onPressed: _service.isSyncing ? null : _syncWithBackend,
          style: IconButton.styleFrom(
            backgroundColor: palette.cardElevated,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(9),
              side: BorderSide(color: palette.border),
            ),
          ),
          icon: _service.isSyncing
              ? SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: palette.textPrimary,
            ),
          )
              : Icon(
            Icons.sync_rounded,
            size: 18,
            color: palette.textPrimary,
          ),
        ),
        IconButton(
          tooltip: _service.isDarkMode
              ? 'Switch to Light Mode'
              : 'Switch to Dark Mode',
          onPressed: _service.toggleTheme,
          style: IconButton.styleFrom(
            backgroundColor: palette.cardElevated,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(9),
              side: BorderSide(color: palette.border),
            ),
          ),
          icon: Icon(
            _service.isDarkMode
                ? Icons.light_mode_outlined
                : Icons.dark_mode_outlined,
            size: 18,
            color: palette.textPrimary,
          ),
        ),
      ],
    );

    return Container(
      decoration: BoxDecoration(
        color: palette.glassHeader,
        border: Border(bottom: BorderSide(color: palette.border, width: 1)),
      ),
      padding: EdgeInsets.fromLTRB(
        isMobile ? 16 : 24,
        isMobile ? 14 : 16,
        isMobile ? 16 : 24,
        16,
      ),
      child: isDesktop
          ? Row(
        children: [
          Expanded(child: leftSection),
          if (showSearch) ...[
            const SizedBox(width: 16),
            Center(child: searchBar),
          ],
          const SizedBox(width: 16),
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: rightActions,
            ),
          ),
        ],
      )
          : Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 10,
            children: [leftSection, rightActions],
          ),
          if (showSearch) ...[
            const SizedBox(height: 12),
            Center(child: searchBar),
          ],
        ],
      ),
    );
  }

  Widget _buildActionBtn({
    required String label,
    required IconData icon,
    required Color bgColor,
    required Color textColor,
    required VoidCallback onTap,
  }) {
    return Material(
      color: bgColor,
      borderRadius: BorderRadius.circular(9),
      child: InkWell(
        borderRadius: BorderRadius.circular(9),
        onTap: onTap,
        child: Container(
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 13),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15.5, color: textColor),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: textColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ==========================================================================
  // SUB-MODULE ROUTER
  // ==========================================================================
  Widget _buildActiveSubModule(
      BuildContext context, {
        required InvPalette palette,
        required bool isMobile,
      }) {
    switch (_service.activeTabIndex) {
      case 0:
        return _buildPurchaseDashboardView(context, palette, isMobile: isMobile);
      case 1:
        return PurchaseRequisitionScreen(service: _service);
      case 2:
        return PurchaseOrdersScreen(service: _service);
      case 3:
        return AccountsActionScreen(service: _service);
      case 4:
        return VendorMasterScreen(service: _service);
      default:
        return _buildPurchaseDashboardView(context, palette, isMobile: isMobile);
    }
  }

  // ==========================================================================
  // TAB 0: PURCHASE MIS DASHBOARD (KPIs + EXCEL REPORT DOWNLOAD + PIPELINE)
  // ==========================================================================
  Widget _buildPurchaseDashboardView(
      BuildContext context,
      InvPalette palette, {
        required bool isMobile,
      }) {
    final s = _service.getDashboardSummary();
    final recentOrders = _service.purchaseOrders.take(5).toList();

    return SingleChildScrollView(
      padding: EdgeInsets.all(isMobile ? 16 : 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, box) {
              int cols = 4;
              if (box.maxWidth < 560) {
                cols = 1;
              } else if (box.maxWidth < 1060) {
                cols = 2;
              }
              const double gap = 16.0;
              final double cardW = (box.maxWidth - (gap * (cols - 1))) / cols;

              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  SizedBox(
                    width: cardW,
                    child: _buildKpiCard(
                      palette: palette,
                      title: 'Total Approved Spend',
                      value: InvFormatters.formatInrFull(s.totalApprovedSpend),
                      badge: '${s.completedGrnCount} GRN Done',
                      badgeColor: palette.emeraldPillText,
                      badgeBg: palette.emeraldPillBg,
                      subtitle: 'Approved POs & received stock value',
                      icon: Icons.account_balance_wallet_outlined,
                      accent: InvPalette.primaryIndigo,
                      onTap: () => _service.navigateToTab(2),
                    ),
                  ),
                  SizedBox(
                    width: cardW,
                    child: _buildKpiCard(
                      palette: palette,
                      title: 'Pending Requisitions',
                      value: '${s.pendingRequisitions} PRs',
                      badge: '${_service.lowStockProducts.length} Low Stock',
                      badgeColor: palette.amberPillText,
                      badgeBg: palette.amberPillBg,
                      subtitle: 'Raised from Inventory Product Master',
                      icon: Icons.assignment_outlined,
                      accent: InvPalette.accentTeal,
                      onTap: () => _service.navigateToTab(1),
                    ),
                  ),
                  SizedBox(
                    width: cardW,
                    child: _buildKpiCard(
                      palette: palette,
                      title: 'Pending Action',
                      value: '${s.pendingAccountsAction} Orders',
                      badge: InvFormatters.formatInrCompact(
                        s.pendingApprovalValue,
                      ),
                      badgeColor: palette.rosePillText,
                      badgeBg: palette.rosePillBg,
                      subtitle: 'Awaiting approval / inventory handover',
                      icon: Icons.verified_user_outlined,
                      accent: InvPalette.roseText,
                      onTap: () => _service.navigateToTab(3),
                    ),
                  ),
                  SizedBox(
                    width: cardW,
                    child: _buildKpiCard(
                      palette: palette,
                      title: 'Approved & In-Transit',
                      value: '${s.approvedInTransit} POs',
                      badge: '${s.activeVendors} Vendors',
                      badgeColor: InvPalette.accentCobalt,
                      badgeBg: InvPalette.primaryIndigoSoft,
                      subtitle: 'Waiting for Inventory acceptance',
                      icon: Icons.local_shipping_outlined,
                      accent: InvPalette.accentCobalt,
                      onTap: () => _service.navigateToTab(3),
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 20),

          // WEEKLY / MONTHLY / YEARLY EXCEL REPORT EXPORT CARD
          _buildExcelReportExportCard(context, palette, isMobile: isMobile),
          const SizedBox(height: 20),

          // Recent Purchase Orders Pipeline
          BentoCard(
            palette: palette,
            padding: EdgeInsets.all(isMobile ? 14 : 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Recent Purchase Orders',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: palette.textPrimary,
                      ),
                    ),
                    TextButton(
                      onPressed: () => _service.navigateToTab(2),
                      child: const Text('View All →'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (recentOrders.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 28),
                    child: Center(
                      child: Text(
                        'No purchase orders yet. Click "+ New Purchase" or open Purchase Requisition.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          color: palette.textSecondary,
                        ),
                      ),
                    ),
                  )
                else
                  ...recentOrders.map((o) {
                    return Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: palette.cardElevated,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: palette.border),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${o.poNumber} • ${o.productName}',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: palette.textPrimary,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  '${o.companyOrStoreName} • ${o.quantity} ${o.uom}',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: palette.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                InvFormatters.formatInrFull(o.totalPrice),
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: palette.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                o.isRejectedByInventory
                                    ? 'REJECTED (INV)'
                                    : o.isReceivedInInventory
                                    ? 'DELIVERY DONE'
                                    : 'WAITING DELIVERY',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  color: (o.isRejectedByInventory ||
                                      o.approvalStatus ==
                                          AccountsApprovalStatus.rejected)
                                      ? palette.rosePillText
                                      : (o.isReceivedInInventory
                                      ? palette.emeraldPillText
                                      : InvPalette.primaryIndigo),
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
          ),
        ],
      ),
    );
  }

  Widget _buildExcelReportExportCard(
      BuildContext context,
      InvPalette palette, {
        required bool isMobile,
      }) {
    final yearOptions = _getReportYearOptions();
    final filteredReqs = PurchaseExcelReportService.getFilteredRequisitions(
      _service,
      period: _reportPeriod,
      month: _reportMonth,
      year: _reportYear,
    );
    final filteredOrders = PurchaseExcelReportService.getFilteredOrders(
      _service,
      period: _reportPeriod,
      month: _reportMonth,
      year: _reportYear,
    );

    Widget buildDropdown<T>({
      required T value,
      required String selectedLabel,
      required List<({T value, String label})> items,
      required ValueChanged<T> onChanged,
      IconData? prefixIcon,
    }) {
      return PopupMenuButton<T>(
        initialValue: value,
        position: PopupMenuPosition.under,
        offset: const Offset(0, 6),
        color: palette.cardBg,
        surfaceTintColor: Colors.transparent,
        elevation: 6,
        constraints: const BoxConstraints(maxHeight: 240, minWidth: 120),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: palette.border),
        ),
        onSelected: onChanged,
        itemBuilder: (context) => items.map((item) {
          final bool isSelected = item.value == value;
          return PopupMenuItem<T>(
            value: item.value,
            height: 36,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Expanded(
                  child: Text(
                    item.label,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight:
                      isSelected ? FontWeight.w800 : FontWeight.w600,
                      color: isSelected
                          ? InvPalette.primaryIndigo
                          : palette.textPrimary,
                    ),
                  ),
                ),
                if (isSelected)
                  const Icon(
                    Icons.check_rounded,
                    size: 15,
                    color: InvPalette.primaryIndigo,
                  ),
              ],
            ),
          );
        }).toList(),
        child: Container(
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 11),
          decoration: BoxDecoration(
            color: palette.cardBg,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: palette.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (prefixIcon != null) ...[
                Icon(prefixIcon, size: 15, color: palette.textSecondary),
                const SizedBox(width: 6),
              ],
              Text(
                selectedLabel,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: palette.textPrimary,
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 18,
                color: palette.textSecondary,
              ),
            ],
          ),
        ),
      );
    }

    final Widget periodSegmentedControl = Container(
      height: 38,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: palette.cardBg,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: palette.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: ['Weekly', 'Monthly', 'Yearly'].map((p) {
          final bool active = _reportPeriod == p;
          return Material(
            color: active ? InvPalette.primaryIndigo : Colors.transparent,
            borderRadius: BorderRadius.circular(6.5),
            child: InkWell(
              borderRadius: BorderRadius.circular(6.5),
              onTap: () => setState(() => _reportPeriod = p),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Center(
                  child: Text(
                    p,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: active ? Colors.white : palette.textSecondary,
                    ),
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );

    final Widget downloadBtn = ElevatedButton.icon(
      onPressed: _isExportingExcel ? null : () => _handleExcelExport(context),
      icon: _isExportingExcel
          ? const SizedBox(
        width: 15,
        height: 15,
        child: CircularProgressIndicator(
          strokeWidth: 2,
          color: Colors.white,
        ),
      )
          : const Icon(Icons.download_rounded, size: 17),
      label: Text(
        _isExportingExcel
            ? 'Generating...'
            : 'Download $_reportPeriod Excel (.xlsx)',
        style: const TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
        ),
      ),
      style: ElevatedButton.styleFrom(
        backgroundColor: InvPalette.emeraldText,
        foregroundColor: Colors.white,
        elevation: 0,
        minimumSize: const Size(0, 38),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8.5),
        ),
      ),
    );

    final int safeYear = yearOptions.contains(_reportYear)
        ? _reportYear
        : yearOptions.last;

    return BentoCard(
      palette: palette,
      topStripeColor: InvPalette.emeraldText,
      padding: EdgeInsets.all(isMobile ? 14 : 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 10,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: palette.emeraldPillBg,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.table_view_rounded,
                      size: 20,
                      color: palette.emeraldPillText,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Purchase Excel Reports (.xlsx)',
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                          color: palette.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Export Weekly, Monthly or Yearly sheets for Requisition, Purchase Orders & Action',
                        style: TextStyle(
                          fontSize: 12,
                          color: palette.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  GlowingStatusBadge(
                    label: '${filteredReqs.length} Requisitions',
                    textColor: InvPalette.primaryIndigo,
                    bgColor: InvPalette.primaryIndigoSoft,
                  ),
                  GlowingStatusBadge(
                    label: '${filteredOrders.length} PO / Actions',
                    textColor: palette.emeraldPillText,
                    bgColor: palette.emeraldPillBg,
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: palette.cardElevated,
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: palette.border),
            ),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 10,
              children: [
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    periodSegmentedControl,
                    if (_reportPeriod == 'Monthly')
                      buildDropdown<int>(
                        value: _reportMonth,
                        selectedLabel: _monthNames[_reportMonth - 1],
                        prefixIcon: Icons.calendar_month_outlined,
                        items: List.generate(
                          12,
                              (i) => (value: i + 1, label: _monthNames[i]),
                        ),
                        onChanged: (v) => setState(() => _reportMonth = v),
                      ),
                    if (_reportPeriod == 'Monthly' || _reportPeriod == 'Yearly')
                      buildDropdown<int>(
                        value: safeYear,
                        selectedLabel: '$safeYear',
                        prefixIcon: _reportPeriod == 'Yearly'
                            ? Icons.event_outlined
                            : null,
                        items: yearOptions
                            .map((y) => (value: y, label: '$y'))
                            .toList(),
                        onChanged: (v) => setState(() => _reportYear = v),
                      ),
                    buildDropdown<String>(
                      value: _reportScope,
                      selectedLabel: _reportScope == 'All'
                          ? 'All 3 Screens'
                          : _reportScope,
                      prefixIcon: Icons.layers_outlined,
                      items: const [
                        (value: 'All', label: 'All 3 Screens'),
                        (
                        value: 'Purchase Requisition',
                        label: 'Purchase Requisition',
                        ),
                        (value: 'Purchase Orders', label: 'Purchase Orders'),
                        (value: 'Action Screen', label: 'Action Screen'),
                      ],
                      onChanged: (v) => setState(() => _reportScope = v),
                    ),
                  ],
                ),
                downloadBtn,
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildKpiCard({
    required InvPalette palette,
    required String title,
    required String value,
    required String badge,
    required Color badgeColor,
    required Color badgeBg,
    required String subtitle,
    required IconData icon,
    required Color accent,
    required VoidCallback onTap,
  }) {
    return BentoCard(
      palette: palette,
      onTap: onTap,
      topStripeColor: accent,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: palette.textSecondary,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 19, color: accent),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(
                child: Text(
                  value,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: palette.textPrimary,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 3.5,
                ),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  badge,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: badgeColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            subtitle,
            style: TextStyle(fontSize: 11.5, color: palette.textSecondary),
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// LAUNCHER CARD WIDGET (UNIFIED EMERALD/TEAL BENTO THEME)
// ============================================================================
class _PurchaseLauncherItem {
  final int tabIndex;
  final String title;
  final String subtitle;
  final IconData icon;
  final Color accentColor;
  final String? badgeText;

  const _PurchaseLauncherItem({
    required this.tabIndex,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.accentColor,
    this.badgeText,
  });
}

class _PurchaseLauncherCard extends StatefulWidget {
  final _PurchaseLauncherItem item;
  final bool isDark;
  final InvPalette palette;
  final bool isFeatured;
  final VoidCallback onTap;

  const _PurchaseLauncherCard({
    required this.item,
    required this.isDark,
    required this.palette,
    this.isFeatured = false,
    required this.onTap,
  });

  @override
  State<_PurchaseLauncherCard> createState() => _PurchaseLauncherCardState();
}

class _PurchaseLauncherCardState extends State<_PurchaseLauncherCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final featured = widget.isFeatured;

    final Color cardBg = featured
        ? (_hovered ? const Color(0xFF193024) : ErpColors.sidebar)
        : (isDark
        ? (_hovered ? const Color(0xFF1A3024) : ErpColors.sidebar)
        : (_hovered ? ErpColors.softSurface : ErpColors.surface));

    final Color borderColor = featured
        ? (_hovered
        ? ErpColors.mint.withValues(alpha: 0.65)
        : const Color(0xFF243E30))
        : (isDark
        ? (_hovered
        ? ErpColors.mint.withValues(alpha: 0.45)
        : widget.palette.border)
        : (_hovered
        ? ErpColors.teal.withValues(alpha: 0.45)
        : ErpColors.border));

    final Color iconBoxBg = featured
        ? ErpColors.mint.withValues(alpha: 0.14)
        : (isDark
        ? ErpColors.mint.withValues(alpha: 0.12)
        : (_hovered ? ErpColors.lime : ErpColors.emeraldSoft));

    final Color iconColor = featured
        ? ErpColors.mint
        : (isDark
        ? ErpColors.mint
        : (_hovered ? ErpColors.ink : ErpColors.teal));

    final Color titleColor =
    featured ? Colors.white : widget.palette.textPrimary;

    final Color subtitleColor = featured
        ? Colors.white.withValues(alpha: 0.72)
        : widget.palette.textSecondary;

    final Color badgeBg = featured
        ? ErpColors.lime
        : (isDark ? const Color(0xFF064E3B) : ErpColors.emeraldSoft);

    final Color badgeTextColor = featured
        ? ErpColors.ink
        : (isDark ? ErpColors.mint : ErpColors.emeraldDeep);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          transform: Matrix4.translationValues(0, _hovered ? -3 : 0, 0),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 20),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(ErpRadius.card),
            border: Border.all(color: borderColor, width: _hovered ? 1.4 : 1.0),
            boxShadow: _hovered
                ? [
              BoxShadow(
                color: (featured ? ErpColors.sidebar : ErpColors.teal)
                    .withValues(alpha: isDark ? 0.25 : 0.10),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ]
                : [
              BoxShadow(
                color: Colors.black
                    .withValues(alpha: isDark ? 0.22 : 0.04),
                blurRadius: 16,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: iconBoxBg,
                      borderRadius: BorderRadius.circular(ErpRadius.md),
                    ),
                    child: Icon(
                      widget.item.icon,
                      size: 21,
                      color: iconColor,
                    ),
                  ),
                  if (widget.item.badgeText != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 4.5,
                      ),
                      decoration: BoxDecoration(
                        color: badgeBg,
                        borderRadius: BorderRadius.circular(ErpRadius.pill),
                      ),
                      child: Text(
                        widget.item.badgeText!,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: badgeTextColor,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                widget.item.title,
                style: TextStyle(
                  fontSize: 17.5,
                  fontWeight: FontWeight.w800,
                  color: titleColor,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                widget.item.subtitle,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: subtitleColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}