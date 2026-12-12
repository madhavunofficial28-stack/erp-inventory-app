import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import '../models/inventory_models.dart';
import '../services/inventory_service.dart';
import '../services/project_service.dart';
import '../theme/inventory_theme.dart';
import 'product_master_screen.dart';
import 'stock_ledger_screen.dart';
import 'material_issue_screen.dart';
import 'warehouse_locations_screen.dart';
import 'category_master_screen.dart';
import 'inventory_reports_screen.dart';
import '../../07_purchase_module/models/purchase_models.dart';
import '../../07_purchase_module/services/purchase_service.dart';
import 'inventory_action_screen.dart';
import 'project_management_screen.dart';
import 'stock_requests_screen.dart';
import '../theme/erp_confirm_popup.dart';

/// Main Plug-and-Play Entry Widget for the Inventory & Stock Module.
/// Teammate only needs to pass `apiBaseUrl` (and optional `authToken`)
/// when attaching this to the "Inventory & Stock" sidebar button.
class InventoryHubScreen extends StatefulWidget {
  final String? apiBaseUrl;
  final String? authToken;

  const InventoryHubScreen({
    super.key,
    this.apiBaseUrl,
    this.authToken,
  });

  @override
  State<InventoryHubScreen> createState() => _InventoryHubScreenState();
}

class _InventoryHubScreenState extends State<InventoryHubScreen> {
  final InventoryService _service = InventoryService.instance;
  final PurchaseService _purchaseService = PurchaseService.instance;
  final ProjectService _projectService = ProjectService.instance;
  final TextEditingController _searchCtrl = TextEditingController();

  /// True = Show Module Launcher Grid first; False = Show selected sub-module
  bool _showLauncherHub = true;
  bool _isMobileHeaderVisible = true;
  int _selectedChartYear = DateTime.now().year;
  String _expiryFilter = 'All'; // 'All' | 'Expired' | 'Soon'

  // Static rakha hai taaki Inventory <-> Purchase switch karne par bhi cleared state yaad rahe
  static final Set<String> _clearedActionNotifKeys = <String>{};

  static const List<String> _notifMonths = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  static String _formatNotifTime(DateTime dt) {
    final local = dt.toLocal();
    final d = local.day.toString().padLeft(2, '0');
    final m = _notifMonths[local.month - 1];
    final hour12 = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final minute = local.minute.toString().padLeft(2, '0');
    final period = local.hour >= 12 ? 'PM' : 'AM';
    return '$d $m • $hour12:$minute $period';
  }

  @override
  void initState() {
    super.initState();
    _service.addListener(_onServiceChanged);
    _purchaseService.addListener(_onServiceChanged);
    _projectService.addListener(_onServiceChanged);
    // Auto-connect to SQL Backend if reachable, else stay in Standalone Preview Mode
    _service.configureAndSync(
      apiBaseUrl: widget.apiBaseUrl,
      authToken: widget.authToken,
    );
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
    _purchaseService.removeListener(_onServiceChanged);
    _projectService.removeListener(_onServiceChanged);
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

  /// Action screen ki saari unread requests + delivery-ready POs return karta hai
  List<({
  String key,
  String code,
  String title,
  String subtitle,
  String meta,
  String statusLabel,
  String priorityLabel,
  DateTime createdAt,
  bool isUrgent,
  bool isPositive,
  bool isRejected,
  })> _getUnreadActionNotifications() {
    final items = <({
    String key,
    String code,
    String title,
    String subtitle,
    String meta,
    String statusLabel,
    String priorityLabel,
    DateTime createdAt,
    bool isUrgent,
    bool isPositive,
    bool isRejected,
    })>[];

    // 1. Action Screen ki saari Product Requests
    for (final req in _service.productRequests) {
      final key = 'req_${req.requestNo}_${req.status.name}';
      if (_clearedActionNotifKeys.contains(key)) continue;

      final String statusLabel = switch (req.status) {
        RequestStatus.pending => 'Pending',
        RequestStatus.poCreated => 'Sent to PO',
        RequestStatus.received => 'Received',
        RequestStatus.rejected => 'Rejected',
      };
      final String prioLabel = switch (req.priority) {
        RequestPriority.critical => 'CRITICAL',
        RequestPriority.urgent => 'URGENT',
        RequestPriority.normal => 'NORMAL',
      };

      items.add((
      key: key,
      code: req.requestNo,
      title: req.productName,
      subtitle:
      '${req.skuCode} • Qty: ${req.requestedQty} ${req.uom} • ${req.warehouseName}',
      meta: 'By: ${req.requestedBy}',
      statusLabel: statusLabel,
      priorityLabel: prioLabel,
      createdAt: req.createdAt,
      isUrgent: req.priority == RequestPriority.critical ||
          req.priority == RequestPriority.urgent,
      isPositive: req.status == RequestStatus.received,
      isRejected: req.status == RequestStatus.rejected,
      ));
    }

    // 2. Approved POs jo Action screen par stock arrival confirm karne ke liye waiting hain
    for (final po in _purchaseService.purchaseOrders) {
      final bool isToReceive =
          po.approvalStatus == AccountsApprovalStatus.approved &&
              !po.isReceivedInInventory &&
              !po.isRejectedByInventory;
      if (!isToReceive) continue;

      final key = 'po_receive_${po.poNumber}';
      if (_clearedActionNotifKeys.contains(key)) continue;

      items.add((
      key: key,
      code: po.poNumber,
      title: po.productName,
      subtitle: '${po.companyOrStoreName} • Qty: ${po.quantity} ${po.uom}',
      meta: 'Confirm stock arrival in Action',
      statusLabel: 'To Receive',
      priorityLabel: 'ARRIVAL',
      createdAt: po.createdAt,
      isUrgent: false,
      isPositive: true,
      isRejected: false,
      ));
    }

    items.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return items;
  }

  Widget _buildActionNotificationBellButton(
      BuildContext context,
      InvPalette palette,
      ) {
    final unread = _getUnreadActionNotifications();
    final int count = unread.length;
    final bool hasAlert = count > 0;
    final String badgeText = count > 99 ? '99+' : '$count';

    return Tooltip(
      message: hasAlert
          ? '$count new Action notification(s)'
          : 'Action Notifications',
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          IconButton(
            onPressed: () => _showActionNotificationsPanel(context),
            style: IconButton.styleFrom(
              backgroundColor: palette.cardBg,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(ErpRadius.md),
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
              color: hasAlert ? InvPalette.primaryIndigo : palette.textPrimary,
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

  void _showActionNotificationsPanel(BuildContext context) {
    final snapshotItems = _getUnreadActionNotifications();

    // Open hote hi saari shown notifications clear mark kar do taaki badge 0 ho jaye
    if (snapshotItems.isNotEmpty) {
      setState(() {
        for (final item in snapshotItems) {
          _clearedActionNotifKeys.add(item.key);
        }
      });
    }

    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Action Notifications',
      barrierColor: Colors.black.withValues(alpha: 0.28),
      transitionDuration: const Duration(milliseconds: 200),
      pageBuilder: (dialogCtx, _, __) {
        final palette = _service.palette;
        final screenW = MediaQuery.of(dialogCtx).size.width;
        final bool isMobile = screenW < 600;
        final double panelWidth = isMobile ? screenW - 24 : 420;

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
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Action Notifications',
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w800,
                                      color: palette.textPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    snapshotItems.isEmpty
                                        ? 'All caught up'
                                        : '${snapshotItems.length} update(s) • Marked as read',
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
                      if (snapshotItems.isEmpty)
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
                                'No new Action notifications',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: palette.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'New product requests and stock arrival updates will appear here.',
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
                            itemCount: snapshotItems.length,
                            separatorBuilder: (_, __) =>
                            const SizedBox(height: 8),
                            itemBuilder: (_, index) {
                              final item = snapshotItems[index];

                              final Color statusColor = item.isRejected
                                  ? palette.rosePillText
                                  : (item.isPositive
                                  ? palette.emeraldPillText
                                  : palette.amberPillText);
                              final Color statusBg = item.isRejected
                                  ? palette.rosePillBg
                                  : (item.isPositive
                                  ? palette.emeraldPillBg
                                  : palette.amberPillBg);

                              final Color prioColor = item.isUrgent
                                  ? palette.rosePillText
                                  : InvPalette.primaryIndigo;
                              final Color prioBg = item.isUrgent
                                  ? palette.rosePillBg
                                  : InvPalette.primaryIndigoSoft;

                              return Material(
                                color: palette.cardElevated,
                                borderRadius: BorderRadius.circular(11),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(11),
                                  onTap: () {
                                    Navigator.pop(dialogCtx);
                                    _openModule(7);
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(11),
                                      border: Border.all(
                                        color: InvPalette.primaryIndigo
                                            .withValues(alpha: 0.25),
                                      ),
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Text(
                                              item.code,
                                              style: const TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w800,
                                                color: InvPalette.primaryIndigo,
                                              ),
                                            ),
                                            const SizedBox(width: 6),
                                            Container(
                                              padding:
                                              const EdgeInsets.symmetric(
                                                horizontal: 6,
                                                vertical: 2,
                                              ),
                                              decoration: BoxDecoration(
                                                color: prioBg,
                                                borderRadius:
                                                BorderRadius.circular(5),
                                              ),
                                              child: Text(
                                                item.priorityLabel,
                                                style: TextStyle(
                                                  fontSize: 9.5,
                                                  fontWeight: FontWeight.w800,
                                                  color: prioColor,
                                                ),
                                              ),
                                            ),
                                            const Spacer(),
                                            Text(
                                              _formatNotifTime(item.createdAt),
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
                                          item.title,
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
                                          item.subtitle,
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
                                          MainAxisAlignment.spaceBetween,
                                          children: [
                                            Expanded(
                                              child: Text(
                                                item.meta,
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w600,
                                                  color: palette.textMuted,
                                                ),
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                            Container(
                                              padding:
                                              const EdgeInsets.symmetric(
                                                horizontal: 8,
                                                vertical: 2.5,
                                              ),
                                              decoration: BoxDecoration(
                                                color: statusBg,
                                                borderRadius:
                                                BorderRadius.circular(12),
                                              ),
                                              child: Text(
                                                item.statusLabel,
                                                style: TextStyle(
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w700,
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
                              _openModule(7);
                            },
                            icon: const Icon(
                              Icons.fact_check_outlined,
                              size: 16,
                            ),
                            label: const Text(
                              'Open Action Screen',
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

  void _openExpiryAlertsFullScreen(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _ExpiryAlertsFullScreen(
          service: _service,
          initialFilter: _expiryFilter,
        ),
      ),
    );
  }

  void _openCriticalWatchlistFullScreen(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _CriticalWatchlistFullScreen(
          service: _service,
        ),
      ),
    );
  }

  Future<void> _handleImportExcelFile(BuildContext context) async {
    try {
      final summary = await _service.importFromExcel(
        onDuplicateFile: (fileName) async {
          if (!context.mounted) return false;
          final palette = _service.palette;

          final bool? confirm = await showDialog<bool>(
            context: context,
            barrierDismissible: false,
            builder: (ctx) => AlertDialog(
              backgroundColor: palette.cardBg,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(color: palette.border),
              ),
              title: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: palette.amberPillBg,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Icon(
                      Icons.warning_amber_rounded,
                      color: palette.amberPillText,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'File Already Imported',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: palette.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: palette.cardElevated,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: palette.border),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.description_outlined,
                          size: 16,
                          color: palette.amberPillText,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            fileName,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: palette.textPrimary,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'A file with this name has already been imported into Inventory.\n\n'
                        'Do you want to overwrite the existing records and ledger entries from this file?',
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.45,
                      color: palette.textSecondary,
                    ),
                  ),
                ],
              ),
              actions: [
                OutlinedButton(
                  onPressed: () => Navigator.of(ctx).pop(false),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: palette.textPrimary,
                    side: BorderSide(color: palette.border),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  child: const Text(
                    'Cancel',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                ElevatedButton.icon(
                  onPressed: () => Navigator.of(ctx).pop(true),
                  icon: const Icon(Icons.sync_rounded, size: 17),
                  label: const Text(
                    'Overwrite',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: InvPalette.amberText,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
              ],
            ),
          );

          return confirm ?? false;
        },
      );

      if (summary == null || !context.mounted) return;

      await ErpConfirmPopup.show(
        context,
        title: summary.wasOverwritten
            ? 'File Overwritten Successfully!'
            : 'File Imported Successfully!',
        message: 'Excel data has been synced with your Inventory records.',
        isSuccess: true,
        details: {
          'File Name': summary.fileName,
          'SKUs Added': '+${summary.productsAdded}',
          'SKUs Updated': '${summary.productsUpdated}',
          'Categories Added': '+${summary.categoriesAdded}',
          'Warehouses Added': '+${summary.warehousesAdded}',
        },
      );
    } catch (e) {
      if (!context.mounted) return;
      final cleanMsg = e.toString().replaceFirst('Exception: ', '');
      await ErpConfirmPopup.show(
        context,
        title: 'Import Failed',
        message: cleanMsg,
        isSuccess: false,
      );
    }
  }

  List<int> _getChartYearOptions() {
    final currentYear = DateTime.now().year;
    final years = <int>{
      currentYear - 2,
      currentYear - 1,
      currentYear,
      currentYear + 1,
      currentYear + 2,
      ..._service.transactions.map((t) => t.timestamp.year),
    }.toList()
      ..sort();
    return years;
  }

  List<_MisMonthlyBarPoint> _buildMonthlyChartPoints(int year) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final points = List.generate(
      12,
          (i) => _MisMonthlyBarPoint(monthLabel: months[i]),
    );

    for (final t in _service.transactions) {
      if (t.timestamp.year != year) continue;
      final idx = (t.timestamp.month - 1).clamp(0, 11);
      final qty = t.quantityChanged.abs();
      if (t.type == TxnType.inwardGrn || t.quantityChanged > 0) {
        points[idx].inwardQty += qty;
        points[idx].inwardVal += qty * t.unitCost;
      } else if (t.type == TxnType.materialIssue || t.quantityChanged < 0) {
        points[idx].outwardQty += qty;
        points[idx].outwardVal += qty * t.unitCost;
      }
    }
    return points;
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
          color: _showLauncherHub && _service.isDarkMode
              ? const Color(0xFF070A0F)
              : palette.canvasBg,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final double width = constraints.maxWidth;
              final bool isDesktop = width >= 1100;
              final bool isTablet = width >= 600 && width < 1100;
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
                        isTablet: isTablet,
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
                            isDesktop: isDesktop,
                            isTablet: isTablet,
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
  // ENTRY VIEW: INVENTORY MANAGEMENT MODULE LAUNCHER GRID
  // ==========================================================================
  Widget _buildModuleLauncherHub(
      BuildContext context, {
        required InvPalette palette,
        required bool isMobile,
      }) {
    final bool isDark = _service.isDarkMode;
    final int criticalCount = _service.criticalWatchlist.length;
    final int toReceiveCount = _purchaseService.purchaseOrders
        .where((o) =>
    o.approvalStatus == AccountsApprovalStatus.approved &&
        !o.isReceivedInInventory &&
        !o.isRejectedByInventory)
        .length;

    final dashboardModule = _LauncherModuleItem(
      tabIndex: 0,
      title: 'MIS Dashboard & Analytics',
      subtitle: 'Stock overview, valuation charts & reorder alerts',
      icon: Icons.auto_graph_rounded,
      accentColor: ErpColors.teal,
      badgeText:
      criticalCount > 0 ? '$criticalCount Critical Alerts' : 'All Healthy',
    );

    final List<_LauncherModuleItem> gridModules = [
      _LauncherModuleItem(
        tabIndex: 1,
        title: 'Product Master',
        subtitle: 'SKU catalogue, pricing & stock health',
        icon: Icons.inventory_2_outlined,
        accentColor: ErpColors.teal,
        badgeText: '${_service.products.length} SKUs',
      ),
      _LauncherModuleItem(
        tabIndex: 2,
        title: 'Stock Movement',
        subtitle: 'Stock ledger, GRN inward & audit trail',
        icon: Icons.swap_horiz_rounded,
        accentColor: ErpColors.teal,
        badgeText: '${_service.transactions.length} Logs',
      ),
      _LauncherModuleItem(
        tabIndex: 3,
        title: 'Material Issue',
        subtitle: 'BOM dispatch & outward issue slips',
        icon: Icons.outbox_outlined,
        accentColor: ErpColors.teal,
      ),
      _LauncherModuleItem(
        tabIndex: 4,
        title: 'Warehouse & Bins',
        subtitle: 'Godown directory, rack & bin matrix',
        icon: Icons.warehouse_outlined,
        accentColor: ErpColors.teal,
        badgeText: '${_service.warehouses.length} Stores',
      ),
      _LauncherModuleItem(
        tabIndex: 5,
        title: 'Add Categories',
        subtitle: 'Product groups & category master',
        icon: Icons.category_outlined,
        accentColor: ErpColors.teal,
        badgeText: '${_service.categories.length} Active',
      ),
      _LauncherModuleItem(
        tabIndex: 6,
        title: 'Reports & Export',
        subtitle: 'Daily/Monthly/Yearly reports & Excel (.xlsx)',
        icon: Icons.assessment_outlined,
        accentColor: ErpColors.teal,
      ),
      _LauncherModuleItem(
        tabIndex: 7,
        title: 'Action',
        subtitle:
        'Track request status, rejection reasons & confirm stock arrival',
        icon: Icons.fact_check_outlined,
        accentColor: ErpColors.teal,
        badgeText: toReceiveCount > 0
            ? '$toReceiveCount To Receive'
            : '${_service.productRequests.length} Requests',
      ),
      _LauncherModuleItem(
        tabIndex: 8,
        title: 'Projects',
        subtitle: 'Manage projects, material issues & project returns',
        icon: Icons.folder_copy_outlined,
        accentColor: ErpColors.teal,
        badgeText: '${_projectService.projects.length} Projects',
      ),
      _LauncherModuleItem(
        tabIndex: 9,
        title: 'Requests',
        subtitle: 'Approve or reject material issue & stock adjustment requests',
        icon: Icons.pending_actions_rounded,
        accentColor: ErpColors.teal,
        badgeText: _service.pendingStockRequestCount > 0
            ? '${_service.pendingStockRequestCount} Pending'
            : '${_service.stockRequests.length} Requests',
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
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Text(
                      'Inventory Management',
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
                      OutlinedButton.icon(
                        onPressed: _service.isImportingExcel
                            ? null
                            : () => _handleImportExcelFile(context),
                        icon: _service.isImportingExcel
                            ? SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: palette.textPrimary,
                          ),
                        )
                            : const Icon(Icons.upload_file_rounded, size: 16),
                        label: Text(
                          _service.isImportingExcel
                              ? 'Importing...'
                              : (isMobile ? 'Import' : 'Import File'),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: palette.textPrimary,
                          backgroundColor: palette.cardBg,
                          side: BorderSide(color: palette.border),
                          padding: EdgeInsets.symmetric(
                            horizontal: isMobile ? 10 : 14,
                            vertical: 8,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(ErpRadius.pill),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      _buildActionNotificationBellButton(context, palette),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 22),
              _ModuleLauncherCard(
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
                        child: _ModuleLauncherCard(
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
  // TOP COMMAND HEADER (PER-SCREEN CLEAN CONTROLS)
  // ==========================================================================
  Widget _buildStickyCommandHeader(
      BuildContext context, {
        required InvPalette palette,
        required bool isDesktop,
        required bool isTablet,
        required bool isMobile,
      }) {
    final moduleTitles = const [
      (
      title: 'MIS Dashboard & Analytics',
      subtitle: 'Stock overview, valuation charts & reorder alerts',
      ),
      (
      title: 'Product Master',
      subtitle: 'SKU catalogue, pricing & stock health',
      ),
      (
      title: 'Stock Movement',
      subtitle: 'Stock ledger, GRN inward & audit trail',
      ),
      (
      title: 'Material Issue',
      subtitle: 'BOM dispatch & outward issue slips',
      ),
      (
      title: 'Warehouse & Bins',
      subtitle: 'Godown directory, rack & bin matrix',
      ),
      (
      title: 'Add Categories',
      subtitle: 'Product groups & category master',
      ),
      (
      title: 'Reports & Export',
      subtitle: 'Daily/Monthly/Yearly reports & Excel (.xlsx)',
      ),
      (
      title: 'Action',
      subtitle:
      'Request status, rejection reasons & stock arrival confirmation',
      ),
      (
      title: 'Projects',
      subtitle: 'Project directory, material issues & project returns',
      ),
      (
      title: 'Requests',
      subtitle: 'Approve or reject material issue & stock adjustment requests',
      ),
    ];

    final activeIndex =
    _service.activeTabIndex.clamp(0, moduleTitles.length - 1);
    final activeModule = moduleTitles[activeIndex];

    final bool showSearchBar = activeIndex == 1 ||
        activeIndex == 2 ||
        activeIndex == 7 ||
        activeIndex == 8 ||
        activeIndex == 9;
    final bool showAddProduct = activeIndex == 1;
    final bool showProductRequest = activeIndex == 1;
    final bool showGrnInward = activeIndex == 0 || activeIndex == 2;
    final bool showMaterialIssue = false;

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
              padding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 10,
              ),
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
                activeModule.title,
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
                activeModule.subtitle,
                style: TextStyle(
                  fontSize: 12,
                  color: palette.textSecondary,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ],
    );

    final Widget searchBar = !showSearchBar
        ? const SizedBox.shrink()
        : SizedBox(
      width: isMobile ? double.infinity : 290,
      height: 38,
      child: TextField(
        controller: _searchCtrl,
        onChanged: _service.setGlobalSearch,
        style: TextStyle(
          fontSize: 13,
          color: palette.textPrimary,
        ),
        decoration: InputDecoration(
          hintText: activeIndex == 9
              ? 'Search voucher, SKU, item, project, requester...'
              : activeIndex == 8
              ? 'Search project code, name, site, lead...'
              : activeIndex == 7
              ? 'Search Req No, PO, SKU, vendor...'
              : 'Search SKU, item, bin, PO...',
          hintStyle: TextStyle(
            fontSize: 12.5,
            color: palette.textMuted,
          ),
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
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(9),
            borderSide: const BorderSide(
              color: InvPalette.primaryIndigo,
              width: 1.5,
            ),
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
        if (showAddProduct)
          _buildCommandActionBtn(
            label: '+ Add Product',
            icon: Icons.add_box_outlined,
            bgColor: InvPalette.primaryIndigo,
            textColor: Colors.white,
            onTap: () => ProductMasterScreen.showProductFormModal(
              context,
              _service,
            ),
          ),
        if (showProductRequest)
          _buildCommandActionBtn(
            label: '+ Product Request',
            icon: Icons.shopping_cart_checkout_rounded,
            bgColor: palette.emeraldPillBg,
            textColor: palette.emeraldPillText,
            borderColor: palette.emeraldPillText.withValues(alpha: 0.3),
            onTap: () => ProductMasterScreen.showProductRequestModal(
              context,
              _service,
            ),
          ),
        if (showGrnInward)
          _buildCommandActionBtn(
            label: '+ GRN Inward',
            icon: Icons.south_west_rounded,
            bgColor: palette.emeraldPillBg,
            textColor: palette.emeraldPillText,
            borderColor: palette.emeraldPillText.withValues(alpha: 0.3),
            onTap: () => StockLedgerScreen.showGrnInwardModal(
              context,
              _service,
            ),
          ),
        if (showMaterialIssue)
          _buildCommandActionBtn(
            label: '- Material Issue',
            icon: Icons.north_east_rounded,
            bgColor: palette.rosePillBg,
            textColor: palette.rosePillText,
            borderColor: palette.rosePillText.withValues(alpha: 0.3),
            onTap: () => _service.navigateToTab(3),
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
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(child: leftSection),
          if (showSearchBar) ...[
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
            children: [
              leftSection,
              rightActions,
            ],
          ),
          if (showSearchBar) ...[
            const SizedBox(height: 12),
            Center(child: searchBar),
          ],
        ],
      ),
    );
  }

  Widget _buildCommandActionBtn({
    required String label,
    required IconData icon,
    required Color bgColor,
    required Color textColor,
    Color? borderColor,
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
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(9),
            border: borderColor != null ? Border.all(color: borderColor) : null,
          ),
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
        required bool isDesktop,
        required bool isTablet,
        required bool isMobile,
      }) {
    switch (_service.activeTabIndex) {
      case 0:
        return _buildMisDashboardView(
          context,
          palette: palette,
          isDesktop: isDesktop,
          isTablet: isTablet,
          isMobile: isMobile,
        );
      case 1:
        return ProductMasterScreen(service: _service);
      case 2:
        return StockLedgerScreen(service: _service);
      case 3:
        return MaterialIssueScreen(service: _service);
      case 4:
        return WarehouseLocationsScreen(service: _service);
      case 5:
        return CategoryMasterScreen(service: _service);
      case 6:
        return InventoryReportsScreen(service: _service);
      case 7:
        return InventoryActionScreen(service: _service);
      case 8:
        return ProjectManagementScreen(service: _service);
      case 9:
        return StockRequestsScreen(service: _service);
      default:
        return _buildMisDashboardView(
          context,
          palette: palette,
          isDesktop: isDesktop,
          isTablet: isTablet,
          isMobile: isMobile,
        );
    }
  }

  // ==========================================================================
  // TAB 0: MIS DASHBOARD & ANALYTICS
  // ==========================================================================
  Widget _buildMisDashboardView(
      BuildContext context, {
        required InvPalette palette,
        required bool isDesktop,
        required bool isTablet,
        required bool isMobile,
      }) {
    final summary = _service.getMisSummary();
    final criticalItems = _service.criticalWatchlist;
    final monthlyPoints = _buildMonthlyChartPoints(_selectedChartYear);
    final yearOptions = _getChartYearOptions();

    return SingleChildScrollView(
      padding: EdgeInsets.all(isMobile ? 16 : 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. 4 BENTO EXECUTIVE KPI CARDS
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
                    child: _buildBentoKpiCard(
                      palette: palette,
                      title: 'Total Stock Valuation',
                      value: InvFormatters.formatInrFull(summary.totalValuation),
                      deltaLabel: '+9.2% MoM',
                      deltaColor: palette.emeraldPillText,
                      deltaBg: palette.emeraldPillBg,
                      subtitle:
                      'Weighted Avg • ${InvFormatters.formatInrCompact(summary.totalValuation)} across ${_service.warehouses.length} stores',
                      icon: Icons.account_balance_wallet_outlined,
                      accentColor: InvPalette.primaryIndigo,
                      onTap: () => _service.navigateToTab(1),
                    ),
                  ),
                  SizedBox(
                    width: cardW,
                    child: _buildBentoKpiCard(
                      palette: palette,
                      title: 'Active SKU Catalogue',
                      value: '${summary.totalSkus} SKUs',
                      deltaLabel: '${summary.healthySkus} Healthy',
                      deltaColor: InvPalette.accentCobalt,
                      deltaBg: InvPalette.primaryIndigoSoft,
                      subtitle: 'Mapped across rack bins • Click to manage',
                      icon: Icons.inventory_2_outlined,
                      accentColor: InvPalette.accentCobalt,
                      onTap: () => _service.navigateToTab(
                        1,
                        healthFilter: 'All',
                      ),
                    ),
                  ),
                  SizedBox(
                    width: cardW,
                    child: _buildBentoKpiCard(
                      palette: palette,
                      title: 'Low & Out-of-Stock Alerts',
                      value:
                      '${summary.lowStockCount + summary.outOfStockCount} Critical',
                      deltaLabel: '${summary.outOfStockCount} Stockout',
                      deltaColor: palette.rosePillText,
                      deltaBg: palette.rosePillBg,
                      subtitle: 'Below safety reorder buffer • Click to restock',
                      icon: Icons.warning_amber_rounded,
                      accentColor: InvPalette.roseText,
                      highlightBorder: criticalItems.isNotEmpty
                          ? InvPalette.roseBorder
                          : null,
                      onTap: () => _service.navigateToTab(
                        1,
                        healthFilter: 'Low & Out',
                      ),
                    ),
                  ),
                  SizedBox(
                    width: cardW,
                    child: _buildBentoKpiCard(
                      palette: palette,
                      title: "Today's Ledger Velocity",
                      value:
                      '${summary.todayInwardCount} In / ${summary.todayOutwardCount} Out',
                      deltaLabel: '${_service.transactions.length} Audit Logs',
                      deltaColor: palette.emeraldPillText,
                      deltaBg: palette.emeraldPillBg,
                      subtitle: 'GRN receipts & BOM dispatches synced today',
                      icon: Icons.swap_vert_circle_outlined,
                      accentColor: InvPalette.accentTeal,
                      onTap: () => _service.navigateToTab(2),
                    ),
                  ),
                ],
              );
            },
          ),

          const SizedBox(height: 20),

          // 2. MONTHLY STOCK MOVEMENT (JAN-DEC WITH YEAR SELECTOR) + CATEGORY DONUT
          if (isDesktop)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 6,
                  child: _buildMonthlyMovementChartCard(
                    palette: palette,
                    points: monthlyPoints,
                    yearOptions: yearOptions,
                  ),
                ),
                const SizedBox(width: 20),
                Expanded(
                  flex: 4,
                  child: _buildCategoryDonutCard(palette, summary),
                ),
              ],
            )
          else ...[
            _buildMonthlyMovementChartCard(
              palette: palette,
              points: monthlyPoints,
              yearOptions: yearOptions,
            ),
            const SizedBox(height: 16),
            _buildCategoryDonutCard(palette, summary),
          ],

          const SizedBox(height: 20),

          // 2.5 EXPIRY ALERTS (COMPACT 4-ITEM PREVIEW + EXPLORE ALL)
          _buildExpiryAlertsCard(
            context,
            palette,
            isMobile: isMobile,
          ),

          const SizedBox(height: 20),

          // 3. CRITICAL REORDER WATCHLIST (COMPACT 5-ITEM PREVIEW + EXPLORE ALL)
          _buildCriticalWatchlistCard(
            context,
            palette,
            criticalItems,
            isMobile: isMobile,
          ),
        ],
      ),
    );
  }

  Widget _buildExploreAllButton({
    required InvPalette palette,
    required VoidCallback onTap,
    int? count,
  }) {
    return OutlinedButton(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        foregroundColor: InvPalette.primaryIndigo,
        backgroundColor: InvPalette.primaryIndigoSoft,
        side: BorderSide(
          color: InvPalette.primaryIndigo.withValues(alpha: 0.28),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        minimumSize: const Size(0, 34),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            count != null && count > 0 ? 'Explore All ($count)' : 'Explore All',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(width: 5),
          const Icon(Icons.arrow_forward_rounded, size: 15),
        ],
      ),
    );
  }

  Widget _buildBentoKpiCard({
    required InvPalette palette,
    required String title,
    required String value,
    required String deltaLabel,
    required Color deltaColor,
    required Color deltaBg,
    required String subtitle,
    required IconData icon,
    required Color accentColor,
    Color? highlightBorder,
    required VoidCallback onTap,
  }) {
    return BentoCard(
      palette: palette,
      onTap: onTap,
      accentBorderColor: highlightBorder,
      topStripeColor: accentColor,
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
                  color: accentColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 19, color: accentColor),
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
                    fontSize: 23,
                    fontWeight: FontWeight.w800,
                    color: palette.textPrimary,
                    letterSpacing: -0.5,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 3.5,
                ),
                decoration: BoxDecoration(
                  color: deltaBg,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  deltaLabel,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: deltaColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(
                Icons.arrow_outward_rounded,
                size: 13.5,
                color: accentColor,
              ),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                    color: palette.textSecondary,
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

  // --------------------------------------------------------------------------
  // MONTHLY STOCK MOVEMENT (JAN-DEC) GROUPED BAR CHART + YEAR SELECTOR
  // --------------------------------------------------------------------------
  Widget _buildMonthlyMovementChartCard({
    required InvPalette palette,
    required List<_MisMonthlyBarPoint> points,
    required List<int> yearOptions,
  }) {
    final int maxQty = points.fold<int>(
      10,
          (prev, p) => max(prev, max(p.inwardQty, p.outwardQty)),
    );
    final bool hasAnyData =
    points.any((p) => p.inwardQty > 0 || p.outwardQty > 0);

    return BentoCard(
      palette: palette,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 10,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Monthly Stock Movement ($_selectedChartYear)',
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                      color: palette.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Hover any month bar to view exact GRN Inward vs Material Issue units & value',
                    style: TextStyle(
                      fontSize: 12,
                      color: palette.textSecondary,
                    ),
                  ),
                ],
              ),
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 8,
                children: [
                  _buildChartLegend(
                    const Color(0xFF10B981),
                    'Inward (GRN)',
                    palette,
                  ),
                  _buildChartLegend(
                    const Color(0xFFF43F5E),
                    'Issue (Out)',
                    palette,
                  ),
                  Container(
                    height: 34,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: palette.cardElevated,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: palette.border),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.calendar_today_outlined,
                          size: 14,
                          color: palette.textSecondary,
                        ),
                        const SizedBox(width: 6),
                        DropdownButtonHideUnderline(
                          child: DropdownButton<int>(
                            value: yearOptions.contains(_selectedChartYear)
                                ? _selectedChartYear
                                : yearOptions.last,
                            dropdownColor: palette.cardBg,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: palette.textPrimary,
                            ),
                            items: yearOptions
                                .map(
                                  (y) => DropdownMenuItem<int>(
                                value: y,
                                child: Text('Year: $y'),
                              ),
                            )
                                .toList(),
                            onChanged: (val) {
                              if (val != null) {
                                setState(() => _selectedChartYear = val);
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 20),
          SizedBox(
            height: 225,
            child: !hasAnyData
                ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.bar_chart_rounded,
                    size: 40,
                    color: palette.textMuted.withValues(alpha: 0.5),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'No inward/issue transactions recorded in $_selectedChartYear yet.',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: palette.textSecondary,
                    ),
                  ),
                ],
              ),
            )
                : Stack(
              children: [
                Positioned.fill(
                  bottom: 24,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: List.generate(
                      4,
                          (_) => Divider(
                        height: 1,
                        color: palette.border.withValues(alpha: 0.7),
                      ),
                    ),
                  ),
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: points.map((p) {
                    final double inFactor = p.inwardQty / maxQty;
                    final double outFactor = p.outwardQty / maxQty;
                    final int net = p.inwardQty - p.outwardQty;

                    return Expanded(
                      child: Tooltip(
                        message:
                        '${p.monthLabel} $_selectedChartYear\nInward: +${p.inwardQty} (${InvFormatters.formatInrCompact(p.inwardVal)})\nIssued: -${p.outwardQty} (${InvFormatters.formatInrCompact(p.outwardVal)})\nNet Flow: ${net >= 0 ? '+' : ''}$net',
                        child: Padding(
                          padding:
                          const EdgeInsets.symmetric(horizontal: 3),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              Expanded(
                                child: Row(
                                  mainAxisAlignment:
                                  MainAxisAlignment.center,
                                  crossAxisAlignment:
                                  CrossAxisAlignment.end,
                                  children: [
                                    Flexible(
                                      child: FractionallySizedBox(
                                        heightFactor: p.inwardQty > 0
                                            ? inFactor.clamp(0.06, 1.0)
                                            : 0.02,
                                        child: Container(
                                          width: 11,
                                          decoration: BoxDecoration(
                                            color: p.inwardQty > 0
                                                ? const Color(0xFF10B981)
                                                : palette.border,
                                            borderRadius:
                                            const BorderRadius
                                                .vertical(
                                              top: Radius.circular(4),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 3),
                                    Flexible(
                                      child: FractionallySizedBox(
                                        heightFactor: p.outwardQty > 0
                                            ? outFactor.clamp(0.06, 1.0)
                                            : 0.02,
                                        child: Container(
                                          width: 11,
                                          decoration: BoxDecoration(
                                            color: p.outwardQty > 0
                                                ? const Color(0xFFF43F5E)
                                                : palette.border,
                                            borderRadius:
                                            const BorderRadius
                                                .vertical(
                                              top: Radius.circular(4),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                p.monthLabel,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: (p.inwardQty > 0 ||
                                      p.outwardQty > 0)
                                      ? FontWeight.w800
                                      : FontWeight.w500,
                                  color: (p.inwardQty > 0 ||
                                      p.outwardQty > 0)
                                      ? palette.textPrimary
                                      : palette.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChartLegend(Color color, String label, InvPalette palette) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: palette.textSecondary,
          ),
        ),
      ],
    );
  }

  // --------------------------------------------------------------------------
  // CUSTOMPAINTER DONUT CHART FOR CATEGORY VALUATION BREAKDOWN
  // --------------------------------------------------------------------------
  Widget _buildCategoryDonutCard(
      InvPalette palette,
      MisDashboardSummary summary,
      ) {
    const colors = [
      InvPalette.primaryIndigo,
      InvPalette.accentTeal,
      InvPalette.amberText,
      InvPalette.accentCobalt,
    ];

    return BentoCard(
      palette: palette,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Category Capital Distribution',
            style: TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w700,
              color: palette.textPrimary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'Inventory valuation split by industrial class',
            style: TextStyle(fontSize: 12, color: palette.textSecondary),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              SizedBox(
                width: 135,
                height: 135,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    CustomPaint(
                      size: const Size(135, 135),
                      painter: _CategoryDonutChartPainter(
                        categories: summary.categoryBreakdown,
                        colors: colors,
                        bgTrackColor: palette.border,
                      ),
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          InvFormatters.formatInrCompact(
                            summary.totalValuation,
                          ),
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                            color: palette.textPrimary,
                          ),
                        ),
                        Text(
                          'Total Value',
                          style: TextStyle(
                            fontSize: 10.5,
                            color: palette.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  children: List.generate(
                    summary.categoryBreakdown.length,
                        (i) {
                      final cat = summary.categoryBreakdown[i];
                      final color = colors[i % colors.length];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Row(
                                children: [
                                  Container(
                                    width: 9,
                                    height: 9,
                                    decoration: BoxDecoration(
                                      color: color,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 7),
                                  Expanded(
                                    child: Text(
                                      '${cat.category} (${cat.skuCount})',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: palette.textPrimary,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Text(
                              '${cat.percentage.toStringAsFixed(1)}%',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: palette.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // --------------------------------------------------------------------------
  // EXPIRY ALERTS PREVIEW CARD (MAX 4 ITEMS + EXPLORE ALL)
  // --------------------------------------------------------------------------
  Widget _buildMiniFilterPill({
    required String label,
    required bool active,
    required InvPalette palette,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(7),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4.5),
        decoration: BoxDecoration(
          color: active ? InvPalette.primaryIndigo : palette.cardElevated,
          borderRadius: BorderRadius.circular(7),
          border: Border.all(
            color: active ? InvPalette.primaryIndigo : palette.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: active ? Colors.white : palette.textSecondary,
          ),
        ),
      ),
    );
  }

  Widget _buildExpiryAlertsCard(
      BuildContext context,
      InvPalette palette, {
        required bool isMobile,
      }) {
    const int previewLimit = 4;
    final allAlerts = _ExpiryAlertEntry.fromProducts(_service.products);
    final expiredCount = allAlerts.where((e) => e.isExpired).length;
    final soonCount = allAlerts.where((e) => !e.isExpired).length;

    final filteredAll = allAlerts.where((e) {
      if (_expiryFilter == 'Expired') return e.isExpired;
      if (_expiryFilter == 'Soon') return !e.isExpired;
      return true;
    }).toList();

    final previewItems = filteredAll.take(previewLimit).toList();

    return BentoCard(
      palette: palette,
      topStripeColor: InvPalette.roseText,
      padding: EdgeInsets.all(isMobile ? 14 : 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: palette.rosePillBg,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(
                  Icons.event_busy_rounded,
                  color: palette.rosePillText,
                  size: 19,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Expiry Alerts (Shelf-Life Monitor)',
                      style: TextStyle(
                        fontSize: isMobile ? 14.5 : 15.5,
                        fontWeight: FontWeight.w800,
                        color: palette.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$expiredCount Expired • $soonCount Expiring within 30 days',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: palette.textSecondary,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              _buildExploreAllButton(
                palette: palette,
                count: allAlerts.length,
                onTap: () => _openExpiryAlertsFullScreen(context),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _buildMiniFilterPill(
                label: 'All (${allAlerts.length})',
                active: _expiryFilter == 'All',
                palette: palette,
                onTap: () => setState(() => _expiryFilter = 'All'),
              ),
              _buildMiniFilterPill(
                label: 'Expired ($expiredCount)',
                active: _expiryFilter == 'Expired',
                palette: palette,
                onTap: () => setState(() => _expiryFilter = 'Expired'),
              ),
              _buildMiniFilterPill(
                label: '≤ 30 Days ($soonCount)',
                active: _expiryFilter == 'Soon',
                palette: palette,
                onTap: () => setState(() => _expiryFilter = 'Soon'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (previewItems.isEmpty)
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: palette.emeraldPillBg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                'No expired or soon-to-expire stock batches right now.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: palette.emeraldPillText,
                ),
              ),
            )
          else ...[
            ...previewItems.map(
                  (entry) => _ExpiryAlertRowCard(
                entry: entry,
                palette: palette,
                onActionTap: () => _service.navigateToTab(3),
              ),
            ),
            if (filteredAll.length > previewLimit)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Showing ${previewItems.length} of ${filteredAll.length} expiry alerts',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: palette.textSecondary,
                      ),
                    ),
                    TextButton(
                      onPressed: () => _openExpiryAlertsFullScreen(context),
                      style: TextButton.styleFrom(
                        foregroundColor: InvPalette.primaryIndigo,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: Text(
                        'View all ${filteredAll.length} →',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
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

  // --------------------------------------------------------------------------
  // CRITICAL REORDER WATCHLIST PREVIEW CARD (TOP 5 ITEMS + EXPLORE ALL)
  // --------------------------------------------------------------------------
  Widget _buildCriticalWatchlistCard(
      BuildContext context,
      InvPalette palette,
      List<ProductModel> criticalItems, {
        required bool isMobile,
      }) {
    const int previewLimit = 5;
    final previewItems = criticalItems.take(previewLimit).toList();

    return BentoCard(
      palette: palette,
      padding: EdgeInsets.all(isMobile ? 14 : 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: palette.rosePillBg,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(
                  Icons.notification_important_outlined,
                  color: palette.rosePillText,
                  size: 19,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Critical Reorder & Low-Stock Watchlist',
                      style: TextStyle(
                        fontSize: isMobile ? 14.5 : 15.5,
                        fontWeight: FontWeight.w800,
                        color: palette.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${criticalItems.length} SKUs require immediate GRN replenishment',
                      style: TextStyle(
                        fontSize: 12,
                        color: palette.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              _buildExploreAllButton(
                palette: palette,
                count: criticalItems.length,
                onTap: () => _openCriticalWatchlistFullScreen(context),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (criticalItems.isEmpty)
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: palette.emeraldPillBg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Center(
                child: Text(
                  'All active SKUs are stocked above their minimum safety reorder levels.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: palette.emeraldPillText,
                  ),
                ),
              ),
            )
          else if (isMobile) ...[
            ...previewItems.map(
                  (item) => _WatchlistMobileItemCard(
                item: item,
                palette: palette,
                onReceiveGrn: () => StockLedgerScreen.showGrnInwardModal(
                  context,
                  _service,
                  preselectedProduct: item,
                ),
              ),
            ),
            if (criticalItems.length > previewLimit)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () => _openCriticalWatchlistFullScreen(context),
                    icon: const Icon(Icons.open_in_new_rounded, size: 15),
                    label: Text(
                      'Explore All ${criticalItems.length} Critical SKUs',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: InvPalette.primaryIndigo,
                      backgroundColor: InvPalette.primaryIndigoSoft,
                      side: BorderSide(
                        color: InvPalette.primaryIndigo.withValues(alpha: 0.28),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                ),
              ),
          ] else
            _WatchlistPreviewTable(
              palette: palette,
              items: previewItems,
              totalCount: criticalItems.length,
              onReceiveGrn: (item) => StockLedgerScreen.showGrnInwardModal(
                context,
                _service,
                preselectedProduct: item,
              ),
              onExploreAll: () => _openCriticalWatchlistFullScreen(context),
            ),
        ],
      ),
    );
  }
}

// ============================================================================
// SHARED DATA MODEL & ROW WIDGETS FOR EXPIRY ALERTS
// ============================================================================
class _ExpiryAlertEntry {
  final ProductModel product;
  final DateTime expiryDate;
  final int daysLeft;
  final bool isExpired;

  const _ExpiryAlertEntry({
    required this.product,
    required this.expiryDate,
    required this.daysLeft,
    required this.isExpired,
  });

  static List<_ExpiryAlertEntry> fromProducts(List<ProductModel> products) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final results = <_ExpiryAlertEntry>[];

    for (final p in products) {
      final exp = p.expiryDate;
      if (exp == null) continue;
      final expDay = DateTime(exp.year, exp.month, exp.day);
      final daysLeft = expDay.difference(today).inDays;

      if (daysLeft <= 30) {
        results.add(
          _ExpiryAlertEntry(
            product: p,
            expiryDate: expDay,
            daysLeft: daysLeft,
            isExpired: daysLeft < 0,
          ),
        );
      }
    }

    results.sort((a, b) => a.daysLeft.compareTo(b.daysLeft));
    return results;
  }

  static String formatShortDate(DateTime dt) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${dt.day.toString().padLeft(2, '0')} ${months[dt.month - 1]} ${dt.year}';
  }

  String get statusLabel => isExpired
      ? 'Expired ${daysLeft.abs()}d ago'
      : (daysLeft == 0 ? 'Expires Today' : '${daysLeft}d left');
}

class _ExpiryAlertRowCard extends StatelessWidget {
  final _ExpiryAlertEntry entry;
  final InvPalette palette;
  final VoidCallback onActionTap;

  const _ExpiryAlertRowCard({
    required this.entry,
    required this.palette,
    required this.onActionTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = entry.product;
    final Color badgeText =
    entry.isExpired ? palette.rosePillText : palette.amberPillText;
    final Color badgeBg =
    entry.isExpired ? palette.rosePillBg : palette.amberPillBg;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: palette.cardElevated,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: entry.isExpired
              ? palette.rosePillText.withValues(alpha: 0.4)
              : palette.border,
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  p.productName,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: palette.textPrimary,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 3),
                Text(
                  '${p.skuCode} • ${p.warehouseName} (${p.binCode})',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: palette.textSecondary,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  'Expiry: ${_ExpiryAlertEntry.formatShortDate(entry.expiryDate)} • Stock: ${p.currentStock} ${p.uom}',
                  style: TextStyle(
                    fontSize: 11,
                    color: palette.textMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 3.5,
                ),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  entry.statusLabel,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: badgeText,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              InkWell(
                onTap: onActionTap,
                child: Text(
                  entry.isExpired ? 'Write-off →' : 'Issue First →',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: entry.isExpired
                        ? palette.rosePillText
                        : InvPalette.primaryIndigo,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// DEDICATED FULL SCREEN: EXPIRY ALERTS (EXPLORE ALL)
// ============================================================================
class _ExpiryAlertsFullScreen extends StatefulWidget {
  final InventoryService service;
  final String initialFilter;

  const _ExpiryAlertsFullScreen({
    required this.service,
    this.initialFilter = 'All',
  });

  @override
  State<_ExpiryAlertsFullScreen> createState() =>
      _ExpiryAlertsFullScreenState();
}

class _ExpiryAlertsFullScreenState extends State<_ExpiryAlertsFullScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  late String _filter;

  @override
  void initState() {
    super.initState();
    _filter = widget.initialFilter;
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Widget _buildFilterChip(String label, String keyVal, InvPalette palette) {
    final bool active = _filter == keyVal;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => setState(() => _filter = keyVal),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: active ? InvPalette.primaryIndigo : palette.cardBg,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: active ? InvPalette.primaryIndigo : palette.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: active ? Colors.white : palette.textSecondary,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.service,
      builder: (context, _) {
        final palette = widget.service.palette;
        final allAlerts =
        _ExpiryAlertEntry.fromProducts(widget.service.products);
        final expiredCount = allAlerts.where((e) => e.isExpired).length;
        final soonCount = allAlerts.where((e) => !e.isExpired).length;

        final q = _searchCtrl.text.trim().toLowerCase();
        final filtered = allAlerts.where((e) {
          if (_filter == 'Expired' && !e.isExpired) return false;
          if (_filter == 'Soon' && e.isExpired) return false;
          if (q.isEmpty) return true;
          final p = e.product;
          return p.skuCode.toLowerCase().contains(q) ||
              p.productName.toLowerCase().contains(q) ||
              p.warehouseName.toLowerCase().contains(q) ||
              p.binCode.toLowerCase().contains(q);
        }).toList();

        return Scaffold(
          backgroundColor: palette.canvasBg,
          body: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final bool isMobile = constraints.maxWidth < 720;

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // STICKY FULL-SCREEN HEADER
                    Container(
                      decoration: BoxDecoration(
                        color: palette.glassHeader,
                        border: Border(
                          bottom: BorderSide(color: palette.border),
                        ),
                      ),
                      padding: EdgeInsets.symmetric(
                        horizontal: isMobile ? 16 : 24,
                        vertical: 14,
                      ),
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 14,
                        runSpacing: 12,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              OutlinedButton.icon(
                                onPressed: () => Navigator.of(context).pop(),
                                icon: const Icon(
                                  Icons.arrow_back_rounded,
                                  size: 16,
                                ),
                                label: Text(isMobile ? 'Back' : 'Dashboard'),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: palette.textPrimary,
                                  backgroundColor: palette.cardElevated,
                                  side: BorderSide(color: palette.border),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 10,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(9),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 14),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Expiry Alerts (Shelf-Life Monitor)',
                                    style: TextStyle(
                                      fontSize: isMobile ? 16.5 : 19,
                                      fontWeight: FontWeight.w800,
                                      color: palette.textPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '$expiredCount Expired • $soonCount Expiring within 30 days',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: palette.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          SizedBox(
                            width: isMobile ? double.infinity : 300,
                            height: 38,
                            child: TextField(
                              controller: _searchCtrl,
                              onChanged: (_) => setState(() {}),
                              style: TextStyle(
                                fontSize: 13,
                                color: palette.textPrimary,
                              ),
                              decoration: InputDecoration(
                                hintText:
                                'Search SKU, product, warehouse, bin...',
                                hintStyle: TextStyle(
                                  fontSize: 12.5,
                                  color: palette.textMuted,
                                ),
                                prefixIcon: Icon(
                                  Icons.search_rounded,
                                  size: 18,
                                  color: palette.textSecondary,
                                ),
                                suffixIcon: _searchCtrl.text.isNotEmpty
                                    ? IconButton(
                                  icon: Icon(
                                    Icons.close_rounded,
                                    size: 15,
                                    color: palette.textSecondary,
                                  ),
                                  onPressed: () {
                                    _searchCtrl.clear();
                                    setState(() {});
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
                          ),
                        ],
                      ),
                    ),

                    // FILTER BAR
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        isMobile ? 16 : 24,
                        16,
                        isMobile ? 16 : 24,
                        12,
                      ),
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              _buildFilterChip(
                                'All (${allAlerts.length})',
                                'All',
                                palette,
                              ),
                              _buildFilterChip(
                                'Expired ($expiredCount)',
                                'Expired',
                                palette,
                              ),
                              _buildFilterChip(
                                '≤ 30 Days ($soonCount)',
                                'Soon',
                                palette,
                              ),
                            ],
                          ),
                          Text(
                            'Showing ${filtered.length} item${filtered.length == 1 ? '' : 's'}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: palette.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),

                    // FULL LIST CONTENT
                    Expanded(
                      child: filtered.isEmpty
                          ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Container(
                            constraints:
                            const BoxConstraints(maxWidth: 460),
                            padding: const EdgeInsets.all(28),
                            decoration: BoxDecoration(
                              color: palette.cardBg,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: palette.border),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.verified_outlined,
                                  size: 40,
                                  color: palette.emeraldPillText,
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  'No Expiry Alerts Found',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                    color: palette.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  q.isNotEmpty
                                      ? 'No items matched "$q". Try a different keyword.'
                                      : 'All stock batches are safely within shelf life.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: palette.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      )
                          : ListView.builder(
                        padding: EdgeInsets.fromLTRB(
                          isMobile ? 16 : 24,
                          4,
                          isMobile ? 16 : 24,
                          24,
                        ),
                        itemCount: filtered.length,
                        itemBuilder: (context, index) {
                          final entry = filtered[index];
                          return _ExpiryAlertRowCard(
                            entry: entry,
                            palette: palette,
                            onActionTap: () {
                              Navigator.of(context).pop();
                              widget.service.navigateToTab(3);
                            },
                          );
                        },
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }
}

// ============================================================================
// DEDICATED FULL SCREEN: CRITICAL REORDER & LOW-STOCK WATCHLIST (EXPLORE ALL)
// ============================================================================
class _CriticalWatchlistFullScreen extends StatefulWidget {
  final InventoryService service;

  const _CriticalWatchlistFullScreen({required this.service});

  @override
  State<_CriticalWatchlistFullScreen> createState() =>
      _CriticalWatchlistFullScreenState();
}

class _CriticalWatchlistFullScreenState
    extends State<_CriticalWatchlistFullScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  final ScrollController _horizontalCtrl = ScrollController();
  final ScrollController _verticalCtrl = ScrollController();
  String _stockFilter = 'All'; // 'All' | 'Out' | 'Low'

  @override
  void dispose() {
    _searchCtrl.dispose();
    _horizontalCtrl.dispose();
    _verticalCtrl.dispose();
    super.dispose();
  }

  Widget _buildFilterChip(String label, String keyVal, InvPalette palette) {
    final bool active = _stockFilter == keyVal;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => setState(() => _stockFilter = keyVal),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: active ? InvPalette.primaryIndigo : palette.cardBg,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: active ? InvPalette.primaryIndigo : palette.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: active ? Colors.white : palette.textSecondary,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.service,
      builder: (context, _) {
        final palette = widget.service.palette;
        final allCritical = widget.service.criticalWatchlist;
        final outCount = allCritical.where((p) => p.currentStock == 0).length;
        final lowCount = allCritical.where((p) => p.currentStock > 0).length;

        final q = _searchCtrl.text.trim().toLowerCase();
        final filtered = allCritical.where((p) {
          if (_stockFilter == 'Out' && p.currentStock != 0) return false;
          if (_stockFilter == 'Low' && p.currentStock == 0) return false;
          if (q.isEmpty) return true;
          return p.skuCode.toLowerCase().contains(q) ||
              p.productName.toLowerCase().contains(q) ||
              p.warehouseName.toLowerCase().contains(q) ||
              p.binCode.toLowerCase().contains(q);
        }).toList();

        return Scaffold(
          backgroundColor: palette.canvasBg,
          body: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final bool isMobile = constraints.maxWidth < 760;

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // STICKY HEADER
                    Container(
                      decoration: BoxDecoration(
                        color: palette.glassHeader,
                        border: Border(
                          bottom: BorderSide(color: palette.border),
                        ),
                      ),
                      padding: EdgeInsets.symmetric(
                        horizontal: isMobile ? 16 : 24,
                        vertical: 14,
                      ),
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 14,
                        runSpacing: 12,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              OutlinedButton.icon(
                                onPressed: () => Navigator.of(context).pop(),
                                icon: const Icon(
                                  Icons.arrow_back_rounded,
                                  size: 16,
                                ),
                                label: Text(isMobile ? 'Back' : 'Dashboard'),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: palette.textPrimary,
                                  backgroundColor: palette.cardElevated,
                                  side: BorderSide(color: palette.border),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 10,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(9),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 14),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Critical Reorder & Low-Stock Watchlist',
                                    style: TextStyle(
                                      fontSize: isMobile ? 16 : 19,
                                      fontWeight: FontWeight.w800,
                                      color: palette.textPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${allCritical.length} SKUs require immediate GRN replenishment',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: palette.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          SizedBox(
                            width: isMobile ? double.infinity : 300,
                            height: 38,
                            child: TextField(
                              controller: _searchCtrl,
                              onChanged: (_) => setState(() {}),
                              style: TextStyle(
                                fontSize: 13,
                                color: palette.textPrimary,
                              ),
                              decoration: InputDecoration(
                                hintText:
                                'Search SKU, product, warehouse, bin...',
                                hintStyle: TextStyle(
                                  fontSize: 12.5,
                                  color: palette.textMuted,
                                ),
                                prefixIcon: Icon(
                                  Icons.search_rounded,
                                  size: 18,
                                  color: palette.textSecondary,
                                ),
                                suffixIcon: _searchCtrl.text.isNotEmpty
                                    ? IconButton(
                                  icon: Icon(
                                    Icons.close_rounded,
                                    size: 15,
                                    color: palette.textSecondary,
                                  ),
                                  onPressed: () {
                                    _searchCtrl.clear();
                                    setState(() {});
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
                          ),
                        ],
                      ),
                    ),

                    // FILTER BAR
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        isMobile ? 16 : 24,
                        16,
                        isMobile ? 16 : 24,
                        12,
                      ),
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              _buildFilterChip(
                                'All (${allCritical.length})',
                                'All',
                                palette,
                              ),
                              _buildFilterChip(
                                'Out of Stock ($outCount)',
                                'Out',
                                palette,
                              ),
                              _buildFilterChip(
                                'Low Stock ($lowCount)',
                                'Low',
                                palette,
                              ),
                            ],
                          ),
                          Text(
                            'Showing ${filtered.length} of ${allCritical.length} SKUs',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: palette.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),

                    // FULL LIST BODY
                    Expanded(
                      child: filtered.isEmpty
                          ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Container(
                            constraints:
                            const BoxConstraints(maxWidth: 460),
                            padding: const EdgeInsets.all(28),
                            decoration: BoxDecoration(
                              color: palette.cardBg,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: palette.border),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.check_circle_outline_rounded,
                                  size: 40,
                                  color: palette.emeraldPillText,
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  'No Critical SKUs Found',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                    color: palette.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  q.isNotEmpty
                                      ? 'No SKUs matched "$q".'
                                      : 'All matching items are stocked above safety levels.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: palette.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      )
                          : isMobile
                          ? ListView.builder(
                        padding: const EdgeInsets.fromLTRB(
                          16,
                          4,
                          16,
                          24,
                        ),
                        itemCount: filtered.length,
                        itemBuilder: (context, index) {
                          final item = filtered[index];
                          return _WatchlistMobileItemCard(
                            item: item,
                            palette: palette,
                            onReceiveGrn: () =>
                                StockLedgerScreen.showGrnInwardModal(
                                  context,
                                  widget.service,
                                  preselectedProduct: item,
                                ),
                          );
                        },
                      )
                          : Padding(
                        padding: const EdgeInsets.fromLTRB(
                          24,
                          0,
                          24,
                          20,
                        ),
                        child: Container(
                          decoration: BoxDecoration(
                            color: palette.cardBg,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: palette.border),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: LayoutBuilder(
                            builder: (context, tableBox) {
                              final double tableWidth =
                              max(940.0, tableBox.maxWidth);
                              return Scrollbar(
                                controller: _horizontalCtrl,
                                thumbVisibility: tableWidth >
                                    tableBox.maxWidth + 1,
                                child: SingleChildScrollView(
                                  controller: _horizontalCtrl,
                                  scrollDirection: Axis.horizontal,
                                  child: SizedBox(
                                    width: tableWidth,
                                    height: tableBox.maxHeight,
                                    child: Column(
                                      crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                      children: [
                                        _WatchlistTableHeader(
                                          palette: palette,
                                        ),
                                        Expanded(
                                          child: Scrollbar(
                                            controller: _verticalCtrl,
                                            thumbVisibility: true,
                                            child: ListView.builder(
                                              controller:
                                              _verticalCtrl,
                                              itemCount:
                                              filtered.length,
                                              itemExtent: 56,
                                              itemBuilder:
                                                  (context, index) {
                                                final item =
                                                filtered[index];
                                                return _WatchlistTableRow(
                                                  item: item,
                                                  index: index,
                                                  isLast: index ==
                                                      filtered.length -
                                                          1,
                                                  palette: palette,
                                                  onReceiveGrn: () =>
                                                      StockLedgerScreen
                                                          .showGrnInwardModal(
                                                        context,
                                                        widget.service,
                                                        preselectedProduct:
                                                        item,
                                                      ),
                                                );
                                              },
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }
}

// ============================================================================
// COMPACT 5-ROW PREVIEW TABLE FOR DASHBOARD + REUSABLE TABLE ROW/HEADER
// ============================================================================
class _WatchlistTableHeader extends StatelessWidget {
  final InvPalette palette;

  const _WatchlistTableHeader({required this.palette});

  static const _columns = [
    (label: 'SKU CODE', flex: 11),
    (label: 'PRODUCT NAME', flex: 23),
    (label: 'WAREHOUSE & BIN', flex: 20),
    (label: 'CURRENT STOCK', flex: 11),
    (label: 'MIN SAFETY LEVEL', flex: 11),
    (label: 'STATUS', flex: 11),
    (label: 'REPLENISH ACTION', flex: 13),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: palette.cardElevated,
        border: Border(bottom: BorderSide(color: palette.border)),
      ),
      child: Row(
        children: _columns.map((col) {
          return Expanded(
            flex: col.flex,
            child: Padding(
              padding: const EdgeInsets.only(right: 10),
              child: Text(
                col.label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.3,
                  color: palette.textSecondary,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _WatchlistTableRow extends StatelessWidget {
  final ProductModel item;
  final int index;
  final bool isLast;
  final InvPalette palette;
  final VoidCallback onReceiveGrn;

  const _WatchlistTableRow({
    required this.item,
    required this.index,
    required this.isLast,
    required this.palette,
    required this.onReceiveGrn,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: index.isOdd
            ? palette.cardElevated.withValues(alpha: 0.35)
            : palette.cardBg,
        border: isLast
            ? null
            : Border(bottom: BorderSide(color: palette.border)),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 11,
            child: Padding(
              padding: const EdgeInsets.only(right: 10),
              child: Text(
                item.skuCode,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 12.5,
                  color: InvPalette.primaryIndigo,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
          Expanded(
            flex: 23,
            child: Padding(
              padding: const EdgeInsets.only(right: 10),
              child: Text(
                item.productName,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                  color: palette.textPrimary,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
          Expanded(
            flex: 20,
            child: Padding(
              padding: const EdgeInsets.only(right: 10),
              child: Align(
                alignment: Alignment.centerLeft,
                child: BinLocationTag(
                  warehouseName: item.warehouseName,
                  binCode: item.binCode,
                  palette: palette,
                ),
              ),
            ),
          ),
          Expanded(
            flex: 11,
            child: Padding(
              padding: const EdgeInsets.only(right: 10),
              child: Text(
                '${item.currentStock} ${item.uom}',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                  color: item.currentStock == 0
                      ? palette.rosePillText
                      : palette.amberPillText,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
          Expanded(
            flex: 11,
            child: Padding(
              padding: const EdgeInsets.only(right: 10),
              child: Text(
                '${item.minReorderLevel} ${item.uom}',
                style: TextStyle(
                  fontSize: 13,
                  color: palette.textSecondary,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
          Expanded(
            flex: 11,
            child: Padding(
              padding: const EdgeInsets.only(right: 10),
              child: Align(
                alignment: Alignment.centerLeft,
                child: GlowingStatusBadge.fromHealth(item.health, palette),
              ),
            ),
          ),
          Expanded(
            flex: 13,
            child: Align(
              alignment: Alignment.centerLeft,
              child: ElevatedButton.icon(
                onPressed: onReceiveGrn,
                icon: const Icon(Icons.south_west_rounded, size: 14),
                label: const Text(
                  'Receive GRN',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: InvPalette.primaryIndigo,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _WatchlistPreviewTable extends StatefulWidget {
  final InvPalette palette;
  final List<ProductModel> items;
  final int totalCount;
  final ValueChanged<ProductModel> onReceiveGrn;
  final VoidCallback onExploreAll;

  const _WatchlistPreviewTable({
    required this.palette,
    required this.items,
    required this.totalCount,
    required this.onReceiveGrn,
    required this.onExploreAll,
  });

  @override
  State<_WatchlistPreviewTable> createState() => _WatchlistPreviewTableState();
}

class _WatchlistPreviewTableState extends State<_WatchlistPreviewTable> {
  final ScrollController _horizontalCtrl = ScrollController();

  @override
  void dispose() {
    _horizontalCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = widget.palette;
    final bool hasMore = widget.totalCount > widget.items.length;

    return Container(
      decoration: BoxDecoration(
        color: palette.cardBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: palette.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, tableBox) {
              final double tableWidth = max(920.0, tableBox.maxWidth);
              return Scrollbar(
                controller: _horizontalCtrl,
                thumbVisibility: tableWidth > tableBox.maxWidth + 1,
                child: SingleChildScrollView(
                  controller: _horizontalCtrl,
                  scrollDirection: Axis.horizontal,
                  child: SizedBox(
                    width: tableWidth,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _WatchlistTableHeader(palette: palette),
                        ...List.generate(widget.items.length, (index) {
                          final item = widget.items[index];
                          return _WatchlistTableRow(
                            item: item,
                            index: index,
                            isLast: index == widget.items.length - 1,
                            palette: palette,
                            onReceiveGrn: () => widget.onReceiveGrn(item),
                          );
                        }),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
            decoration: BoxDecoration(
              color: palette.cardElevated.withValues(alpha: 0.6),
              border: Border(top: BorderSide(color: palette.border)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  hasMore
                      ? 'Showing top ${widget.items.length} of ${widget.totalCount} Critical SKUs'
                      : 'Total: ${widget.totalCount} Critical SKU${widget.totalCount == 1 ? '' : 's'}',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: palette.textSecondary,
                  ),
                ),
                if (hasMore)
                  InkWell(
                    onTap: widget.onExploreAll,
                    child: Text(
                      'Explore All ${widget.totalCount} SKUs →',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: InvPalette.primaryIndigo,
                      ),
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

class _WatchlistMobileItemCard extends StatelessWidget {
  final ProductModel item;
  final InvPalette palette;
  final VoidCallback onReceiveGrn;

  const _WatchlistMobileItemCard({
    required this.item,
    required this.palette,
    required this.onReceiveGrn,
  });

  @override
  Widget build(BuildContext context) {
    final bool isOut = item.currentStock == 0;
    final int deficit =
    (item.minReorderLevel - item.currentStock).clamp(0, 999999);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: palette.cardElevated,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isOut
              ? palette.rosePillText.withValues(alpha: 0.35)
              : palette.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: InvPalette.primaryIndigo.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  item.skuCode,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: InvPalette.primaryIndigo,
                  ),
                ),
              ),
              const Spacer(),
              GlowingStatusBadge.fromHealth(item.health, palette),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            item.productName,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: palette.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          BinLocationTag(
            warehouseName: item.warehouseName,
            binCode: item.binCode,
            palette: palette,
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: palette.cardBg,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: palette.border),
                  ),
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
                      const SizedBox(height: 3),
                      Text(
                        '${item.currentStock} ${item.uom}',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: isOut
                              ? palette.rosePillText
                              : palette.amberPillText,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: palette.cardBg,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: palette.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'MIN SAFETY LEVEL',
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                          color: palette.textMuted,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${item.minReorderLevel} ${item.uom}${deficit > 0 ? ' (-$deficit)' : ''}',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: palette.textPrimary,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 11),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: onReceiveGrn,
              icon: const Icon(Icons.south_west_rounded, size: 15),
              label: const Text(
                'Receive GRN',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: InvPalette.primaryIndigo,
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(vertical: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MisMonthlyBarPoint {
  final String monthLabel;
  int inwardQty = 0;
  double inwardVal = 0.0;
  int outwardQty = 0;
  double outwardVal = 0.0;

  _MisMonthlyBarPoint({required this.monthLabel});
}

// ============================================================================
// MODULE LAUNCHER CARD WIDGET (UNIFIED EMERALD/TEAL BENTO THEME)
// ============================================================================
class _LauncherModuleItem {
  final int tabIndex;
  final String title;
  final String subtitle;
  final IconData icon;
  final Color accentColor;
  final String? badgeText;

  const _LauncherModuleItem({
    required this.tabIndex,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.accentColor,
    this.badgeText,
  });
}

class _ModuleLauncherCard extends StatefulWidget {
  final _LauncherModuleItem item;
  final bool isDark;
  final InvPalette palette;
  final bool isFeatured;
  final VoidCallback onTap;

  const _ModuleLauncherCard({
    required this.item,
    required this.isDark,
    required this.palette,
    this.isFeatured = false,
    required this.onTap,
  });

  @override
  State<_ModuleLauncherCard> createState() => _ModuleLauncherCardState();
}

class _ModuleLauncherCardState extends State<_ModuleLauncherCard> {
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

// ============================================================================
// CUSTOMPAINTER: MULTI-SEGMENT DONUT CHART PAINTER
// ============================================================================
class _CategoryDonutChartPainter extends CustomPainter {
  final List<CategoryValuationMetric> categories;
  final List<Color> colors;
  final Color bgTrackColor;

  _CategoryDonutChartPainter({
    required this.categories,
    required this.colors,
    required this.bgTrackColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const double strokeW = 16.0;
    final Offset center = Offset(size.width / 2, size.height / 2);
    final double radius = (min(size.width, size.height) - strokeW) / 2;
    final Rect rect = Rect.fromCircle(center: center, radius: radius);

    final trackPaint = Paint()
      ..color = bgTrackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeW;
    canvas.drawCircle(center, radius, trackPaint);

    double startAngle = -pi / 2;
    for (int i = 0; i < categories.length; i++) {
      final double pct = categories[i].percentage / 100.0;
      if (pct <= 0) continue;
      final double sweepAngle = (2 * pi * pct) - 0.04;
      final segPaint = Paint()
        ..color = colors[i % colors.length]
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeW
        ..strokeCap = StrokeCap.round;

      canvas.drawArc(rect, startAngle, max(0.05, sweepAngle), false, segPaint);
      startAngle += 2 * pi * pct;
    }
  }

  @override
  bool shouldRepaint(covariant _CategoryDonutChartPainter oldDelegate) => true;
}