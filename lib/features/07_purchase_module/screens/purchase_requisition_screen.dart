import 'dart:math';
import 'package:flutter/material.dart';
import '../../06_inventory_module/models/inventory_models.dart';
import '../../06_inventory_module/theme/erp_confirm_popup.dart';
import '../services/purchase_service.dart';
import '../theme/purchase_theme.dart';

class _UnifiedRequisitionItem {
  final ProductRequestModel request;
  final ProductModel? lowStockProduct; // non-null agar auto Low-Stock item hai

  const _UnifiedRequisitionItem({
    required this.request,
    this.lowStockProduct,
  });

  bool get isLowStock => lowStockProduct != null;
}

class PurchaseRequisitionScreen extends StatefulWidget {
  final PurchaseService service;

  const PurchaseRequisitionScreen({super.key, required this.service});

  @override
  State<PurchaseRequisitionScreen> createState() =>
      _PurchaseRequisitionScreenState();
}

class _PurchaseRequisitionScreenState extends State<PurchaseRequisitionScreen> {
  static const List<String> _monthLabels = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  String _statusFilter = 'All'; // All | Pending | PO Created | Received | Rejected
  String _priorityFilter = 'All'; // All | Normal | Urgent | Critical
  String _monthFilter = 'All';
  String _yearFilter = 'All';

  int _currentPage = 0;
  int _rowsPerPage = 8;

  // Per-row action lock to prevent rapid double-clicks
  final Set<String> _processingIds = {};

  PurchaseService get _service => widget.service;

  String _formatDate(DateTime dt) {
    return '${dt.day.toString().padLeft(2, '0')} ${_monthLabels[dt.month - 1]} ${dt.year}';
  }

  List<String> _getYearFilterItems() {
    final years = <int>{
      DateTime.now().year,
      ..._service.inventoryRequests.map((r) => r.requiredByDate.year),
      ..._service.inventoryRequests.map((r) => r.createdAt.year),
    }.toList()
      ..sort((a, b) => b.compareTo(a));

    return ['All', ...years.map((y) => y.toString())];
  }

  List<_UnifiedRequisitionItem> _getUnifiedFilteredItems() {
    final List<_UnifiedRequisitionItem> allItems = [];

    // 1. Inventory se aayi normal Product Requests
    for (final r in _service.inventoryRequests) {
      allItems.add(_UnifiedRequisitionItem(request: r));
    }

    // 2. Inventory ke Low & Out-of-Stock items (same table mein merged)
    for (final p in _service.lowStockProducts) {
      final String lowId = 'LOW-${p.id}';
      final String lowReqNo = 'LOW-${p.skuCode}';

      final bool isRejected = _service.getRejectionDetails(lowId) != null;
      final bool isReceived = _service.purchaseOrders.any(
            (o) => o.linkedRequestNo == lowReqNo && o.isReceivedInInventory,
      );
      final bool isSent = _service.purchaseQueue.any(
            (r) => r.productId == p.id && r.requestNo == lowReqNo,
      ) ||
          _service.purchaseOrders.any((o) => o.linkedRequestNo == lowReqNo);

      final RequestStatus resolvedStatus = isRejected
          ? RequestStatus.rejected
          : isReceived
          ? RequestStatus.received
          : isSent
          ? RequestStatus.poCreated
          : RequestStatus.pending;

      final int suggestedQty = (p.minReorderLevel - p.currentStock) > 0
          ? (p.minReorderLevel - p.currentStock)
          : 10;

      final virtualReq = ProductRequestModel(
        id: lowId,
        requestNo: lowReqNo,
        productId: p.id,
        skuCode: p.skuCode,
        productName: p.productName,
        category: p.category,
        warehouseId: p.warehouseId,
        warehouseName: p.warehouseName,
        binCode: p.binCode,
        requestedQty: suggestedQty,
        uom: p.uom,
        estimatedUnitPrice: p.purchasePrice,
        priority: p.currentStock <= 0
            ? RequestPriority.critical
            : RequestPriority.urgent,
        status: resolvedStatus,
        requestedBy: 'Low-Stock Alert',
        requiredByDate: DateTime.now().add(const Duration(days: 3)),
        createdAt: DateTime.now(),
        remarks:
        'Stock: ${p.currentStock} ${p.uom} / Min: ${p.minReorderLevel} ${p.uom}',
      );

      allItems.add(
        _UnifiedRequisitionItem(request: virtualReq, lowStockProduct: p),
      );
    }

    // Apply Search, Status, Priority, Month & Year filters
    final query = _service.globalSearchQuery.toLowerCase();
    final int? targetYear =
    _yearFilter == 'All' ? null : int.tryParse(_yearFilter);
    final int? targetMonth = _monthFilter == 'All'
        ? null
        : (_monthLabels.indexOf(_monthFilter) + 1);

    return allItems.where((item) {
      final r = item.request;
      final matchesQuery = query.isEmpty ||
          r.requestNo.toLowerCase().contains(query) ||
          r.skuCode.toLowerCase().contains(query) ||
          r.productName.toLowerCase().contains(query) ||
          r.requestedBy.toLowerCase().contains(query);

      bool matchesStatus = true;
      if (_statusFilter == 'Pending') {
        matchesStatus = r.status == RequestStatus.pending;
      } else if (_statusFilter == 'PO Created') {
        matchesStatus = r.status == RequestStatus.poCreated;
      } else if (_statusFilter == 'Received') {
        matchesStatus = r.status == RequestStatus.received;
      } else if (_statusFilter == 'Rejected') {
        matchesStatus = r.status == RequestStatus.rejected;
      }

      bool matchesPriority = true;
      if (_priorityFilter == 'Normal') {
        matchesPriority = r.priority == RequestPriority.normal;
      } else if (_priorityFilter == 'Urgent') {
        matchesPriority = r.priority == RequestPriority.urgent;
      } else if (_priorityFilter == 'Critical') {
        matchesPriority = r.priority == RequestPriority.critical;
      }

      final matchesYear =
          targetYear == null || r.requiredByDate.year == targetYear;
      final matchesMonth =
          targetMonth == null || r.requiredByDate.month == targetMonth;

      return matchesQuery &&
          matchesStatus &&
          matchesPriority &&
          matchesYear &&
          matchesMonth;
    }).toList();
  }

  /// Builds compact page numbers with ellipsis (`null` = '...')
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

  Future<void> _sendItemToPurchase(
      BuildContext context,
      _UnifiedRequisitionItem item,
      ) async {
    final req = item.request;
    if (_processingIds.contains(req.id)) return;

    setState(() => _processingIds.add(req.id));
    try {
      if (item.isLowStock) {
        _service.sendLowStockToPurchase(item.lowStockProduct!);
      } else {
        _service.sendRequestToPurchase(req);
      }

      if (!context.mounted) return;
      await ErpConfirmPopup.show(
        context,
        title: 'Sent to Purchase Orders!',
        message:
        '${req.requestNo} has been queued in the Purchase Orders screen.',
        isSuccess: true,
        details: {
          'Request No.': req.requestNo,
          'Product': '${req.skuCode} • ${req.productName}',
          'Quantity': '${req.requestedQty} ${req.uom}',
          'Warehouse': req.warehouseName,
        },
      );
    } finally {
      if (mounted) {
        setState(() => _processingIds.remove(req.id));
      }
    }
  }

  void _showRejectRequestDialog(
      BuildContext context,
      InvPalette palette,
      ProductRequestModel req,
      ) {
    final formKey = GlobalKey<FormState>();
    final rejectedByCtrl = TextEditingController();
    final reasonCtrl = TextEditingController();
    final bool isCompact = MediaQuery.sizeOf(context).width < 520;
    bool isSubmitting = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: palette.cardBg,
          insetPadding: EdgeInsets.symmetric(
            horizontal: isCompact ? 14 : 40,
            vertical: 20,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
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
                        'Reject ${req.requestNo}',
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
                onPressed: isSubmitting ? null : () => Navigator.pop(ctx),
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
                      '${req.skuCode} — ${req.productName} (${req.requestedQty} ${req.uom})',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: palette.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: rejectedByCtrl,
                      style:
                      TextStyle(fontSize: 13, color: palette.textPrimary),
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? 'Please enter name'
                          : null,
                      decoration: InputDecoration(
                        labelText: 'Rejected By (Name) *',
                        hintText: 'e.g. Purchase Manager / HOD Name',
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
                      style:
                      TextStyle(fontSize: 13, color: palette.textPrimary),
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? 'Please enter rejection reason'
                          : null,
                      decoration: InputDecoration(
                        labelText: 'Rejection Reason *',
                        hintText:
                        'e.g. Stock already available / Not approved / Duplicate request',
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
              onPressed: isSubmitting ? null : () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: InvPalette.roseText,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              icon: isSubmitting
                  ? const SizedBox(
                width: 15,
                height: 15,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
                  : const Icon(Icons.close_rounded, size: 16),
              label: Text(isSubmitting ? 'Rejecting...' : 'Confirm Reject'),
              onPressed: isSubmitting
                  ? null
                  : () async {
                if (!formKey.currentState!.validate()) return;
                setDialogState(() => isSubmitting = true);

                final rejectedBy = rejectedByCtrl.text.trim();
                final reason = reasonCtrl.text.trim();

                _service.rejectInventoryRequest(
                  req.id,
                  rejectedBy: rejectedBy,
                  reason: reason,
                );

                if (!ctx.mounted) return;
                await ErpConfirmPopup.popAndShow(
                  ctx,
                  title: 'Requisition Rejected!',
                  message:
                  '${req.requestNo} has been marked as rejected.',
                  isSuccess: true,
                  details: {
                    'Request No.': req.requestNo,
                    'Product': req.productName,
                    'Rejected By': rejectedBy,
                    'Reason': reason,
                  },
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPriorityBadge(RequestPriority p, InvPalette palette) {
    return switch (p) {
      RequestPriority.critical => GlowingStatusBadge(
        label: 'Critical',
        textColor: palette.rosePillText,
        bgColor: palette.rosePillBg,
      ),
      RequestPriority.urgent => GlowingStatusBadge(
        label: 'Urgent',
        textColor: palette.amberPillText,
        bgColor: palette.amberPillBg,
      ),
      RequestPriority.normal => GlowingStatusBadge(
        label: 'Normal',
        textColor: InvPalette.accentCobalt,
        bgColor: InvPalette.primaryIndigoSoft,
      ),
    };
  }

  Widget _buildStatusBadge(RequestStatus s, InvPalette palette) {
    return switch (s) {
      RequestStatus.pending => GlowingStatusBadge(
        label: 'Pending',
        textColor: palette.amberPillText,
        bgColor: palette.amberPillBg,
      ),
      RequestStatus.poCreated => GlowingStatusBadge(
        label: 'Sent to Purchase',
        textColor: InvPalette.primaryIndigo,
        bgColor: InvPalette.primaryIndigoSoft,
      ),
      RequestStatus.received => GlowingStatusBadge(
        label: 'Received',
        textColor: palette.emeraldPillText,
        bgColor: palette.emeraldPillBg,
      ),
      RequestStatus.rejected => GlowingStatusBadge(
        label: 'Rejected',
        textColor: palette.rosePillText,
        bgColor: palette.rosePillBg,
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final palette = _service.palette;
    final monthFilterItems = ['All', ..._monthLabels];
    final yearFilterItems = _getYearFilterItems();
    if (!yearFilterItems.contains(_yearFilter)) {
      _yearFilter = 'All';
    }

    final items = _getUnifiedFilteredItems();

    // Pagination calculation
    final int totalItems = items.length;
    final int totalPages =
    totalItems == 0 ? 1 : (totalItems / _rowsPerPage).ceil();
    final int safePage = _currentPage.clamp(0, totalPages - 1);
    final int startIndex = safePage * _rowsPerPage;
    final int endIndex = (startIndex + _rowsPerPage).clamp(0, totalItems);
    final List<_UnifiedRequisitionItem> paginatedItems =
    totalItems == 0 ? [] : items.sublist(startIndex, endIndex);

    final bool hasActiveFilters = _statusFilter != 'All' ||
        _priorityFilter != 'All' ||
        _monthFilter != 'All' ||
        _yearFilter != 'All' ||
        _service.globalSearchQuery.isNotEmpty;

    return LayoutBuilder(
      builder: (context, constraints) {
        final bool isMobile = constraints.maxWidth < 680;
        final bool isWide = constraints.maxWidth >= 960;

        return SingleChildScrollView(
          padding: EdgeInsets.all(isMobile ? 14 : 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Filter Toolbar
              BentoCard(
                palette: palette,
                padding: EdgeInsets.all(isMobile ? 14 : 16),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 10,
                  children: [
                    // Left: Status, Priority & Clear
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _buildFilterDropdown(
                          palette: palette,
                          label: 'Status',
                          value: _statusFilter,
                          items: const [
                            'All',
                            'Pending',
                            'PO Created',
                            'Received',
                            'Rejected',
                          ],
                          onChanged: (v) => setState(() {
                            _statusFilter = v ?? 'All';
                            _currentPage = 0;
                          }),
                        ),
                        _buildFilterDropdown(
                          palette: palette,
                          label: 'Priority',
                          value: _priorityFilter,
                          items: const ['All', 'Normal', 'Urgent', 'Critical'],
                          onChanged: (v) => setState(() {
                            _priorityFilter = v ?? 'All';
                            _currentPage = 0;
                          }),
                        ),
                        if (hasActiveFilters)
                          TextButton.icon(
                            onPressed: () {
                              setState(() {
                                _statusFilter = 'All';
                                _priorityFilter = 'All';
                                _monthFilter = 'All';
                                _yearFilter = 'All';
                                _currentPage = 0;
                              });
                              _service.setGlobalSearch('');
                            },
                            icon:
                            const Icon(Icons.restart_alt_rounded, size: 16),
                            label: const Text('Clear Filters'),
                          ),
                      ],
                    ),

                    // Right: Month & Year Filters
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _buildFilterDropdown(
                          palette: palette,
                          label: 'Month',
                          value: _monthFilter,
                          items: monthFilterItems,
                          onChanged: (v) => setState(() {
                            _monthFilter = v ?? 'All';
                            _currentPage = 0;
                          }),
                        ),
                        _buildFilterDropdown(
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

              // Unified Table / Cards with Compact Pagination
              if (items.isEmpty)
                BentoCard(
                  palette: palette,
                  padding: const EdgeInsets.all(36),
                  child: Column(
                    children: [
                      Icon(
                        Icons.inbox_outlined,
                        size: 42,
                        color: palette.textMuted,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'No Product Requests or Low-Stock items found.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: palette.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Raise a Product Request from Inventory → Product Master or adjust your filters.',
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
                _buildDesktopRequestsTable(
                  context,
                  palette,
                  paginatedItems,
                  safePage: safePage,
                  totalPages: totalPages,
                  startIndex: startIndex,
                  endIndex: endIndex,
                  totalItems: totalItems,
                )
              else ...[
                  _buildMobileRequestsCards(context, palette, paginatedItems),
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

  Widget _buildDesktopRequestsTable(
      BuildContext context,
      InvPalette palette,
      List<_UnifiedRequisitionItem> items, {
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
                  minWidth: max(1180.0, tableBox.maxWidth),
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
                  dataRowMinHeight: 62,
                  dataRowMaxHeight: 74,
                  columns: const [
                    DataColumn(label: Text('REQ NO.')),
                    DataColumn(label: Text('PRODUCT / SKU')),
                    DataColumn(label: Text('PRIORITY')),
                    DataColumn(label: Text('QTY & EST. VALUE')),
                    DataColumn(label: Text('REQUESTER')),
                    DataColumn(label: Text('REQUIRED DATE')),
                    DataColumn(label: Text('PURPOSE / REMARKS')),
                    DataColumn(label: Text('STATUS')),
                    DataColumn(label: Text('ACTION')),
                  ],
                  rows: items.map((item) {
                    final req = item.request;
                    final bool isPending = req.status == RequestStatus.pending;
                    final bool isRejected =
                        req.status == RequestStatus.rejected;
                    final bool isBusy = _processingIds.contains(req.id);
                    final rejection = _service.getRejectionDetails(req.id);

                    return DataRow(
                      cells: [
                        DataCell(
                          Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                req.requestNo,
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: item.isLowStock
                                      ? palette.rosePillText
                                      : InvPalette.primaryIndigo,
                                ),
                              ),
                              if (item.isLowStock)
                                Text(
                                  item.lowStockProduct!.currentStock <= 0
                                      ? 'Out of Stock'
                                      : 'Low Stock Alert',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: palette.rosePillText,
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
                                req.productName,
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                  color: palette.textPrimary,
                                ),
                              ),
                              Text(
                                '${req.skuCode} • ${req.warehouseName}',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: palette.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        DataCell(_buildPriorityBadge(req.priority, palette)),
                        DataCell(
                          Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${req.requestedQty} ${req.uom}',
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: palette.textPrimary,
                                ),
                              ),
                              Text(
                                InvFormatters.formatInrFull(req.estimatedTotal),
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: palette.emeraldPillText,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                        DataCell(Text(req.requestedBy)),
                        DataCell(Text(_formatDate(req.requiredByDate))),
                        DataCell(
                          SizedBox(
                            width: 180,
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  req.remarks.isEmpty ? '—' : req.remarks,
                                  overflow: TextOverflow.ellipsis,
                                  maxLines: 1,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: palette.textSecondary,
                                  ),
                                ),
                                if (isRejected && rejection != null)
                                  Tooltip(
                                    message:
                                    'Rejected by ${rejection.rejectedBy}: ${rejection.reason}',
                                    child: Text(
                                      'By ${rejection.rejectedBy}: ${rejection.reason}',
                                      overflow: TextOverflow.ellipsis,
                                      maxLines: 1,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: palette.rosePillText,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        DataCell(_buildStatusBadge(req.status, palette)),
                        DataCell(
                          isPending
                              ? Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              ElevatedButton.icon(
                                onPressed: isBusy
                                    ? null
                                    : () => _sendItemToPurchase(
                                  context,
                                  item,
                                ),
                                icon: isBusy
                                    ? const SizedBox(
                                  width: 13,
                                  height: 13,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                                    : const Icon(
                                  Icons.send_rounded,
                                  size: 14,
                                ),
                                label: Text(
                                  isBusy
                                      ? 'Sending...'
                                      : 'Send to Purchase',
                                  style: const TextStyle(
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
                                onPressed: isBusy
                                    ? null
                                    : () => _showRejectRequestDialog(
                                  context,
                                  palette,
                                  req,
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
                            isRejected
                                ? 'Rejected by ${rejection?.rejectedBy ?? 'Staff'}'
                                : 'Sent to Purchase',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: isRejected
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
                'Showing ${startIndex + 1}–$endIndex of $totalItems Requisitions',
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

  Widget _buildMobileRequestsCards(
      BuildContext context,
      InvPalette palette,
      List<_UnifiedRequisitionItem> items,
      ) {
    return Column(
      children: items.map((item) {
        final req = item.request;
        final bool isPending = req.status == RequestStatus.pending;
        final bool isRejected = req.status == RequestStatus.rejected;
        final bool isBusy = _processingIds.contains(req.id);
        final rejection = _service.getRejectionDetails(req.id);

        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: BentoCard(
            palette: palette,
            topStripeColor: item.isLowStock ? InvPalette.roseText : null,
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Overflow-safe header badges
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: (item.isLowStock
                                ? palette.rosePillText
                                : InvPalette.primaryIndigo)
                                .withValues(alpha: 0.10),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            req.requestNo,
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 11.5,
                              color: item.isLowStock
                                  ? palette.rosePillText
                                  : InvPalette.primaryIndigo,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        _buildPriorityBadge(req.priority, palette),
                      ],
                    ),
                    _buildStatusBadge(req.status, palette),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  req.productName,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: palette.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${req.skuCode} • ${req.warehouseName} (${req.binCode})',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: palette.textSecondary,
                  ),
                ),
                const SizedBox(height: 10),

                // Structured 2-box metric strip
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: palette.cardElevated,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: palette.border),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'QTY & EST. VALUE',
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w800,
                                color: palette.textMuted,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${req.requestedQty} ${req.uom}',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: palette.textPrimary,
                              ),
                            ),
                            Text(
                              InvFormatters.formatInrFull(req.estimatedTotal),
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: palette.emeraldPillText,
                              ),
                              overflow: TextOverflow.ellipsis,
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
                          color: palette.cardElevated,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: palette.border),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'REQUIRED BY',
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w800,
                                color: palette.textMuted,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _formatDate(req.requiredByDate),
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: palette.textPrimary,
                              ),
                            ),
                            Text(
                              req.requestedBy,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: palette.textSecondary,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),

                if (req.remarks.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Purpose: ${req.remarks}',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: palette.textSecondary,
                    ),
                  ),
                ],
                if (isRejected && rejection != null) ...[
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: palette.rosePillBg,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'Rejected by ${rejection.rejectedBy}: ${rejection.reason}',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: palette.rosePillText,
                      ),
                    ),
                  ),
                ],
                if (isPending) ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: ElevatedButton.icon(
                          onPressed: isBusy
                              ? null
                              : () => _sendItemToPurchase(context, item),
                          icon: isBusy
                              ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                              : const Icon(Icons.send_rounded, size: 15),
                          label: Text(
                            isBusy ? 'Sending...' : 'Send to Purchase',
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
                          onPressed: isBusy
                              ? null
                              : () => _showRejectRequestDialog(
                            context,
                            palette,
                            req,
                          ),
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

  Widget _buildFilterDropdown({
    required InvPalette palette,
    required String label,
    required String value,
    required List<String> items,
    required ValueChanged<String?> onChanged,
  }) {
    return _SmoothFilterDropdown(
      palette: palette,
      label: label,
      value: items.contains(value) ? value : items.first,
      items: items,
      onChanged: onChanged,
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
        constraints: const BoxConstraints(minWidth: 165, maxHeight: 280),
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
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 12),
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
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: palette.textSecondary,
                ),
              ),
              Text(
                widget.value,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: isActive
                      ? InvPalette.primaryIndigo
                      : palette.textPrimary,
                ),
              ),
              const SizedBox(width: 6),
              AnimatedRotation(
                turns: _isOpen ? 0.5 : 0.0,
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                child: Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 18,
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