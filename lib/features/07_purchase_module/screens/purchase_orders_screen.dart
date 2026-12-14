import 'dart:math';
import 'package:flutter/material.dart';
import '../../06_inventory_module/models/inventory_models.dart';
import '../../06_inventory_module/theme/erp_confirm_popup.dart';
import '../models/purchase_models.dart';
import '../services/purchase_service.dart';
import '../theme/purchase_theme.dart';
import 'vendor_master_screen.dart';

class _UnifiedPurchaseRow {
  final ProductRequestModel? queuedReq;
  final PurchaseOrderModel? order;

  const _UnifiedPurchaseRow.fromReq(this.queuedReq) : order = null;
  const _UnifiedPurchaseRow.fromOrder(this.order) : queuedReq = null;

  bool get isQueuedReq => queuedReq != null;
}

class PurchaseOrdersScreen extends StatefulWidget {
  final PurchaseService service;

  const PurchaseOrdersScreen({super.key, required this.service});

  /// Reusable modal to create a Purchase Entry / PO from Requisition Queue or Direct
  static void showCreateOrderModal(
      BuildContext context,
      PurchaseService service, {
        ProductRequestModel? sourceRequest,
        ProductModel? directProduct,
      }) {
    if (sourceRequest == null &&
        directProduct == null &&
        service.inventoryProducts.isEmpty) {
      ErpConfirmPopup.show(
        context,
        title: 'No Products Available',
        message:
        'No products in Inventory Product Master yet. Add a product first.',
        isSuccess: false,
      );
      return;
    }

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _CreatePurchaseOrderDialog(
        service: service,
        sourceRequest: sourceRequest,
        directProduct: directProduct,
      ),
    );
  }

  @override
  State<PurchaseOrdersScreen> createState() => _PurchaseOrdersScreenState();
}

class _PurchaseOrdersScreenState extends State<PurchaseOrdersScreen> {
  static const List<String> _monthLabels = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  String _modeFilter = 'All'; // All | POP / Offline | Online
  String _statusFilter =
      'All'; // All | To Purchase | Waiting Delivery | Delivery Done | Rejected
  String _monthFilter = 'All';
  String _yearFilter = 'All';

  int _currentPage = 0;
  int _rowsPerPage = 8;

  PurchaseService get _service => widget.service;

  String _formatDate(DateTime dt) {
    return '${dt.day.toString().padLeft(2, '0')} ${_monthLabels[dt.month - 1]} ${dt.year}';
  }

  List<String> _getYearFilterItems() {
    final years = <int>{
      DateTime.now().year,
      ..._service.purchaseQueue.map((r) => r.requiredByDate.year),
      ..._service.purchaseOrders.map((o) => o.expectedArrivalDate.year),
      ..._service.purchaseOrders.map((o) => o.createdAt.year),
    }.toList()
      ..sort((a, b) => b.compareTo(a));

    return ['All', ...years.map((y) => y.toString())];
  }

  bool _matchesMonthYear(DateTime dt) {
    if (_monthFilter == 'All' && _yearFilter == 'All') return true;
    final int? targetYear =
    _yearFilter == 'All' ? null : int.tryParse(_yearFilter);
    final int? targetMonth = _monthFilter == 'All'
        ? null
        : (_monthLabels.indexOf(_monthFilter) + 1);
    final yearOk = targetYear == null || dt.year == targetYear;
    final monthOk = targetMonth == null || dt.month == targetMonth;
    return yearOk && monthOk;
  }

  List<ProductRequestModel> _getFilteredQueuedReqs() {
    if (_modeFilter != 'All') return [];
    if (_statusFilter != 'All' && _statusFilter != 'To Purchase') {
      return [];
    }

    final q = _service.globalSearchQuery.toLowerCase();
    return _service.purchaseQueue.where((r) {
      if (!_matchesMonthYear(r.requiredByDate)) return false;
      if (q.isEmpty) return true;
      return r.requestNo.toLowerCase().contains(q) ||
          r.skuCode.toLowerCase().contains(q) ||
          r.productName.toLowerCase().contains(q) ||
          r.requestedBy.toLowerCase().contains(q);
    }).toList();
  }

  List<PurchaseOrderModel> _getFilteredOrders() {
    if (_statusFilter == 'To Purchase') return [];

    final q = _service.globalSearchQuery.toLowerCase();
    return _service.purchaseOrders.where((o) {
      if (!_matchesMonthYear(o.expectedArrivalDate)) return false;

      final matchesQuery = q.isEmpty ||
          o.poNumber.toLowerCase().contains(q) ||
          o.skuCode.toLowerCase().contains(q) ||
          o.productName.toLowerCase().contains(q) ||
          o.companyOrStoreName.toLowerCase().contains(q) ||
          o.recipientName.toLowerCase().contains(q);

      bool matchesMode = true;
      if (_modeFilter == 'POP / Offline') {
        matchesMode = o.purchaseMode == PurchaseMode.popOffline;
      } else if (_modeFilter == 'Online') {
        matchesMode = o.purchaseMode == PurchaseMode.online;
      }

      bool matchesStatus = true;
      if (_statusFilter == 'Waiting Delivery') {
        matchesStatus = !o.isReceivedInInventory && !o.isRejectedByInventory;
      } else if (_statusFilter == 'Delivery Done') {
        matchesStatus = o.isReceivedInInventory;
      } else if (_statusFilter == 'Rejected') {
        matchesStatus = o.isRejectedByInventory ||
            o.approvalStatus == AccountsApprovalStatus.rejected;
      }

      return matchesQuery && matchesMode && matchesStatus;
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

  Widget _buildApprovalBadge(PurchaseOrderModel o, InvPalette palette) {
    if (o.isRejectedByInventory) {
      return GlowingStatusBadge(
        label: 'Rejected by Inventory',
        textColor: palette.rosePillText,
        bgColor: palette.rosePillBg,
      );
    }
    if (o.isReceivedInInventory) {
      return GlowingStatusBadge(
        label: 'Delivery Done',
        textColor: palette.emeraldPillText,
        bgColor: palette.emeraldPillBg,
      );
    }
    return GlowingStatusBadge(
      label: 'Ordered • Waiting Delivery',
      textColor: InvPalette.primaryIndigo,
      bgColor: InvPalette.primaryIndigoSoft,
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = _service.palette;
    final monthFilterItems = ['All', ..._monthLabels];
    final yearFilterItems = _getYearFilterItems();
    if (!yearFilterItems.contains(_yearFilter)) {
      _yearFilter = 'All';
    }

    final queuedReqs = _getFilteredQueuedReqs();
    final orders = _getFilteredOrders();

    final List<_UnifiedPurchaseRow> allRows = [
      ...queuedReqs.map(_UnifiedPurchaseRow.fromReq),
      ...orders.map(_UnifiedPurchaseRow.fromOrder),
    ];

    // Pagination calculation
    final int totalItems = allRows.length;
    final int totalPages =
    totalItems == 0 ? 1 : (totalItems / _rowsPerPage).ceil();
    final int safePage = _currentPage.clamp(0, totalPages - 1);
    final int startIndex = safePage * _rowsPerPage;
    final int endIndex = (startIndex + _rowsPerPage).clamp(0, totalItems);
    final List<_UnifiedPurchaseRow> paginatedRows =
    totalItems == 0 ? [] : allRows.sublist(startIndex, endIndex);

    final bool hasActiveFilters = _modeFilter != 'All' ||
        _statusFilter != 'All' ||
        _monthFilter != 'All' ||
        _yearFilter != 'All' ||
        _service.globalSearchQuery.isNotEmpty;

    return LayoutBuilder(
      builder: (context, constraints) {
        final bool isMobile = constraints.maxWidth < 680;
        final bool isWide = constraints.maxWidth >= 980;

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
                    // Left: Mode, Status & Clear
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _buildFilterDropdown(
                          palette: palette,
                          label: 'Mode',
                          value: _modeFilter,
                          items: const ['All', 'POP / Offline', 'Online'],
                          onChanged: (v) => setState(() {
                            _modeFilter = v ?? 'All';
                            _currentPage = 0;
                          }),
                        ),
                        _buildFilterDropdown(
                          palette: palette,
                          label: 'Status',
                          value: _statusFilter,
                          items: const [
                            'All',
                            'To Purchase',
                            'Waiting Delivery',
                            'Delivery Done',
                            'Rejected',
                          ],
                          onChanged: (v) => setState(() {
                            _statusFilter = v ?? 'All';
                            _currentPage = 0;
                          }),
                        ),
                        if (hasActiveFilters)
                          TextButton.icon(
                            onPressed: () {
                              setState(() {
                                _modeFilter = 'All';
                                _statusFilter = 'All';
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

              if (totalItems == 0)
                BentoCard(
                  palette: palette,
                  padding: const EdgeInsets.all(40),
                  child: Column(
                    children: [
                      Icon(
                        Icons.shopping_bag_outlined,
                        size: 42,
                        color: palette.textMuted,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'No Purchase Orders created yet.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: palette.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Click "+ New Purchase" above or send a request from Purchase Requisition.',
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
                  paginatedRows,
                  safePage: safePage,
                  totalPages: totalPages,
                  startIndex: startIndex,
                  endIndex: endIndex,
                  totalItems: totalItems,
                )
              else ...[
                  _buildMobileCards(context, palette, paginatedRows),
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
      List<_UnifiedPurchaseRow> pageRows, {
        required int safePage,
        required int totalPages,
        required int startIndex,
        required int endIndex,
        required int totalItems,
      }) {
    final List<DataRow> rows = pageRows.map((entry) {
      if (entry.isQueuedReq) {
        final req = entry.queuedReq!;
        return DataRow(
          cells: [
            DataCell(
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    req.requestNo,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      color: InvPalette.primaryIndigo,
                    ),
                  ),
                  Text(
                    'From Requisition',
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
                    req.productName,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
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
            DataCell(
              Text(
                'Not selected yet',
                style: TextStyle(
                  fontSize: 12,
                  fontStyle: FontStyle.italic,
                  color: palette.textMuted,
                ),
              ),
            ),
            DataCell(
              Text(
                'Est: ₹${req.estimatedUnitPrice.toStringAsFixed(0)} / ${req.uom}',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: palette.textSecondary,
                ),
              ),
            ),
            DataCell(
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    InvFormatters.formatInrFull(req.estimatedTotal),
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: palette.textPrimary,
                    ),
                  ),
                  Text(
                    '${req.requestedQty} ${req.uom}',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: palette.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            DataCell(Text(_formatDate(req.requiredByDate))),
            DataCell(Text(req.requestedBy)),
            DataCell(
              GlowingStatusBadge(
                label: 'Ready to Purchase',
                textColor: InvPalette.accentCobalt,
                bgColor: InvPalette.primaryIndigoSoft,
              ),
            ),
            DataCell(
              ElevatedButton.icon(
                onPressed: () => PurchaseOrdersScreen.showCreateOrderModal(
                  context,
                  _service,
                  sourceRequest: req,
                ),
                icon: const Icon(
                  Icons.add_shopping_cart_rounded,
                  size: 14,
                ),
                label: const Text(
                  'Create Purchase',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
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
          ],
        );
      }

      final o = entry.order!;
      final bool isOnline = o.purchaseMode == PurchaseMode.online;
      return DataRow(
        cells: [
          DataCell(
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  o.poNumber,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    color: InvPalette.primaryIndigo,
                  ),
                ),
                if (o.linkedRequestNo != null)
                  Text(
                    'Ref: ${o.linkedRequestNo}',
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
                  o.productName,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: palette.textPrimary,
                  ),
                ),
                Text(
                  '${o.skuCode} • ${o.warehouseName}',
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
                  o.companyOrStoreName,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: palette.textPrimary,
                  ),
                ),
                Text(
                  isOnline
                      ? (o.productLink.isNotEmpty
                      ? 'Online • Link Attached'
                      : 'Online Store')
                      : 'Vendor (Offline Store)',
                  style: TextStyle(
                    fontSize: 11,
                    color: isOnline
                        ? InvPalette.accentCobalt
                        : palette.textSecondary,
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
                  'Cost: ${InvFormatters.formatInrFull(o.finalUnitCost)} / ${o.uom}',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: palette.textPrimary,
                  ),
                ),
                Text(
                  'POP: ₹${o.popPrice.toStringAsFixed(0)} | Online: ₹${o.onlinePrice.toStringAsFixed(0)}',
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
                  InvFormatters.formatInrFull(o.totalPrice),
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: palette.emeraldPillText,
                  ),
                ),
                Text(
                  '${o.quantity} ${o.uom}',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: palette.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          DataCell(Text(_formatDate(o.expectedArrivalDate))),
          DataCell(Text(o.recipientName)),
          DataCell(_buildApprovalBadge(o, palette)),
          DataCell(
            Text(
              o.isRejectedByInventory
                  ? 'Rejected'
                  : (o.isReceivedInInventory ? 'Delivery Done' : 'Ordered'),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: o.isReceivedInInventory
                    ? palette.emeraldPillText
                    : (o.isRejectedByInventory
                    ? palette.rosePillText
                    : palette.textMuted),
              ),
            ),
          ),
        ],
      );
    }).toList();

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
                  minWidth: max(1240.0, tableBox.maxWidth),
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
                  dataRowMinHeight: 60,
                  dataRowMaxHeight: 72,
                  columns: const [
                    DataColumn(label: Text('PO / REQ NO.')),
                    DataColumn(label: Text('PRODUCT / SKU')),
                    DataColumn(label: Text('VENDOR / STORE')),
                    DataColumn(label: Text('POP / ONLINE PRICE')),
                    DataColumn(label: Text('QTY & TOTAL PRICE')),
                    DataColumn(label: Text('ARRIVAL / REQ DATE')),
                    DataColumn(label: Text('RECIPIENT / REQ BY')),
                    DataColumn(label: Text('STATUS')),
                    DataColumn(label: Text('ACTION')),
                  ],
                  rows: rows,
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
                'Showing ${startIndex + 1}–$endIndex of $totalItems Orders',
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
      List<_UnifiedPurchaseRow> pageRows,
      ) {
    return Column(
      children: pageRows.map((entry) {
        if (entry.isQueuedReq) {
          final req = entry.queuedReq!;
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: BentoCard(
              palette: palette,
              topStripeColor: InvPalette.primaryIndigo,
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
                        req.requestNo,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                          color: InvPalette.primaryIndigo,
                        ),
                      ),
                      GlowingStatusBadge(
                        label: 'Ready to Purchase',
                        textColor: InvPalette.accentCobalt,
                        bgColor: InvPalette.primaryIndigoSoft,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${req.productName} (${req.skuCode})',
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: palette.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Qty: ${req.requestedQty} ${req.uom}  •  By: ${req.requestedBy}  •  Due: ${_formatDate(req.requiredByDate)}',
                    style: TextStyle(
                      fontSize: 12,
                      color: palette.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: () =>
                          PurchaseOrdersScreen.showCreateOrderModal(
                            context,
                            _service,
                            sourceRequest: req,
                          ),
                      icon: const Icon(
                        Icons.add_shopping_cart_rounded,
                        size: 15,
                      ),
                      label: const Text('Create Purchase'),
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
            ),
          );
        }

        final o = entry.order!;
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
                      o.poNumber,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                        color: InvPalette.primaryIndigo,
                      ),
                    ),
                    _buildApprovalBadge(o, palette),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  o.productName,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: palette.textPrimary,
                  ),
                ),
                Text(
                  '${o.companyOrStoreName} (${o.purchaseMode == PurchaseMode.online ? 'Online' : 'Vendor - Offline'})',
                  style: TextStyle(
                    fontSize: 12,
                    color: palette.textSecondary,
                  ),
                ),
                if (o.purchaseMode == PurchaseMode.online &&
                    o.productLink.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    'Link: ${o.productLink}',
                    style: const TextStyle(
                      fontSize: 11,
                      color: InvPalette.accentCobalt,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
                Divider(height: 18, color: palette.border),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Text(
                        '${o.quantity} ${o.uom} × ₹${o.finalUnitCost.toStringAsFixed(0)}',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: palette.textSecondary,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      InvFormatters.formatInrFull(o.totalPrice),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: palette.emeraldPillText,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Arrival: ${_formatDate(o.expectedArrivalDate)}  •  Recipient: ${o.recipientName}',
                  style: TextStyle(fontSize: 11.5, color: palette.textMuted),
                ),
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

// ============================================================================
// SEARCHABLE PRODUCT SELECTOR (BOUNDED POPUP FOR 100+ SKUs)
// ============================================================================
class _SearchableProductField extends StatefulWidget {
  final InvPalette palette;
  final List<ProductModel> products;
  final ProductModel? selectedProduct;
  final ValueChanged<ProductModel> onSelected;

  const _SearchableProductField({
    required this.palette,
    required this.products,
    required this.selectedProduct,
    required this.onSelected,
  });

  @override
  State<_SearchableProductField> createState() =>
      _SearchableProductFieldState();
}

class _SearchableProductFieldState extends State<_SearchableProductField> {
  late final TextEditingController _ctrl;
  final FocusNode _focusNode = FocusNode();

  String _formatLabel(ProductModel p) =>
      '${p.skuCode} — ${p.productName} (Stock: ${p.currentStock} ${p.uom})';

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(
      text: widget.selectedProduct != null
          ? _formatLabel(widget.selectedProduct!)
          : '',
    );
  }

  @override
  void didUpdateWidget(covariant _SearchableProductField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selectedProduct != null &&
        widget.selectedProduct?.id != oldWidget.selectedProduct?.id &&
        !_focusNode.hasFocus) {
      _ctrl.text = _formatLabel(widget.selectedProduct!);
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = widget.palette;
    final currentSelectedLabel = widget.selectedProduct != null
        ? _formatLabel(widget.selectedProduct!)
        : '';

    return LayoutBuilder(
      builder: (context, constraints) {
        return RawAutocomplete<ProductModel>(
          textEditingController: _ctrl,
          focusNode: _focusNode,
          displayStringForOption: _formatLabel,
          optionsBuilder: (TextEditingValue textEditingValue) {
            final q = textEditingValue.text.trim().toLowerCase();
            if (q.isEmpty || q == currentSelectedLabel.toLowerCase()) {
              return widget.products;
            }
            return widget.products.where((p) {
              return p.skuCode.toLowerCase().contains(q) ||
                  p.productName.toLowerCase().contains(q) ||
                  p.warehouseName.toLowerCase().contains(q) ||
                  p.binCode.toLowerCase().contains(q);
            });
          },
          onSelected: (ProductModel p) {
            _ctrl.text = _formatLabel(p);
            _focusNode.unfocus();
            widget.onSelected(p);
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
              onChanged: (_) => setState(() {}),
              style: TextStyle(fontSize: 13, color: palette.textPrimary),
              validator: (_) =>
              widget.selectedProduct == null ? 'Select a product' : null,
              decoration: InputDecoration(
                labelText: 'Select Product / SKU *',
                hintText: 'Type SKU or product name to search...',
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
                        tooltip: 'Clear & search',
                        icon: Icon(
                          Icons.close_rounded,
                          size: 16,
                          color: palette.textSecondary,
                        ),
                        onPressed: () {
                          textEditingController.clear();
                          fieldFocusNode.requestFocus();
                          setState(() {});
                        },
                      ),
                    Icon(
                      Icons.arrow_drop_down_rounded,
                      color: palette.textSecondary,
                    ),
                    const SizedBox(width: 4),
                  ],
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 12,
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
                      final bool isSelected = p.id == widget.selectedProduct?.id;
                      return ListTile(
                        dense: true,
                        selected: isSelected,
                        selectedTileColor:
                        InvPalette.primaryIndigo.withValues(alpha: 0.08),
                        title: Text(
                          '${p.skuCode} — ${p.productName}',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: isSelected
                                ? InvPalette.primaryIndigo
                                : palette.textPrimary,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          'Stock: ${p.currentStock} ${p.uom} • ${p.warehouseName} (${p.binCode})',
                          style: TextStyle(
                            fontSize: 11,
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
  }
}

// ============================================================================
// CREATE PURCHASE ORDER / ENTRY MODAL (ONLY ON PURCHASE ORDERS SCREEN)
// ============================================================================
class _CreatePurchaseOrderDialog extends StatefulWidget {
  final PurchaseService service;
  final ProductRequestModel? sourceRequest;
  final ProductModel? directProduct;

  const _CreatePurchaseOrderDialog({
    required this.service,
    this.sourceRequest,
    this.directProduct,
  });

  @override
  State<_CreatePurchaseOrderDialog> createState() =>
      _CreatePurchaseOrderDialogState();
}

class _CreatePurchaseOrderDialogState
    extends State<_CreatePurchaseOrderDialog> {
  final _formKey = GlobalKey<FormState>();

  ProductModel? _selectedProduct;
  String? _selectedVendorId;
  PurchaseMode _mode = PurchaseMode.popOffline;
  late DateTime _arrivalDate;
  bool _isSubmitting = false;

  late TextEditingController _qtyCtrl;
  late TextEditingController _popPriceCtrl;
  late TextEditingController _onlinePriceCtrl;
  late TextEditingController _costCtrl;
  late TextEditingController _storeCtrl;
  late TextEditingController _linkCtrl;
  late TextEditingController _recipientCtrl;
  late TextEditingController _arrivalDateCtrl;
  late TextEditingController _remarksCtrl;

  String _formatDate(DateTime dt) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${dt.day.toString().padLeft(2, '0')} ${months[dt.month - 1]} ${dt.year}';
  }

  bool _isValidProductUrl(String raw) {
    final val = raw.trim();
    if (val.isEmpty || val.contains(' ')) return false;
    final uri = Uri.tryParse(val);
    if (uri == null || !uri.hasScheme || !uri.hasAuthority) return false;
    if (uri.scheme != 'http' && uri.scheme != 'https') return false;
    final host = uri.host;
    if (host.isEmpty || !host.contains('.') || host.startsWith('.') || host.endsWith('.')) {
      return false;
    }
    return true;
  }

  @override
  void initState() {
    super.initState();
    final req = widget.sourceRequest;
    final prod = widget.directProduct ??
        (req == null && widget.service.inventoryProducts.isNotEmpty
            ? widget.service.inventoryProducts.first
            : null);

    _selectedProduct = prod;
    _arrivalDate =
        req?.requiredByDate ?? DateTime.now().add(const Duration(days: 5));

    final int? baseQty = req?.requestedQty;

    _qtyCtrl = TextEditingController(text: baseQty != null ? '$baseQty' : '');
    _popPriceCtrl = TextEditingController();
    _onlinePriceCtrl = TextEditingController();
    _costCtrl = TextEditingController();
    _storeCtrl = TextEditingController();
    _linkCtrl = TextEditingController();
    _recipientCtrl = TextEditingController(text: req?.requestedBy ?? '');
    _arrivalDateCtrl = TextEditingController(text: _formatDate(_arrivalDate));
    _remarksCtrl = TextEditingController(text: req?.remarks ?? '');
  }

  @override
  void dispose() {
    _qtyCtrl.dispose();
    _popPriceCtrl.dispose();
    _onlinePriceCtrl.dispose();
    _costCtrl.dispose();
    _storeCtrl.dispose();
    _linkCtrl.dispose();
    _recipientCtrl.dispose();
    _arrivalDateCtrl.dispose();
    _remarksCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickArrivalDate() async {
    if (_isSubmitting) return;
    final picked = await showDatePicker(
      context: context,
      initialDate: _arrivalDate,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null) {
      setState(() {
        _arrivalDate = picked;
        _arrivalDateCtrl.text = _formatDate(picked);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = widget.service.palette;
    final req = widget.sourceRequest;
    final bool isCompact = MediaQuery.sizeOf(context).width < 520;

    final int qty = int.tryParse(_qtyCtrl.text.trim()) ?? 0;
    final double unitCost = double.tryParse(_costCtrl.text.trim()) ?? 0;
    final double total = qty * unitCost;
    final String uom = req?.uom ?? _selectedProduct?.uom ?? 'Pcs';

    return AlertDialog(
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
                    color: InvPalette.primaryIndigoSoft,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.shopping_bag_outlined,
                    color: InvPalette.primaryIndigo,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    req != null
                        ? 'Create Purchase (${req.requestNo})'
                        : 'Create New Purchase Entry',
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
            onPressed: _isSubmitting ? null : () => Navigator.pop(context),
            icon: Icon(Icons.close_rounded, color: palette.textSecondary),
          ),
        ],
      ),
      content: SizedBox(
        width: 560,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (req != null)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                      color: palette.cardElevated,
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(color: palette.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${req.skuCode} — ${req.productName}',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: palette.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Warehouse: ${req.warehouseName} (${req.binCode})',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: palette.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  _SearchableProductField(
                    palette: palette,
                    products: widget.service.inventoryProducts,
                    selectedProduct: _selectedProduct,
                    onSelected: (p) {
                      setState(() {
                        _selectedProduct = p;
                      });
                    },
                  ),
                const SizedBox(height: 12),

                // Purchase Mode Toggle (POP / Offline vs Online)
                Row(
                  children: [
                    Expanded(
                      child: ChoiceChip(
                        label: const Text('POP / Offline Store'),
                        selected: _mode == PurchaseMode.popOffline,
                        onSelected: _isSubmitting
                            ? null
                            : (_) {
                          setState(() {
                            _mode = PurchaseMode.popOffline;
                            _costCtrl.text = _popPriceCtrl.text;
                            _linkCtrl.clear();
                          });
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ChoiceChip(
                        label: const Text('Online Purchase'),
                        selected: _mode == PurchaseMode.online,
                        onSelected: _isSubmitting
                            ? null
                            : (_) {
                          setState(() {
                            _mode = PurchaseMode.online;
                            _costCtrl.text = _onlinePriceCtrl.text;
                          });
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // POP Price + Online Price
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _popPriceCtrl,
                        keyboardType: TextInputType.number,
                        onChanged: (v) {
                          if (_mode == PurchaseMode.popOffline) {
                            _costCtrl.text = v;
                          }
                          setState(() {});
                        },
                        style: TextStyle(
                          fontSize: 13,
                          color: palette.textPrimary,
                        ),
                        decoration: InputDecoration(
                          labelText: 'POP Price (₹)',
                          hintText: 'Enter POP price',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _onlinePriceCtrl,
                        keyboardType: TextInputType.number,
                        onChanged: (v) {
                          if (_mode == PurchaseMode.online) {
                            _costCtrl.text = v;
                          }
                          setState(() {});
                        },
                        style: TextStyle(
                          fontSize: 13,
                          color: palette.textPrimary,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Online Price (₹)',
                          hintText: 'Enter online price',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Final Cost + Quantity
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _costCtrl,
                        keyboardType: TextInputType.number,
                        onChanged: (_) => setState(() {}),
                        validator: (v) {
                          final n = double.tryParse(v?.trim() ?? '');
                          if (n == null || n <= 0) return 'Enter valid cost';
                          return null;
                        },
                        style: TextStyle(
                          fontSize: 13,
                          color: palette.textPrimary,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Final Unit Cost (₹) *',
                          hintText: 'Enter unit cost',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _qtyCtrl,
                        keyboardType: TextInputType.number,
                        onChanged: (_) => setState(() {}),
                        validator: (v) {
                          final n = int.tryParse(v?.trim() ?? '');
                          if (n == null || n <= 0) return 'Invalid qty';
                          return null;
                        },
                        style: TextStyle(
                          fontSize: 13,
                          color: palette.textPrimary,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Quantity ($uom) *',
                          hintText: 'Enter quantity',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Live Auto-Calculated Total Price Strip
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: palette.emeraldPillBg,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Total Purchase Value ($qty $uom)',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: palette.emeraldPillText,
                        ),
                      ),
                      Text(
                        InvFormatters.formatInrFull(total),
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: palette.emeraldPillText,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // OFFLINE -> Select Vendor (No Product Link)
                // ONLINE  -> Company/Store Name + Mandatory Valid Product Link
                if (_mode == PurchaseMode.popOffline)
                  ListenableBuilder(
                    listenable: widget.service,
                    builder: (context, _) {
                      final vendors = widget.service.vendors;
                      final validVendorId = vendors.any(
                            (v) => v.id == _selectedVendorId,
                      )
                          ? _selectedVendorId
                          : null;

                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              value: validVendorId,
                              isExpanded: true,
                              dropdownColor: palette.cardBg,
                              style: TextStyle(
                                fontSize: 13,
                                color: palette.textPrimary,
                              ),
                              hint: Text(
                                vendors.isEmpty
                                    ? 'No vendors — click + to add'
                                    : 'Choose Vendor from Vendor Master',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: palette.textSecondary,
                                ),
                              ),
                              validator: (v) => (v == null || v.isEmpty)
                                  ? 'Please select a vendor'
                                  : null,
                              decoration: InputDecoration(
                                labelText: 'Select Vendor *',
                                prefixIcon: Icon(
                                  Icons.storefront_outlined,
                                  size: 18,
                                  color: palette.textSecondary,
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              ),
                              items: vendors.map((v) {
                                return DropdownMenuItem<String>(
                                  value: v.id,
                                  child: Text(
                                    '${v.name} (${v.vendorCode})',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                );
                              }).toList(),
                              onChanged: _isSubmitting
                                  ? null
                                  : (val) =>
                                  setState(() => _selectedVendorId = val),
                            ),
                          ),
                          const SizedBox(width: 8),
                          SizedBox(
                            height: 52,
                            child: OutlinedButton(
                              onPressed: _isSubmitting
                                  ? null
                                  : () => VendorMasterScreen.showVendorFormModal(
                                context,
                                widget.service,
                              ),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: InvPalette.primaryIndigo,
                                side: BorderSide(color: palette.borderStrong),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              ),
                              child: const Tooltip(
                                message: 'Add New Vendor',
                                child: Icon(Icons.add_rounded, size: 20),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  )
                else ...[
                  TextFormField(
                    controller: _storeCtrl,
                    validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Required' : null,
                    style: TextStyle(fontSize: 13, color: palette.textPrimary),
                    decoration: InputDecoration(
                      labelText: 'Online Store / Company Name *',
                      hintText: 'e.g. Amazon / Flipkart / Robu.in',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _linkCtrl,
                    keyboardType: TextInputType.url,
                    validator: (v) {
                      final val = (v ?? '').trim();
                      if (val.isEmpty) {
                        return 'Product link is required for online purchase';
                      }
                      if (!_isValidProductUrl(val)) {
                        return 'Enter a valid URL (e.g. https://amazon.in/...)';
                      }
                      return null;
                    },
                    style: TextStyle(fontSize: 13, color: palette.textPrimary),
                    decoration: InputDecoration(
                      labelText: 'Product Link *',
                      hintText: 'https://www.amazon.in/...',
                      prefixIcon: Icon(
                        Icons.link_rounded,
                        size: 18,
                        color: palette.textSecondary,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 12),

                // Recipient + Arrival Date
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _recipientCtrl,
                        validator: (v) =>
                        (v == null || v.trim().isEmpty) ? 'Required' : null,
                        style: TextStyle(
                          fontSize: 13,
                          color: palette.textPrimary,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Recipient Name *',
                          hintText: 'Who will receive it?',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _arrivalDateCtrl,
                        readOnly: true,
                        onTap: _pickArrivalDate,
                        style: TextStyle(
                          fontSize: 13,
                          color: palette.textPrimary,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Expected Arrival Date *',
                          prefixIcon: Icon(
                            Icons.event_outlined,
                            size: 17,
                            color: palette.textSecondary,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _remarksCtrl,
                  style: TextStyle(fontSize: 13, color: palette.textPrimary),
                  decoration: InputDecoration(
                    labelText: 'Remarks (Optional)',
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
          onPressed: _isSubmitting ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: InvPalette.primaryIndigo,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
          ),
          icon: _isSubmitting
              ? const SizedBox(
            width: 15,
            height: 15,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: Colors.white,
            ),
          )
              : const Icon(Icons.check_circle_outline_rounded, size: 17),
          label: Text(
            _isSubmitting ? 'Placing Order...' : 'Approve & Place Order',
          ),
          onPressed: _isSubmitting
              ? null
              : () async {
            if (!_formKey.currentState!.validate()) return;
            setState(() => _isSubmitting = true);

            String resolvedStoreName;
            if (_mode == PurchaseMode.popOffline) {
              final vendor = widget.service.vendors.firstWhere(
                    (v) => v.id == _selectedVendorId,
              );
              resolvedStoreName = vendor.name;
            } else {
              resolvedStoreName = _storeCtrl.text.trim();
            }

            final int finalQty = int.tryParse(_qtyCtrl.text.trim()) ?? 0;
            final double finalCost =
                double.tryParse(_costCtrl.text.trim()) ?? 0;

            final res = widget.service.createPurchaseOrder(
              sourceRequest: widget.sourceRequest,
              directProduct: _selectedProduct,
              purchaseMode: _mode,
              popPrice: double.tryParse(_popPriceCtrl.text.trim()) ?? 0,
              onlinePrice:
              double.tryParse(_onlinePriceCtrl.text.trim()) ?? 0,
              finalUnitCost: finalCost,
              quantity: finalQty,
              companyOrStoreName: resolvedStoreName,
              productLink: _mode == PurchaseMode.online
                  ? _linkCtrl.text.trim()
                  : '',
              recipientName: _recipientCtrl.text.trim(),
              expectedArrivalDate: _arrivalDate,
              remarks: _remarksCtrl.text.trim(),
            );

            if (!context.mounted) return;

            if (res.success) {
              final String productDisplay = req != null
                  ? '${req.skuCode} • ${req.productName}'
                  : '${_selectedProduct!.skuCode} • ${_selectedProduct!.productName}';

              await ErpConfirmPopup.popAndShow(
                context,
                title: 'Purchase Order Placed!',
                message: res.message,
                isSuccess: true,
                details: {
                  'Product': productDisplay,
                  'Vendor / Store': resolvedStoreName,
                  'Quantity': '$finalQty $uom',
                  'Total Value': InvFormatters.formatInrFull(
                    finalQty * finalCost,
                  ),
                  'Expected Arrival': _formatDate(_arrivalDate),
                },
              );
            } else {
              setState(() => _isSubmitting = false);
              await ErpConfirmPopup.show(
                context,
                title: 'Order Failed',
                message: res.message,
                isSuccess: false,
              );
            }
          },
        ),
      ],
    );
  }
}