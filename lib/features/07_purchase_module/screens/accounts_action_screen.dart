import 'dart:math';
import 'package:flutter/material.dart';
import '../models/purchase_models.dart';
import '../services/purchase_service.dart';
import '../theme/purchase_theme.dart';
import '../widgets/action_shared_widgets.dart';

class AccountsActionScreen extends StatefulWidget {
  final PurchaseService service;

  const AccountsActionScreen({super.key, required this.service});

  @override
  State<AccountsActionScreen> createState() => _AccountsActionScreenState();
}

class _AccountsActionScreenState extends State<AccountsActionScreen> {
  String _tabFilter =
      'All'; // All | Waiting Delivery | Delivery Done | Rejected

  // Period Filter State (All | Daily | Monthly | Yearly)
  String _periodFilter = 'All';
  int _selectedMonth = DateTime.now().month;
  int _selectedYear = DateTime.now().year;

  // Pagination State
  int _currentPage = 0;
  int _rowsPerPage = 8;

  PurchaseService get _service => widget.service;

  List<int> _getYearOptions() {
    final nowYear = DateTime.now().year;
    final years = <int>{
      nowYear - 2,
      nowYear - 1,
      nowYear,
      nowYear + 1,
      ..._service.purchaseOrders.map((o) => o.createdAt.year),
    }.toList()
      ..sort((a, b) => b.compareTo(a));
    return years;
  }

  bool _matchesPeriod(PurchaseOrderModel o) {
    final dt = o.createdAt;
    final now = DateTime.now();
    if (_periodFilter == 'Daily') {
      return dt.year == now.year && dt.month == now.month && dt.day == now.day;
    }
    if (_periodFilter == 'Monthly') {
      return dt.year == _selectedYear && dt.month == _selectedMonth;
    }
    if (_periodFilter == 'Yearly') {
      return dt.year == _selectedYear;
    }
    return true;
  }

  List<PurchaseOrderModel> _getPeriodFilteredOrders() {
    final q = _service.globalSearchQuery.toLowerCase();
    return _service.purchaseOrders.where((o) {
      if (!_matchesPeriod(o)) return false;
      if (q.isEmpty) return true;
      return o.poNumber.toLowerCase().contains(q) ||
          o.skuCode.toLowerCase().contains(q) ||
          o.productName.toLowerCase().contains(q) ||
          o.companyOrStoreName.toLowerCase().contains(q) ||
          o.recipientName.toLowerCase().contains(q);
    }).toList();
  }

  List<PurchaseOrderModel> _getTabFiltered(List<PurchaseOrderModel> base) {
    return base.where((o) {
      if (_tabFilter == 'Waiting Delivery') {
        return !o.isReceivedInInventory &&
            !o.isRejectedByInventory &&
            o.approvalStatus != AccountsApprovalStatus.rejected;
      } else if (_tabFilter == 'Delivery Done') {
        return o.isReceivedInInventory;
      } else if (_tabFilter == 'Rejected') {
        return o.isRejectedByInventory ||
            o.approvalStatus == AccountsApprovalStatus.rejected;
      }
      return true;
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

  void _openRejectionDialog(
      BuildContext context,
      InvPalette palette,
      PurchaseOrderModel o,
      ) {
    final bool byInventory = o.isRejectedByInventory;
    ActionSharedWidgets.showRejectionDetailsDialog(
      context: context,
      palette: palette,
      title: byInventory ? 'Inventory Rejection Details' : 'Rejection Details',
      headerTitle: '${o.poNumber}  •  ${o.productName}',
      headerSubtitle:
      'SKU: ${o.skuCode}  •  Qty: ${o.quantity} ${o.uom}  •  ${o.warehouseName}',
      rejectedFrom: byInventory ? 'Inventory Team' : 'Purchase Department',
      rejectedBy: byInventory
          ? (o.inventoryRejectedBy.isNotEmpty
          ? o.inventoryRejectedBy
          : 'Inventory Staff')
          : 'Purchase Team',
      rejectionDate:
      byInventory ? o.inventoryRejectionDate : o.approvalDate,
      rejectionReason:
      byInventory ? o.inventoryRejectionReason : o.rejectionReason,
    );
  }

  Widget _buildStatusBadge(PurchaseOrderModel o, InvPalette palette) {
    if (o.isRejectedByInventory) {
      return GlowingStatusBadge(
        label: 'Rejected by Inventory',
        textColor: palette.rosePillText,
        bgColor: palette.rosePillBg,
      );
    }
    if (o.isReceivedInInventory) {
      return GlowingStatusBadge(
        label: 'Delivery Done (Inventory)',
        textColor: palette.emeraldPillText,
        bgColor: palette.emeraldPillBg,
      );
    }
    if (o.approvalStatus == AccountsApprovalStatus.rejected) {
      return GlowingStatusBadge(
        label: 'Rejected',
        textColor: palette.rosePillText,
        bgColor: palette.rosePillBg,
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
    final periodOrders = _getPeriodFilteredOrders();
    final list = _getTabFiltered(periodOrders);
    final yearOptions = _getYearOptions();
    if (!yearOptions.contains(_selectedYear)) {
      _selectedYear = yearOptions.first;
    }

    // Pagination calculation
    final int totalItems = list.length;
    final int totalPages =
    totalItems == 0 ? 1 : (totalItems / _rowsPerPage).ceil();
    final int safePage = _currentPage.clamp(0, totalPages - 1);
    final int startIndex = safePage * _rowsPerPage;
    final int endIndex = (startIndex + _rowsPerPage).clamp(0, totalItems);
    final List<PurchaseOrderModel> paginatedList =
    totalItems == 0 ? [] : list.sublist(startIndex, endIndex);

    final waitingDeliveryCount = periodOrders
        .where((o) =>
    !o.isReceivedInInventory &&
        !o.isRejectedByInventory &&
        o.approvalStatus != AccountsApprovalStatus.rejected)
        .length;
    final deliveryDoneCount =
        periodOrders.where((o) => o.isReceivedInInventory).length;
    final rejectedCount = periodOrders
        .where((o) =>
    o.isRejectedByInventory ||
        o.approvalStatus == AccountsApprovalStatus.rejected)
        .length;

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
              // Filter Toolbar (Status Tabs + Smooth Period/Month/Year Filter)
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
                        tabChip('All (${periodOrders.length})', 'All'),
                        tabChip(
                          'Waiting Delivery ($waitingDeliveryCount)',
                          'Waiting Delivery',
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
                          label: 'Period',
                          value: _periodFilter,
                          items: const ['All', 'Daily', 'Monthly', 'Yearly'],
                          onChanged: (v) {
                            if (v != null) {
                              setState(() {
                                _periodFilter = v;
                                _currentPage = 0;
                              });
                            }
                          },
                        ),
                        if (_periodFilter == 'Monthly')
                          _SmoothFilterDropdown(
                            palette: palette,
                            label: 'Month',
                            value: ActionSharedWidgets
                                .months[_selectedMonth - 1],
                            items: ActionSharedWidgets.months,
                            onChanged: (v) {
                              if (v != null) {
                                final idx =
                                ActionSharedWidgets.months.indexOf(v);
                                if (idx != -1) {
                                  setState(() {
                                    _selectedMonth = idx + 1;
                                    _currentPage = 0;
                                  });
                                }
                              }
                            },
                          ),
                        if (_periodFilter == 'Monthly' ||
                            _periodFilter == 'Yearly')
                          _SmoothFilterDropdown(
                            palette: palette,
                            label: 'Year',
                            value: '$_selectedYear',
                            items: yearOptions.map((y) => '$y').toList(),
                            onChanged: (v) {
                              final parsed = int.tryParse(v ?? '');
                              if (parsed != null) {
                                setState(() {
                                  _selectedYear = parsed;
                                  _currentPage = 0;
                                });
                              }
                            },
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              if (list.isEmpty)
                BentoCard(
                  palette: palette,
                  padding: const EdgeInsets.all(40),
                  child: Column(
                    children: [
                      Icon(
                        Icons.verified_user_outlined,
                        size: 42,
                        color: palette.textMuted,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'No orders in "$_tabFilter" for selected period.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: palette.textPrimary,
                        ),
                      ),
                    ],
                  ),
                )
              else if (isWide)
                _buildDesktopTable(
                  context,
                  palette,
                  paginatedList,
                  safePage: safePage,
                  totalPages: totalPages,
                  startIndex: startIndex,
                  endIndex: endIndex,
                  totalItems: totalItems,
                )
              else ...[
                  _buildMobileCards(context, palette, paginatedList),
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
      List<PurchaseOrderModel> orders, {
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
                  minWidth: max(1120.0, tableBox.maxWidth),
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
                    DataColumn(label: Text('PO NUMBER')),
                    DataColumn(label: Text('PRODUCT / SKU')),
                    DataColumn(label: Text('ATTACH')),
                    DataColumn(label: Text('QTY & TOTAL PRICE')),
                    DataColumn(label: Text('ORDERED / ARRIVAL DATE')),
                    DataColumn(label: Text('RECIPIENT')),
                    DataColumn(label: Text('STATUS / NOTES')),
                  ],
                  rows: orders.map((o) {
                    final bool isRejected =
                        o.approvalStatus == AccountsApprovalStatus.rejected ||
                            o.isRejectedByInventory;
                    final bool isReceived = o.isReceivedInInventory;

                    final String shortReason = o.isRejectedByInventory
                        ? 'By ${o.inventoryRejectedBy.isNotEmpty ? o.inventoryRejectedBy : 'Inventory'}: ${o.inventoryRejectionReason}'
                        : 'Reason: ${o.rejectionReason}';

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
                          ActionSharedWidgets.buildAttachButton(
                            context: context,
                            palette: palette,
                            order: o,
                            purchaseService: _service,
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
                                '${o.quantity} ${o.uom} @ ₹${o.finalUnitCost.toStringAsFixed(0)}',
                                style: TextStyle(
                                  fontSize: 11.5,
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
                                'Arrival: ${ActionSharedWidgets.formatDate(o.expectedArrivalDate)}',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: palette.textPrimary,
                                ),
                              ),
                              Text(
                                o.isRejectedByInventory
                                    ? 'Inv Rej: ${ActionSharedWidgets.formatDate(o.inventoryRejectionDate)}'
                                    : isReceived
                                    ? 'Done: ${ActionSharedWidgets.formatDate(o.receivedDate)}'
                                    : 'Ordered: ${ActionSharedWidgets.formatDate(o.createdAt)}',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight:
                                  (isReceived || o.isRejectedByInventory)
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: o.isRejectedByInventory
                                      ? palette.rosePillText
                                      : isReceived
                                      ? palette.emeraldPillText
                                      : palette.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        DataCell(Text(o.recipientName)),
                        DataCell(
                          Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildStatusBadge(o, palette),
                              if (isRejected) ...[
                                const SizedBox(height: 4),
                                ActionSharedWidgets.buildInlineRejectionLink(
                                  palette: palette,
                                  text: shortReason,
                                  onTap: () => _openRejectionDialog(
                                    context,
                                    palette,
                                    o,
                                  ),
                                ),
                              ],
                            ],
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
      List<PurchaseOrderModel> orders,
      ) {
    return Column(
      children: orders.map((o) {
        final bool isRejected =
            o.approvalStatus == AccountsApprovalStatus.rejected ||
                o.isRejectedByInventory;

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
                    _buildStatusBadge(o, palette),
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
                            '${o.skuCode} — ${o.productName}',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: palette.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${o.quantity} ${o.uom} @ ₹${o.finalUnitCost.toStringAsFixed(0)}',
                            style: TextStyle(
                              fontSize: 12,
                              color: palette.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    ActionSharedWidgets.buildAttachButton(
                      context: context,
                      palette: palette,
                      order: o,
                      purchaseService: _service,
                      compact: true,
                    ),
                  ],
                ),
                Divider(height: 18, color: palette.border),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Text(
                        'Arrival: ${ActionSharedWidgets.formatDate(o.expectedArrivalDate)} • ${o.recipientName}',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: palette.textMuted,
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
                if (isRejected) ...[
                  const SizedBox(height: 10),
                  ActionSharedWidgets.buildMobileRejectionBanner(
                    palette: palette,
                    text: o.isRejectedByInventory
                        ? 'Rejected by ${o.inventoryRejectedBy.isNotEmpty ? o.inventoryRejectedBy : 'Inventory'}: ${o.inventoryRejectionReason}'
                        : 'Rejected: ${o.rejectionReason}',
                    onTap: () => _openRejectionDialog(context, palette, o),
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