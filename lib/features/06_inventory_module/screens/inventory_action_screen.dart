import 'dart:math';
import 'package:flutter/material.dart';
import '../../07_purchase_module/models/purchase_models.dart';
import '../../07_purchase_module/services/purchase_service.dart';
import '../../07_purchase_module/widgets/action_shared_widgets.dart';
import '../models/inventory_models.dart';
import '../services/inventory_service.dart';
import '../theme/inventory_theme.dart';
import '../theme/erp_confirm_popup.dart';
import 'product_master_screen.dart';

enum _InvActionStage {
  inProgress,
  readyToReceive,
  received,
  rejected,
}

class _InventoryActionEntry {
  final String refKey;
  final String primaryNo;
  final String? secondaryNo;
  final String skuCode;
  final String productName;
  final String warehouseName;
  final String binCode;
  final int quantity;
  final String uom;
  final double totalValue;
  final String requestedBy;
  final DateTime expectedDate;
  final DateTime? receivedDate;
  final String vendorOrStore;
  final String remarks;
  final _InvActionStage stage;
  final String statusLabel;

  // Rejection details
  final String rejectedFrom;
  final String rejectedBy;
  final String rejectionReason;
  final DateTime? rejectionDate;

  // Linked PO (needed for Attach / Delivery Done / Reject delivery actions)
  final PurchaseOrderModel? linkedOrder;

  const _InventoryActionEntry({
    required this.refKey,
    required this.primaryNo,
    this.secondaryNo,
    required this.skuCode,
    required this.productName,
    required this.warehouseName,
    required this.binCode,
    required this.quantity,
    required this.uom,
    required this.totalValue,
    required this.requestedBy,
    required this.expectedDate,
    this.receivedDate,
    this.vendorOrStore = '',
    this.remarks = '',
    required this.stage,
    required this.statusLabel,
    this.rejectedFrom = '',
    this.rejectedBy = '',
    this.rejectionReason = '',
    this.rejectionDate,
    this.linkedOrder,
  });
}

class InventoryActionScreen extends StatefulWidget {
  final InventoryService service;

  const InventoryActionScreen({super.key, required this.service});

  @override
  State<InventoryActionScreen> createState() => _InventoryActionScreenState();
}

class _InventoryActionScreenState extends State<InventoryActionScreen> {
  static const List<String> _monthLabels = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  final PurchaseService _purchaseService = PurchaseService.instance;

  String _tabFilter =
      'All'; // All | Waiting Delivery | In Progress | Delivery Done | Rejected
  String _monthFilter = 'All';
  String _yearFilter = 'All';
  int _currentPage = 0;
  int _rowsPerPage = 8;

  InventoryService get _invService => widget.service;

  @override
  void initState() {
    super.initState();
    _purchaseService.addListener(_onPurchaseChanged);
  }

  void _onPurchaseChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _purchaseService.removeListener(_onPurchaseChanged);
    super.dispose();
  }

  List<String> _getYearFilterItems(List<_InventoryActionEntry> entries) {
    final years = <int>{
      DateTime.now().year,
      ...entries.map((e) => e.expectedDate.year),
      ...entries
          .where((e) => e.receivedDate != null)
          .map((e) => e.receivedDate!.year),
    }.toList()
      ..sort((a, b) => b.compareTo(a));

    return ['All', ...years.map((y) => y.toString())];
  }

  bool _matchesMonthYear(_InventoryActionEntry e) {
    if (_monthFilter == 'All' && _yearFilter == 'All') return true;
    final DateTime refDate = e.receivedDate ?? e.expectedDate;
    final int? targetYear =
    _yearFilter == 'All' ? null : int.tryParse(_yearFilter);
    final int? targetMonth = _monthFilter == 'All'
        ? null
        : (_monthLabels.indexOf(_monthFilter) + 1);

    final yearOk = targetYear == null || refDate.year == targetYear;
    final monthOk = targetMonth == null || refDate.month == targetMonth;
    return yearOk && monthOk;
  }

  List<int?> _buildCompactPageItems(int safePage, int totalPages) {
    if (totalPages <= 7) {
      return List<int?>.generate(totalPages, (i) => i);
    }

    final pages = <int>{
      0,
      totalPages - 1,
      (safePage - 1).clamp(0, totalPages - 1),
      safePage,
      (safePage + 1).clamp(0, totalPages - 1),
    };

    if (safePage <= 2) {
      pages.addAll([1, 2, 3]);
    } else if (safePage >= totalPages - 3) {
      pages.addAll([totalPages - 4, totalPages - 3, totalPages - 2]);
    }

    final sorted = pages.toList()..sort();
    final result = <int?>[];
    for (int i = 0; i < sorted.length; i++) {
      if (i > 0 && sorted[i] - sorted[i - 1] > 1) {
        result.add(null);
      }
      result.add(sorted[i]);
    }
    return result;
  }

  List<_InventoryActionEntry> _buildAllEntries() {
    final List<_InventoryActionEntry> entries = [];
    final Set<String> handledPoIds = {};

    // 1. All Product Requests raised from Inventory
    for (final req in _invService.productRequests) {
      PurchaseOrderModel? po;
      for (final o in _purchaseService.purchaseOrders) {
        if (o.linkedRequestId == req.id || o.linkedRequestNo == req.requestNo) {
          po = o;
          break;
        }
      }

      if (po != null) {
        handledPoIds.add(po.id);
        entries.add(_entryFromPo(po, req: req));
      } else {
        final reqRejection = _purchaseService.getRejectionDetails(req.id);
        final bool isQueued =
        _purchaseService.purchaseQueue.any((q) => q.id == req.id);
        final bool isRejected =
            req.status == RequestStatus.rejected || reqRejection != null;

        entries.add(
          _InventoryActionEntry(
            refKey: req.id,
            primaryNo: req.requestNo,
            skuCode: req.skuCode,
            productName: req.productName,
            warehouseName: req.warehouseName,
            binCode: req.binCode,
            quantity: req.requestedQty,
            uom: req.uom,
            totalValue: req.estimatedTotal,
            requestedBy: req.requestedBy,
            expectedDate: req.requiredByDate,
            remarks: req.remarks,
            stage: isRejected
                ? _InvActionStage.rejected
                : _InvActionStage.inProgress,
            statusLabel: isRejected
                ? 'Rejected by Purchase'
                : (isQueued ? 'In Purchase Queue' : 'Pending in Purchase'),
            rejectedFrom: isRejected ? 'Purchase Requisition' : '',
            rejectedBy: reqRejection?.rejectedBy ?? 'Purchase Team',
            rejectionReason: reqRejection?.reason ??
                (isRejected ? 'Rejected at Purchase Requisition stage.' : ''),
            rejectionDate: isRejected ? req.createdAt : null,
          ),
        );
      }
    }

    // 2. Direct / Low-Stock Purchase Orders heading to Inventory
    for (final po in _purchaseService.purchaseOrders) {
      if (handledPoIds.contains(po.id)) continue;
      entries.add(_entryFromPo(po));
    }

    return entries;
  }

  _InventoryActionEntry _entryFromPo(
      PurchaseOrderModel po, {
        ProductRequestModel? req,
      }) {
    late final _InvActionStage stage;
    late final String statusLabel;
    String rejectedFrom = '';
    String rejectedBy = '';
    String rejectionReason = '';
    DateTime? rejectionDate;

    if (po.isRejectedByInventory) {
      stage = _InvActionStage.rejected;
      statusLabel = 'Rejected by Inventory';
      rejectedFrom = 'Inventory Team';
      rejectedBy = po.inventoryRejectedBy.isNotEmpty
          ? po.inventoryRejectedBy
          : 'Inventory Staff';
      rejectionReason = po.inventoryRejectionReason;
      rejectionDate = po.inventoryRejectionDate;
    } else if (po.isReceivedInInventory) {
      stage = _InvActionStage.received;
      statusLabel = 'Delivery Done';
    } else if (po.approvalStatus == AccountsApprovalStatus.rejected) {
      stage = _InvActionStage.rejected;
      statusLabel = 'Rejected';
      rejectedFrom = 'Purchase';
      rejectedBy = 'Purchase Team';
      rejectionReason = po.rejectionReason;
      rejectionDate = po.approvalDate;
    } else {
      stage = _InvActionStage.readyToReceive;
      statusLabel = 'Ordered • Waiting Delivery';
    }

    return _InventoryActionEntry(
      refKey: po.id,
      primaryNo: req?.requestNo ?? po.poNumber,
      secondaryNo: req != null ? po.poNumber : po.linkedRequestNo,
      skuCode: po.skuCode,
      productName: po.productName,
      warehouseName: po.warehouseName,
      binCode: po.binCode,
      quantity: po.quantity,
      uom: po.uom,
      totalValue: po.totalPrice,
      requestedBy: req?.requestedBy ?? po.recipientName,
      expectedDate: po.expectedArrivalDate,
      receivedDate: po.receivedDate,
      vendorOrStore: po.companyOrStoreName,
      remarks: po.remarks.isNotEmpty ? po.remarks : (req?.remarks ?? ''),
      stage: stage,
      statusLabel: statusLabel,
      rejectedFrom: rejectedFrom,
      rejectedBy: rejectedBy,
      rejectionReason: rejectionReason,
      rejectionDate: rejectionDate,
      linkedOrder: po,
    );
  }

  List<_InventoryActionEntry> _applySearchAndTab(
      List<_InventoryActionEntry> all,
      ) {
    final q = _invService.globalSearchQuery.toLowerCase();
    return all.where((e) {
      if (!_matchesMonthYear(e)) return false;

      final matchesSearch = q.isEmpty ||
          e.primaryNo.toLowerCase().contains(q) ||
          (e.secondaryNo?.toLowerCase().contains(q) ?? false) ||
          e.skuCode.toLowerCase().contains(q) ||
          e.productName.toLowerCase().contains(q) ||
          e.vendorOrStore.toLowerCase().contains(q) ||
          e.requestedBy.toLowerCase().contains(q);

      if (!matchesSearch) return false;

      if (_tabFilter == 'Waiting Delivery') {
        return e.stage == _InvActionStage.readyToReceive;
      } else if (_tabFilter == 'In Progress') {
        return e.stage == _InvActionStage.inProgress;
      } else if (_tabFilter == 'Delivery Done') {
        return e.stage == _InvActionStage.received;
      } else if (_tabFilter == 'Rejected') {
        return e.stage == _InvActionStage.rejected;
      }
      return true;
    }).toList();
  }

  // ==========================================================================
  // INVENTORY-ONLY DIALOGS: DELIVERY DONE & REJECT DELIVERY
  // ==========================================================================
  ProductModel? _findExistingProductForPo(PurchaseOrderModel po) {
    final poSku = po.skuCode.trim().toLowerCase();
    final poName =
    po.productName.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();
    final bool isPlaceholderSku =
        poSku.isEmpty || poSku == 'new-item' || poSku == 'tbd';

    for (final p in _invService.products) {
      if (p.id == po.productId) return p;
      if (!isPlaceholderSku && p.skuCode.trim().toLowerCase() == poSku) {
        return p;
      }
      final pName =
      p.productName.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();
      if (poName.isNotEmpty && pName == poName) return p;
    }
    return null;
  }

  Future<void> _showConfirmReceiveDialog(
      BuildContext context,
      InvPalette palette,
      _InventoryActionEntry entry,
      ) async {
    final po = entry.linkedOrder;
    if (po == null) return;

    // Check if product exists in Product Master; if not, require registering it first
    ProductModel? matchedProduct = _findExistingProductForPo(po);
    if (matchedProduct == null) {
      final createdProduct = await ProductMasterScreen.showProductFormModal(
        context,
        _invService,
        prefillProductName: po.productName,
        prefillUom: po.uom,
        prefillPurchasePrice: po.finalUnitCost,
        lockOpeningStockToZero: true,
        skipSuccessPopup: true,
      );
      if (createdProduct == null || !context.mounted) return;
      matchedProduct = createdProduct;
    }

    final ProductModel targetProduct = matchedProduct;
    final formKey = GlobalKey<FormState>();
    final receivedByCtrl = TextEditingController(text: po.recipientName);
    final bool isCompact = MediaQuery.sizeOf(context).width < 520;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: palette.cardBg,
        insetPadding: EdgeInsets.symmetric(
          horizontal: isCompact ? 14 : 40,
          vertical: 20,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: palette.emeraldPillBg,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      Icons.inventory_2_outlined,
                      color: palette.emeraldPillText,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Confirm Delivery Done',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: palette.textPrimary,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: () => Navigator.pop(ctx),
              icon: Icon(Icons.close_rounded, color: palette.textSecondary),
            ),
          ],
        ),
        content: SizedBox(
          width: 440,
          child: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: palette.cardElevated,
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(color: palette.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${po.poNumber}  •  ${targetProduct.productName}',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: palette.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'SKU: ${targetProduct.skuCode}  •  Qty: +${po.quantity} ${targetProduct.uom}  •  ${targetProduct.warehouseName} (${targetProduct.binCode})',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: palette.emeraldPillText,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: receivedByCtrl,
                    style: TextStyle(fontSize: 13, color: palette.textPrimary),
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'Please enter receiver name'
                        : null,
                    decoration: InputDecoration(
                      labelText: 'Confirmed / Received By *',
                      hintText: 'e.g. Storekeeper Name',
                      prefixIcon: Icon(
                        Icons.person_outline_rounded,
                        size: 18,
                        color: palette.textSecondary,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Delivery Done dabate hi stock Inventory mein add ho jayega aur Purchase Module ke Action screen par "Delivery Done" update ho jayega.',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: palette.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: InvPalette.emeraldText,
              foregroundColor: Colors.white,
              elevation: 0,
            ),
            icon: const Icon(Icons.check_circle_outline_rounded, size: 16),
            label: const Text('Delivery Done'),
            onPressed: () async {
              if (!formKey.currentState!.validate()) return;
              final receivedBy = receivedByCtrl.text.trim();
              final res = await _purchaseService.receiveOrderIntoInventory(
                po.id,
                receivedBy: receivedBy,
                linkedProduct: targetProduct,
              );
              if (!ctx.mounted) return;
              await ErpConfirmPopup.popAndShow(
                ctx,
                title: res.success
                    ? 'Delivery Confirmed!'
                    : 'Delivery Confirmation Failed',
                message: res.message,
                isSuccess: res.success,
                details: res.success
                    ? {
                  'PO No.': po.poNumber,
                  'Product':
                  '${targetProduct.skuCode} • ${targetProduct.productName}',
                  'Qty Added': '+${po.quantity} ${targetProduct.uom}',
                  'Location':
                  '${targetProduct.warehouseName} (${targetProduct.binCode})',
                  'Received By': receivedBy,
                }
                    : null,
              );
            },
          ),
        ],
      ),
    );
  }

  void _showRejectDeliveryDialog(
      BuildContext context,
      InvPalette palette,
      _InventoryActionEntry entry,
      ) {
    final po = entry.linkedOrder;
    if (po == null) return;

    final formKey = GlobalKey<FormState>();
    final rejectedByCtrl = TextEditingController();
    final reasonCtrl = TextEditingController();
    final bool isCompact = MediaQuery.sizeOf(context).width < 520;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: palette.cardBg,
        insetPadding: EdgeInsets.symmetric(
          horizontal: isCompact ? 14 : 40,
          vertical: 20,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: palette.rosePillBg,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      Icons.cancel_outlined,
                      color: palette.rosePillText,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Reject Delivery (${po.poNumber})',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: palette.textPrimary,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: () => Navigator.pop(ctx),
              icon: Icon(Icons.close_rounded, color: palette.textSecondary),
            ),
          ],
        ),
        content: SizedBox(
          width: 440,
          child: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${po.skuCode} — ${po.productName} (${po.quantity} ${po.uom})',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: palette.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: rejectedByCtrl,
                    style: TextStyle(fontSize: 13, color: palette.textPrimary),
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'Please enter your name'
                        : null,
                    decoration: InputDecoration(
                      labelText: 'Rejected By (Name) *',
                      hintText: 'e.g. Storekeeper / QC Staff Name',
                      prefixIcon: Icon(
                        Icons.person_outline_rounded,
                        size: 18,
                        color: palette.textSecondary,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: reasonCtrl,
                    maxLines: 3,
                    style: TextStyle(fontSize: 13, color: palette.textPrimary),
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'Please enter rejection reason'
                        : null,
                    decoration: InputDecoration(
                      labelText: 'Rejection Reason *',
                      hintText:
                      'e.g. Damaged item / Wrong SKU / Quantity mismatch',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: InvPalette.roseText,
              foregroundColor: Colors.white,
              elevation: 0,
            ),
            icon: const Icon(Icons.close_rounded, size: 16),
            label: const Text('Confirm Reject'),
            onPressed: () async {
              if (!formKey.currentState!.validate()) return;
              final rejectedBy = rejectedByCtrl.text.trim();
              final reason = reasonCtrl.text.trim();
              _purchaseService.rejectOrderByInventory(
                po.id,
                rejectedBy: rejectedBy,
                reason: reason,
              );
              if (!ctx.mounted) return;
              await ErpConfirmPopup.popAndShow(
                ctx,
                title: 'Delivery Rejected',
                message:
                '${po.poNumber} rejected & reported to Purchase Module.',
                isSuccess: false,
                details: {
                  'PO No.': po.poNumber,
                  'Product': '${po.skuCode} • ${po.productName}',
                  'Quantity': '${po.quantity} ${po.uom}',
                  'Rejected By': rejectedBy,
                  'Reason': reason,
                },
              );
            },
          ),
        ],
      ),
    );
  }

  void _openRejectionDialog(
      BuildContext context,
      InvPalette palette,
      _InventoryActionEntry entry,
      ) {
    ActionSharedWidgets.showRejectionDetailsDialog(
      context: context,
      palette: palette,
      title: 'Rejection Details',
      headerTitle:
      '${entry.primaryNo}  •  ${entry.productName} (${entry.quantity} ${entry.uom})',
      rejectedFrom: entry.rejectedFrom,
      rejectedBy: entry.rejectedBy,
      rejectionDate: entry.rejectionDate,
      rejectionReason: entry.rejectionReason,
    );
  }

  Widget _buildStatusBadge(_InventoryActionEntry e, InvPalette palette) {
    return switch (e.stage) {
      _InvActionStage.received => GlowingStatusBadge(
        label: e.statusLabel,
        textColor: palette.emeraldPillText,
        bgColor: palette.emeraldPillBg,
      ),
      _InvActionStage.readyToReceive => GlowingStatusBadge(
        label: e.statusLabel,
        textColor: InvPalette.primaryIndigo,
        bgColor: InvPalette.primaryIndigoSoft,
      ),
      _InvActionStage.rejected => GlowingStatusBadge(
        label: e.statusLabel,
        textColor: palette.rosePillText,
        bgColor: palette.rosePillBg,
      ),
      _InvActionStage.inProgress => GlowingStatusBadge(
        label: e.statusLabel,
        textColor: palette.amberPillText,
        bgColor: palette.amberPillBg,
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final palette = _invService.palette;
    final allEntries = _buildAllEntries();
    final monthFilterItems = ['All', ..._monthLabels];
    final yearFilterItems = _getYearFilterItems(allEntries);
    if (!yearFilterItems.contains(_yearFilter)) {
      _yearFilter = 'All';
    }

    final dateScopedEntries = allEntries.where(_matchesMonthYear).toList();
    final filtered = _applySearchAndTab(allEntries);

    final waitingDeliveryCount = dateScopedEntries
        .where((e) => e.stage == _InvActionStage.readyToReceive)
        .length;
    final inProgressCount = dateScopedEntries
        .where((e) => e.stage == _InvActionStage.inProgress)
        .length;
    final deliveryDoneCount = dateScopedEntries
        .where((e) => e.stage == _InvActionStage.received)
        .length;
    final rejectedCount = dateScopedEntries
        .where((e) => e.stage == _InvActionStage.rejected)
        .length;

    // Pagination calculation
    final int totalItems = filtered.length;
    final int totalPages =
    totalItems == 0 ? 1 : (totalItems / _rowsPerPage).ceil();
    final int safePage = _currentPage.clamp(0, totalPages - 1);
    final int startIndex = safePage * _rowsPerPage;
    final int endIndex = (startIndex + _rowsPerPage).clamp(0, totalItems);
    final List<_InventoryActionEntry> paginated =
    totalItems == 0 ? [] : filtered.sublist(startIndex, endIndex);

    Widget tabChip(String label, String keyVal) =>
        ActionSharedWidgets.buildTabChip(
          label: label,
          active: _tabFilter == keyVal,
          palette: palette,
          onTap: () => setState(() {
            _tabFilter = keyVal;
            _currentPage = 0;
          }),
        );

    return LayoutBuilder(
      builder: (context, constraints) {
        final bool isMobile = constraints.maxWidth < 680;
        final bool isWide = constraints.maxWidth >= 980;

        return SingleChildScrollView(
          padding: EdgeInsets.all(isMobile ? 14 : 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Filter Tabs Toolbar + Smooth Month/Year Filters
              BentoCard(
                palette: palette,
                padding: EdgeInsets.all(isMobile ? 12 : 14),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 10,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        tabChip('All (${dateScopedEntries.length})', 'All'),
                        tabChip(
                          'Waiting Delivery ($waitingDeliveryCount)',
                          'Waiting Delivery',
                        ),
                        tabChip(
                          'In Progress ($inProgressCount)',
                          'In Progress',
                        ),
                        tabChip(
                          'Delivery Done ($deliveryDoneCount)',
                          'Delivery Done',
                        ),
                        tabChip('Rejected ($rejectedCount)', 'Rejected'),
                      ],
                    ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _SmoothFilterDropdown(
                          palette: palette,
                          label: 'Month',
                          value: _monthFilter,
                          items: monthFilterItems,
                          onChanged: (v) => setState(() {
                            _monthFilter = v ?? 'All';
                            _currentPage = 0;
                          }),
                        ),
                        _SmoothFilterDropdown(
                          palette: palette,
                          label: 'Year',
                          value: _yearFilter,
                          items: yearFilterItems,
                          onChanged: (v) => setState(() {
                            _yearFilter = v ?? 'All';
                            _currentPage = 0;
                          }),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              if (filtered.isEmpty)
                BentoCard(
                  palette: palette,
                  padding: const EdgeInsets.all(40),
                  child: Column(
                    children: [
                      Icon(
                        Icons.assignment_turned_in_outlined,
                        size: 42,
                        color: palette.textMuted,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'No requests or incoming orders in "$_tabFilter".',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: palette.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Raise a Product Request from Product Master to track its status & mark Delivery Done here.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: palette.textSecondary,
                        ),
                      ),
                    ],
                  ),
                )
              else if (isWide)
                _buildDesktopTable(
                  context,
                  palette,
                  paginated,
                  safePage: safePage,
                  totalPages: totalPages,
                  startIndex: startIndex,
                  endIndex: endIndex,
                  totalItems: totalItems,
                )
              else ...[
                  _buildMobileCards(context, palette, paginated),
                  BentoCard(
                    palette: palette,
                    padding: EdgeInsets.zero,
                    child: _buildCompactPaginationBar(
                      palette: palette,
                      safePage: safePage,
                      totalPages: totalPages,
                      startIndex: startIndex,
                      endIndex: endIndex,
                      totalItems: totalItems,
                    ),
                  ),
                ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildDesktopTable(
      BuildContext context,
      InvPalette palette,
      List<_InventoryActionEntry> items, {
        required int safePage,
        required int totalPages,
        required int startIndex,
        required int endIndex,
        required int totalItems,
      }) {
    return BentoCard(
      palette: palette,
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, tableBox) => SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minWidth: max(1260.0, tableBox.maxWidth),
                ),
                child: DataTable(
                  headingRowColor:
                  WidgetStateProperty.all(palette.cardElevated),
                  headingTextStyle: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: palette.textSecondary,
                    letterSpacing: 0.3,
                  ),
                  dataRowMinHeight: 64,
                  dataRowMaxHeight: 78,
                  columns: const [
                    DataColumn(label: Text('REQ / PO NO.')),
                    DataColumn(label: Text('PRODUCT / SKU')),
                    DataColumn(label: Text('ATTACH')),
                    DataColumn(label: Text('QTY & VALUE')),
                    DataColumn(label: Text('REQUESTED / VENDOR')),
                    DataColumn(label: Text('EXPECTED / DONE DATE')),
                    DataColumn(label: Text('STATUS & REASON')),
                    DataColumn(label: Text('ACTION')),
                  ],
                  rows: items.map((e) {
                    final bool canConfirm =
                        e.stage == _InvActionStage.readyToReceive &&
                            e.linkedOrder != null;
                    final bool isRejected = e.stage == _InvActionStage.rejected;
                    final PurchaseOrderModel? po = e.linkedOrder;

                    return DataRow(
                      cells: [
                        DataCell(
                          Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                e.primaryNo,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: InvPalette.primaryIndigo,
                                ),
                              ),
                              if (e.secondaryNo != null)
                                Text(
                                  e.secondaryNo!,
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: palette.textMuted,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        DataCell(
                          Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                e.productName,
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: palette.textPrimary,
                                ),
                              ),
                              Text(
                                '${e.skuCode} • ${e.warehouseName} (${e.binCode})',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: palette.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        DataCell(
                          po != null
                              ? ActionSharedWidgets.buildAttachButton(
                            context: context,
                            palette: palette,
                            order: po,
                            purchaseService: _purchaseService,
                          )
                              : Text(
                            'Pending PO',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontStyle: FontStyle.italic,
                              color: palette.textMuted,
                            ),
                          ),
                        ),
                        DataCell(
                          Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${e.quantity} ${e.uom}',
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: palette.textPrimary,
                                ),
                              ),
                              Text(
                                InvFormatters.formatInrFull(e.totalValue),
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: palette.emeraldPillText,
                                ),
                              ),
                            ],
                          ),
                        ),
                        DataCell(
                          Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                e.requestedBy,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: palette.textPrimary,
                                ),
                              ),
                              if (e.vendorOrStore.isNotEmpty)
                                Text(
                                  'From: ${e.vendorOrStore}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: palette.textSecondary,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        DataCell(
                          Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Exp: ${ActionSharedWidgets.formatDate(e.expectedDate)}',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: palette.textPrimary,
                                ),
                              ),
                              if (e.receivedDate != null)
                                Text(
                                  'Done: ${ActionSharedWidgets.formatDate(e.receivedDate)}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: palette.emeraldPillText,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        DataCell(
                          Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildStatusBadge(e, palette),
                              if (isRejected) ...[
                                const SizedBox(height: 4),
                                ActionSharedWidgets.buildInlineRejectionLink(
                                  palette: palette,
                                  text:
                                  'By ${e.rejectedBy}: ${e.rejectionReason}',
                                  onTap: () =>
                                      _openRejectionDialog(context, palette, e),
                                ),
                              ],
                            ],
                          ),
                        ),
                        DataCell(
                          canConfirm
                              ? Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              ElevatedButton.icon(
                                onPressed: () =>
                                    _showConfirmReceiveDialog(
                                      context,
                                      palette,
                                      e,
                                    ),
                                icon: const Icon(
                                  Icons.check_circle_outline_rounded,
                                  size: 14,
                                ),
                                label: const Text(
                                  'Delivery Done',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: InvPalette.emeraldText,
                                  foregroundColor: Colors.white,
                                  elevation: 0,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 11,
                                    vertical: 8,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius:
                                    BorderRadius.circular(8),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              OutlinedButton.icon(
                                onPressed: () =>
                                    _showRejectDeliveryDialog(
                                      context,
                                      palette,
                                      e,
                                    ),
                                icon: Icon(
                                  Icons.cancel_outlined,
                                  size: 14,
                                  color: palette.rosePillText,
                                ),
                                label: Text(
                                  'Reject',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: palette.rosePillText,
                                  ),
                                ),
                                style: OutlinedButton.styleFrom(
                                  side: BorderSide(
                                    color: palette.rosePillText
                                        .withValues(alpha: 0.5),
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 8,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius:
                                    BorderRadius.circular(8),
                                  ),
                                ),
                              ),
                            ],
                          )
                              : Text(
                            e.stage == _InvActionStage.received
                                ? 'Delivery Done'
                                : isRejected
                                ? 'Closed (Rejected)'
                                : 'In Purchase Process',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: e.stage == _InvActionStage.received
                                  ? palette.emeraldPillText
                                  : isRejected
                                  ? palette.rosePillText
                                  : palette.textMuted,
                            ),
                          ),
                        ),
                      ],
                    );
                  }).toList(),
                ),
              ),
            ),
          ),
          Divider(height: 1, color: palette.border),
          _buildCompactPaginationBar(
            palette: palette,
            safePage: safePage,
            totalPages: totalPages,
            startIndex: startIndex,
            endIndex: endIndex,
            totalItems: totalItems,
          ),
        ],
      ),
    );
  }

  Widget _buildCompactPaginationBar({
    required InvPalette palette,
    required int safePage,
    required int totalPages,
    required int startIndex,
    required int endIndex,
    required int totalItems,
  }) {
    final visiblePages = _buildCompactPageItems(safePage, totalPages);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 10,
        children: [
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              Text(
                'Showing ${startIndex + 1}–$endIndex of $totalItems Records',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: palette.textSecondary,
                ),
              ),
              Container(
                height: 32,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: palette.cardElevated,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: palette.border),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<int>(
                    value: _rowsPerPage,
                    dropdownColor: palette.cardBg,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: palette.textPrimary,
                    ),
                    items: const [8, 10, 20, 50]
                        .map(
                          (count) => DropdownMenuItem(
                        value: count,
                        child: Text('$count / page'),
                      ),
                    )
                        .toList(),
                    onChanged: (val) {
                      if (val == null) return;
                      setState(() {
                        _rowsPerPage = val;
                        _currentPage = 0;
                      });
                    },
                  ),
                ),
              ),
            ],
          ),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 6,
            runSpacing: 6,
            children: [
              OutlinedButton.icon(
                onPressed: safePage > 0
                    ? () => setState(() => _currentPage = safePage - 1)
                    : null,
                icon: const Icon(Icons.chevron_left_rounded, size: 17),
                label: const Text('Prev', style: TextStyle(fontSize: 12)),
                style: OutlinedButton.styleFrom(
                  foregroundColor: palette.textPrimary,
                  side: BorderSide(color: palette.border),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
              ...visiblePages.map((pageIndex) {
                if (pageIndex == null) {
                  return Container(
                    width: 28,
                    height: 32,
                    alignment: Alignment.center,
                    child: Text(
                      '...',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: palette.textMuted,
                      ),
                    ),
                  );
                }

                final bool isActive = pageIndex == safePage;
                return InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => setState(() => _currentPage = pageIndex),
                  child: Container(
                    width: 32,
                    height: 32,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: isActive
                          ? InvPalette.primaryIndigo
                          : palette.cardElevated,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: isActive
                            ? InvPalette.primaryIndigo
                            : palette.border,
                      ),
                    ),
                    child: Text(
                      '${pageIndex + 1}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: isActive ? Colors.white : palette.textPrimary,
                      ),
                    ),
                  ),
                );
              }),
              OutlinedButton(
                onPressed: safePage < totalPages - 1
                    ? () => setState(() => _currentPage = safePage + 1)
                    : null,
                style: OutlinedButton.styleFrom(
                  foregroundColor: palette.textPrimary,
                  side: BorderSide(color: palette.border),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Next', style: TextStyle(fontSize: 12)),
                    SizedBox(width: 2),
                    Icon(Icons.chevron_right_rounded, size: 17),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMobileCards(
      BuildContext context,
      InvPalette palette,
      List<_InventoryActionEntry> items,
      ) {
    return Column(
      children: items.map((e) {
        final bool canConfirm =
            e.stage == _InvActionStage.readyToReceive && e.linkedOrder != null;
        final bool isRejected = e.stage == _InvActionStage.rejected;
        final PurchaseOrderModel? po = e.linkedOrder;

        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: BentoCard(
            palette: palette,
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    Text(
                      e.secondaryNo != null
                          ? '${e.primaryNo} (${e.secondaryNo})'
                          : e.primaryNo,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 12.5,
                        color: InvPalette.primaryIndigo,
                      ),
                    ),
                    _buildStatusBadge(e, palette),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${e.skuCode} — ${e.productName}',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: palette.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${e.quantity} ${e.uom}  •  ${InvFormatters.formatInrFull(e.totalValue)}  •  ${e.warehouseName}',
                            style: TextStyle(
                              fontSize: 12,
                              color: palette.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (po != null) ...[
                      const SizedBox(width: 8),
                      ActionSharedWidgets.buildAttachButton(
                        context: context,
                        palette: palette,
                        order: po,
                        purchaseService: _purchaseService,
                        compact: true,
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Exp: ${ActionSharedWidgets.formatDate(e.expectedDate)}  •  By: ${e.requestedBy}',
                  style: TextStyle(fontSize: 11.5, color: palette.textMuted),
                ),
                if (isRejected) ...[
                  const SizedBox(height: 10),
                  ActionSharedWidgets.buildMobileRejectionBanner(
                    palette: palette,
                    text:
                    'Rejected by ${e.rejectedBy} (${e.rejectedFrom}): ${e.rejectionReason}',
                    onTap: () => _openRejectionDialog(context, palette, e),
                  ),
                ],
                if (canConfirm) ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: ElevatedButton.icon(
                          onPressed: () =>
                              _showConfirmReceiveDialog(context, palette, e),
                          icon: const Icon(
                            Icons.check_circle_outline_rounded,
                            size: 15,
                          ),
                          label: const Text(
                            'Delivery Done',
                            overflow: TextOverflow.ellipsis,
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: InvPalette.emeraldText,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 2,
                        child: OutlinedButton.icon(
                          onPressed: () =>
                              _showRejectDeliveryDialog(context, palette, e),
                          icon: Icon(
                            Icons.cancel_outlined,
                            size: 15,
                            color: palette.rosePillText,
                          ),
                          label: Text(
                            'Reject',
                            style: TextStyle(color: palette.rosePillText),
                          ),
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(
                              color:
                              palette.rosePillText.withValues(alpha: 0.5),
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        );
      }).toList(),
    );
  }
}

// ============================================================================
// SMOOTH DOWNWARD-OPENING FILTER DROPDOWN
// ============================================================================
class _SmoothFilterDropdown extends StatefulWidget {
  final InvPalette palette;
  final String label;
  final String value;
  final List<String> items;
  final ValueChanged<String?> onChanged;

  const _SmoothFilterDropdown({
    required this.palette,
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  @override
  State<_SmoothFilterDropdown> createState() => _SmoothFilterDropdownState();
}

class _SmoothFilterDropdownState extends State<_SmoothFilterDropdown> {
  bool _isOpen = false;
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final palette = widget.palette;
    final bool isActive = _isOpen || widget.value != 'All';

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: PopupMenuButton<String>(
        tooltip: '',
        initialValue: widget.value,
        position: PopupMenuPosition.under,
        offset: const Offset(0, 6),
        elevation: 8,
        color: palette.cardBg,
        surfaceTintColor: Colors.transparent,
        constraints: const BoxConstraints(minWidth: 155, maxHeight: 280),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: palette.border),
        ),
        popUpAnimationStyle: AnimationStyle(
          curve: Curves.easeOutCubic,
          duration: const Duration(milliseconds: 220),
          reverseCurve: Curves.easeInCubic,
          reverseDuration: const Duration(milliseconds: 160),
        ),
        onOpened: () => setState(() => _isOpen = true),
        onCanceled: () => setState(() => _isOpen = false),
        onSelected: (val) {
          setState(() => _isOpen = false);
          widget.onChanged(val);
        },
        itemBuilder: (context) {
          return widget.items.map((item) {
            final bool selected = item == widget.value;
            return PopupMenuItem<String>(
              value: item,
              height: 38,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                decoration: BoxDecoration(
                  color: selected
                      ? InvPalette.primaryIndigo.withValues(alpha: 0.10)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Text(
                        item,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight:
                          selected ? FontWeight.w800 : FontWeight.w600,
                          color: selected
                              ? InvPalette.primaryIndigo
                              : palette.textPrimary,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (selected)
                      const Padding(
                        padding: EdgeInsets.only(left: 8),
                        child: Icon(
                          Icons.check_rounded,
                          size: 16,
                          color: InvPalette.primaryIndigo,
                        ),
                      ),
                  ],
                ),
              ),
            );
          }).toList();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 11),
          decoration: BoxDecoration(
            color: _isOpen
                ? InvPalette.primaryIndigo.withValues(alpha: 0.08)
                : (_isHovered ? palette.cardBg : palette.cardElevated),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: _isOpen
                  ? InvPalette.primaryIndigo
                  : (_isHovered || isActive
                  ? InvPalette.primaryIndigo.withValues(alpha: 0.45)
                  : palette.border),
              width: _isOpen ? 1.4 : 1.0,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${widget.label}: ',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: palette.textSecondary,
                ),
              ),
              Text(
                widget.value,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: isActive
                      ? InvPalette.primaryIndigo
                      : palette.textPrimary,
                ),
              ),
              const SizedBox(width: 5),
              AnimatedRotation(
                turns: _isOpen ? 0.5 : 0.0,
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                child: Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 17,
                  color: _isOpen
                      ? InvPalette.primaryIndigo
                      : palette.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}