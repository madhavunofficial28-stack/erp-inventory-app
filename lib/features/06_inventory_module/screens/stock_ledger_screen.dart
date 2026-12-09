import 'dart:math';
import 'package:flutter/material.dart';
import '../models/inventory_models.dart';
import '../services/inventory_service.dart';
import '../theme/inventory_theme.dart';
import '../theme/erp_confirm_popup.dart';

class StockLedgerScreen extends StatefulWidget {
  final InventoryService service;

  const StockLedgerScreen({super.key, required this.service});

  /// Static modal launcher for receiving GRN Stock Inward from any screen
  static void showGrnInwardModal(
      BuildContext context,
      InventoryService service, {
        ProductModel? preselectedProduct,
      }) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _GrnInwardDialog(
        service: service,
        preselectedProduct: preselectedProduct,
      ),
    );
  }

  @override
  State<StockLedgerScreen> createState() => _StockLedgerScreenState();
}

class _StockLedgerScreenState extends State<StockLedgerScreen> {
  static const List<String> _monthLabels = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  String _selectedTypeFilter = 'All';
  late String _monthFilter;
  late String _yearFilter;
  int _currentPage = 0;
  int _rowsPerPage = 8;

  InventoryService get _service => widget.service;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _monthFilter = _monthLabels[now.month - 1];
    _yearFilter = now.year.toString();
  }

  List<String> _getYearFilterItems() {
    final years = <int>{
      DateTime.now().year,
      ..._service.transactions.map((t) => t.timestamp.year),
    }.toList()
      ..sort((a, b) => b.compareTo(a));

    return ['All', ...years.map((y) => y.toString())];
  }

  List<StockTransactionModel> _getFilteredLedger() {
    final query = _service.globalSearchQuery.toLowerCase();
    final skuFilter = _service.skuLedgerFilter;
    final int? targetYear =
    _yearFilter == 'All' ? null : int.tryParse(_yearFilter);
    final int? targetMonth = _monthFilter == 'All'
        ? null
        : (_monthLabels.indexOf(_monthFilter) + 1);

    return _service.transactions.where((txn) {
      final matchesSkuChip = skuFilter == null || txn.skuCode == skuFilter;

      bool matchesType = true;
      if (_selectedTypeFilter == 'INWARD (GRN)') {
        matchesType = txn.type == TxnType.inwardGrn;
      } else if (_selectedTypeFilter == 'ISSUE (OUT)') {
        matchesType = txn.type == TxnType.materialIssue;
      }

      final matchesYear =
          targetYear == null || txn.timestamp.year == targetYear;
      final matchesMonth =
          targetMonth == null || txn.timestamp.month == targetMonth;

      final matchesSearch = query.isEmpty ||
          txn.txnCode.toLowerCase().contains(query) ||
          txn.skuCode.toLowerCase().contains(query) ||
          txn.productName.toLowerCase().contains(query) ||
          txn.referenceDocNo.toLowerCase().contains(query) ||
          txn.supplierOrDept.toLowerCase().contains(query);

      return matchesSkuChip &&
          matchesType &&
          matchesYear &&
          matchesMonth &&
          matchesSearch;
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

  Widget _buildFilterPillDropdown({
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

  Widget _buildRemarksWithDamageHighlight(String remarks, InvPalette palette) {
    final clean = remarks.trim();
    if (clean.isEmpty) return const SizedBox.shrink();

    final parts = clean
        .split('|')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();

    bool isDamageBadgePart(String part) {
      final lower = part.toLowerCase();
      return (lower.startsWith('damaged:') ||
          lower.startsWith('damaged qty:')) &&
          !RegExp(r':\s*-?0\b').hasMatch(lower);
    }

    final hasDamagePart = parts.any(isDamageBadgePart);

    if (!hasDamagePart) {
      return Text(
        clean,
        style: TextStyle(fontSize: 11, color: palette.textSecondary),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      );
    }

    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 6,
      runSpacing: 4,
      children: parts.map((part) {
        if (isDamageBadgePart(part)) {
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: palette.rosePillBg,
              borderRadius: BorderRadius.circular(5),
              border: Border.all(
                color: palette.rosePillText.withValues(alpha: 0.5),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.warning_amber_rounded,
                  size: 12,
                  color: palette.rosePillText,
                ),
                const SizedBox(width: 4),
                Text(
                  part,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: palette.rosePillText,
                  ),
                ),
              ],
            ),
          );
        }

        return Text(
          part,
          style: TextStyle(fontSize: 11, color: palette.textSecondary),
        );
      }).toList(),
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

    final logs = _getFilteredLedger();

    // Pagination calculation (safe against filter/search changes)
    final int totalItems = logs.length;
    final int totalPages =
    totalItems == 0 ? 1 : (totalItems / _rowsPerPage).ceil();
    final int safePage = _currentPage.clamp(0, totalPages - 1);
    final int startIndex = safePage * _rowsPerPage;
    final int endIndex = (startIndex + _rowsPerPage).clamp(0, totalItems);
    final List<StockTransactionModel> paginatedLogs =
    totalItems == 0 ? [] : logs.sublist(startIndex, endIndex);

    return LayoutBuilder(
      builder: (context, constraints) {
        final bool isMobile = constraints.maxWidth < 600;
        final bool isWideTable = constraints.maxWidth >= 900;

        return SingleChildScrollView(
          padding: EdgeInsets.all(isMobile ? 16 : 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Top Filter Bar
              BentoCard(
                palette: palette,
                padding: const EdgeInsets.all(16),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    // Left Side: Movement Type Pills & SKU Filter Chip
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        ...['All', 'INWARD (GRN)', 'ISSUE (OUT)'].map((type) {
                          final bool active = _selectedTypeFilter == type;
                          return InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: () => setState(() {
                              _selectedTypeFilter = type;
                              _currentPage = 0;
                            }),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 7,
                              ),
                              decoration: BoxDecoration(
                                color: active
                                    ? InvPalette.primaryIndigo
                                    : palette.cardElevated,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: active
                                      ? InvPalette.primaryIndigo
                                      : palette.border,
                                ),
                              ),
                              child: Text(
                                type,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: active
                                      ? Colors.white
                                      : palette.textSecondary,
                                ),
                              ),
                            ),
                          );
                        }),
                        if (_service.skuLedgerFilter != null)
                          Chip(
                            backgroundColor: InvPalette.primaryIndigoSoft,
                            label: Text(
                              'SKU History: ${_service.skuLedgerFilter}',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: InvPalette.primaryIndigo,
                              ),
                            ),
                            deleteIconColor: InvPalette.primaryIndigo,
                            onDeleted: () {
                              setState(() => _currentPage = 0);
                              _service.navigateToTab(2, skuForLedger: null);
                            },
                          ),
                      ],
                    ),

                    // Right Side: Month, Year & Audit Entries Count
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _buildFilterPillDropdown(
                          palette: palette,
                          label: 'Month',
                          value: _monthFilter,
                          items: monthFilterItems,
                          onChanged: (val) {
                            setState(() {
                              _monthFilter = val ?? 'All';
                              _currentPage = 0;
                            });
                          },
                        ),
                        _buildFilterPillDropdown(
                          palette: palette,
                          label: 'Year',
                          value: _yearFilter,
                          items: yearFilterItems,
                          onChanged: (val) {
                            setState(() {
                              _yearFilter = val ?? 'All';
                              _currentPage = 0;
                            });
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              if (logs.isEmpty)
                BentoCard(
                  palette: palette,
                  padding: const EdgeInsets.all(40),
                  child: Center(
                    child: Column(
                      children: [
                        Text(
                          'No stock transactions found for $_monthFilter $_yearFilter.',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: palette.textSecondary,
                          ),
                        ),
                        if (_monthFilter != 'All' || _yearFilter != 'All') ...[
                          const SizedBox(height: 10),
                          TextButton.icon(
                            onPressed: () {
                              setState(() {
                                _monthFilter = 'All';
                                _yearFilter = 'All';
                                _currentPage = 0;
                              });
                            },
                            icon: const Icon(Icons.history_rounded, size: 16),
                            label: const Text('Show All Time Entries'),
                          ),
                        ],
                      ],
                    ),
                  ),
                )
              else if (isWideTable)
                _buildDesktopLedgerTable(
                  palette,
                  paginatedLogs,
                  safePage: safePage,
                  totalPages: totalPages,
                  startIndex: startIndex,
                  endIndex: endIndex,
                  totalItems: totalItems,
                )
              else ...[
                  _buildMobileLedgerCards(palette, paginatedLogs),
                  BentoCard(
                    palette: palette,
                    padding: EdgeInsets.zero,
                    child: _buildPaginationBar(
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

  Widget _buildDesktopLedgerTable(
      InvPalette palette,
      List<StockTransactionModel> logs, {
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
                  minWidth: max(1040.0, tableBox.maxWidth),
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
                  dataRowMinHeight: 58,
                  dataRowMaxHeight: 76,
                  columns: const [
                    DataColumn(label: Text('TXN ID & TIMESTAMP')),
                    DataColumn(label: Text('SKU & MATERIAL')),
                    DataColumn(label: Text('MOVEMENT TYPE')),
                    DataColumn(label: Text('WAREHOUSE & BIN')),
                    DataColumn(label: Text('QTY DELTA')),
                    DataColumn(label: Text('CLOSING BAL')),
                    DataColumn(label: Text('DOCUMENT REF & PARTY')),
                    DataColumn(label: Text('HANDLED BY')),
                  ],
                  rows: logs.map((t) {
                    final bool isPositive = t.quantityChanged > 0;
                    return DataRow(
                      cells: [
                        DataCell(
                          Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                t.txnCode,
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 12.5,
                                  color: palette.textPrimary,
                                ),
                              ),
                              Text(
                                InvFormatters.formatDateTime(t.timestamp),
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
                                t.productName,
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                  color: palette.textPrimary,
                                ),
                              ),
                              Text(
                                t.skuCode,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: InvPalette.primaryIndigo,
                                ),
                              ),
                            ],
                          ),
                        ),
                        DataCell(
                          GlowingStatusBadge.fromTxnType(t.type, palette),
                        ),
                        DataCell(
                          BinLocationTag(
                            warehouseName: t.warehouseName,
                            binCode: t.binCode,
                            palette: palette,
                          ),
                        ),
                        DataCell(
                          Text(
                            '${isPositive ? '+' : ''}${t.quantityChanged} ${t.uom}',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13.5,
                              color: isPositive
                                  ? palette.emeraldPillText
                                  : palette.rosePillText,
                            ),
                          ),
                        ),
                        DataCell(
                          Text(
                            '${t.runningBalance} ${t.uom}',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                              color: palette.textPrimary,
                            ),
                          ),
                        ),
                        DataCell(
                          Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${t.referenceDocNo} • ${t.supplierOrDept}',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12,
                                  color: palette.textPrimary,
                                ),
                              ),
                              if (t.remarks.isNotEmpty) ...[
                                const SizedBox(height: 3),
                                _buildRemarksWithDamageHighlight(
                                  t.remarks,
                                  palette,
                                ),
                              ],
                            ],
                          ),
                        ),
                        DataCell(
                          Text(
                            t.requestedBy,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: palette.textSecondary,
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
          _buildPaginationBar(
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

  Widget _buildPaginationBar({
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
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Showing ${startIndex + 1}–$endIndex of $totalItems Entries',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: palette.textSecondary,
                ),
              ),
              const SizedBox(width: 14),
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

  Widget _buildMobileLedgerCards(
      InvPalette palette,
      List<StockTransactionModel> logs,
      ) {
    return Column(
      children: logs.map((t) {
        final bool isPositive = t.quantityChanged > 0;
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: BentoCard(
            palette: palette,
            padding: const EdgeInsets.all(15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${t.txnCode} • ${InvFormatters.formatDateTime(t.timestamp)}',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: palette.textSecondary,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    GlowingStatusBadge.fromTxnType(t.type, palette),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  t.productName,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: palette.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                BinLocationTag(
                  warehouseName: '${t.skuCode} • ${t.warehouseName}',
                  binCode: t.binCode,
                  palette: palette,
                ),
                Divider(height: 20, color: palette.border),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${t.referenceDocNo} • ${t.supplierOrDept}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: palette.textPrimary,
                            ),
                          ),
                          if (t.remarks.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            _buildRemarksWithDamageHighlight(
                              t.remarks,
                              palette,
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          '${isPositive ? '+' : ''}${t.quantityChanged} ${t.uom}',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: isPositive
                                ? palette.emeraldPillText
                                : palette.rosePillText,
                          ),
                        ),
                        Text(
                          'Bal: ${t.runningBalance} ${t.uom}',
                          style: TextStyle(
                            fontSize: 11,
                            color: palette.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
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
// RECEIVE STOCK INWARD (GRN) MODAL DIALOG
// (NO DEFAULT PRODUCT/VALUES + AUTO-FILL LOCKED LOCATION/REF + POPUP)
// ============================================================================
class _GrnInwardDialog extends StatefulWidget {
  final InventoryService service;
  final ProductModel? preselectedProduct;

  const _GrnInwardDialog({
    required this.service,
    this.preselectedProduct,
  });

  @override
  State<_GrnInwardDialog> createState() => _GrnInwardDialogState();
}

class _GrnInwardDialogState extends State<_GrnInwardDialog> {
  final _formKey = GlobalKey<FormState>();

  ProductModel? _selectedProduct;
  bool _isSubmitting = false;

  late TextEditingController _productSearchCtrl;
  late FocusNode _productFocusNode;
  late TextEditingController _supplierCtrl;
  late TextEditingController _poRefCtrl;
  late TextEditingController _warehouseCtrl;
  late TextEditingController _binCtrl;
  late TextEditingController _qtyCtrl;
  late TextEditingController _unitCostCtrl;
  late TextEditingController _receivedByCtrl;
  late TextEditingController _remarksCtrl;

  String _formatProductLabel(ProductModel p) =>
      '${p.skuCode} — ${p.productName} (Stock: ${p.currentStock} ${p.uom})';

  @override
  void initState() {
    super.initState();
    _selectedProduct = widget.preselectedProduct;

    _productSearchCtrl = TextEditingController(
      text: _selectedProduct != null
          ? _formatProductLabel(_selectedProduct!)
          : '',
    );
    _productFocusNode = FocusNode();
    _supplierCtrl = TextEditingController();
    _poRefCtrl = TextEditingController(
      text: _selectedProduct != null
          ? widget.service.generateNextGrnPoRef()
          : '',
    );
    _warehouseCtrl = TextEditingController(
      text: _selectedProduct?.warehouseName ?? '',
    );
    _binCtrl = TextEditingController(text: _selectedProduct?.binCode ?? '');
    _qtyCtrl = TextEditingController();
    _unitCostCtrl = TextEditingController();
    _receivedByCtrl = TextEditingController();
    _remarksCtrl = TextEditingController();
  }

  @override
  void dispose() {
    _productSearchCtrl.dispose();
    _productFocusNode.dispose();
    _supplierCtrl.dispose();
    _poRefCtrl.dispose();
    _warehouseCtrl.dispose();
    _binCtrl.dispose();
    _qtyCtrl.dispose();
    _unitCostCtrl.dispose();
    _receivedByCtrl.dispose();
    _remarksCtrl.dispose();
    super.dispose();
  }

  void _onProductPicked(ProductModel prod) {
    setState(() {
      _selectedProduct = prod;
      _productSearchCtrl.text = _formatProductLabel(prod);
      _warehouseCtrl.text = prod.warehouseName;
      _binCtrl.text = prod.binCode;
      if (_poRefCtrl.text.trim().isEmpty) {
        _poRefCtrl.text = widget.service.generateNextGrnPoRef();
      }
    });
    _productFocusNode.unfocus();
  }

  Widget _buildResponsivePair(
      bool isCompact,
      Widget first,
      Widget second,
      ) {
    if (isCompact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          first,
          const SizedBox(height: 12),
          second,
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: first),
        const SizedBox(width: 12),
        Expanded(child: second),
      ],
    );
  }

  Widget _buildProductSelectorField(InvPalette palette) {
    final products = widget.service.products;
    final currentSelectedLabel =
    _selectedProduct != null ? _formatProductLabel(_selectedProduct!) : '';

    return LayoutBuilder(
      builder: (context, constraints) {
        return RawAutocomplete<ProductModel>(
          textEditingController: _productSearchCtrl,
          focusNode: _productFocusNode,
          displayStringForOption: _formatProductLabel,
          optionsBuilder: (TextEditingValue textEditingValue) {
            final q = textEditingValue.text.trim().toLowerCase();
            if (q.isEmpty || q == currentSelectedLabel.toLowerCase()) {
              return products;
            }
            return products.where((p) {
              return p.skuCode.toLowerCase().contains(q) ||
                  p.productName.toLowerCase().contains(q) ||
                  p.warehouseName.toLowerCase().contains(q) ||
                  p.binCode.toLowerCase().contains(q);
            });
          },
          onSelected: _onProductPicked,
          fieldViewBuilder: (
              context,
              textEditingController,
              fieldFocusNode,
              onFieldSubmitted,
              ) {
            return TextFormField(
              controller: textEditingController,
              focusNode: fieldFocusNode,
              enabled: !_isSubmitting,
              onChanged: (_) => setState(() {}),
              style: TextStyle(fontSize: 13, color: palette.textPrimary),
              validator: (_) =>
              _selectedProduct == null ? 'Please select a product' : null,
              decoration: InputDecoration(
                labelText: 'Select Material / SKU *',
                hintText: 'Choose or search product...',
                prefixIcon: Icon(
                  Icons.search_rounded,
                  size: 18,
                  color: palette.textSecondary,
                ),
                suffixIcon: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (textEditingController.text.isNotEmpty && !_isSubmitting)
                      IconButton(
                        tooltip: 'Clear selection',
                        icon: Icon(
                          Icons.close_rounded,
                          size: 16,
                          color: palette.textSecondary,
                        ),
                        onPressed: () {
                          textEditingController.clear();
                          setState(() {
                            _selectedProduct = null;
                            _warehouseCtrl.clear();
                            _binCtrl.clear();
                            _poRefCtrl.clear();
                          });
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
                      final bool isSelected = p.id == _selectedProduct?.id;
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

  @override
  Widget build(BuildContext context) {
    final palette = widget.service.palette;
    final bool isCompact = MediaQuery.sizeOf(context).width < 520;
    final int qty = int.tryParse(_qtyCtrl.text.trim()) ?? 0;
    final double unitCost = double.tryParse(_unitCostCtrl.text.trim()) ?? 0;
    final String uom = _selectedProduct?.uom ?? 'Units';
    final int baseStock = _selectedProduct?.currentStock ?? 0;

    return AlertDialog(
      backgroundColor: palette.cardBg,
      insetPadding: EdgeInsets.symmetric(
        horizontal: isCompact ? 14 : 40,
        vertical: 20,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      titlePadding: EdgeInsets.fromLTRB(
        isCompact ? 16 : 24,
        16,
        isCompact ? 12 : 16,
        8,
      ),
      contentPadding: EdgeInsets.fromLTRB(
        isCompact ? 16 : 24,
        10,
        isCompact ? 16 : 24,
        12,
      ),
      actionsPadding: EdgeInsets.fromLTRB(
        isCompact ? 16 : 24,
        4,
        isCompact ? 16 : 24,
        16,
      ),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: palette.emeraldPillBg,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              Icons.south_west_rounded,
              color: palette.emeraldPillText,
              size: 19,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Receive Stock Inward (GRN Voucher)',
              style: TextStyle(
                fontSize: isCompact ? 15 : 16.5,
                fontWeight: FontWeight.w800,
                color: palette.textPrimary,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 4),
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: _isSubmitting ? null : () => Navigator.pop(context),
            icon: Icon(Icons.close_rounded, color: palette.textSecondary),
          ),
        ],
      ),
      content: SizedBox(
        width: 540,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildProductSelectorField(palette),
                const SizedBox(height: 12),
                _buildResponsivePair(
                  isCompact,
                  _buildTextField(
                    palette,
                    _supplierCtrl,
                    'Supplier / Vendor Name *',
                    hint: 'Enter vendor / supplier name',
                  ),
                  _buildLockedField(
                    palette,
                    _poRefCtrl,
                    'GRN / Purchase Order Ref',
                  ),
                ),
                const SizedBox(height: 12),
                _buildResponsivePair(
                  isCompact,
                  _buildLockedField(
                    palette,
                    _warehouseCtrl,
                    'Target Warehouse',
                  ),
                  _buildLockedField(
                    palette,
                    _binCtrl,
                    'Target Rack Bin',
                  ),
                ),
                const SizedBox(height: 12),
                _buildResponsivePair(
                  isCompact,
                  _buildTextField(
                    palette,
                    _qtyCtrl,
                    'Quantity Received ($uom) *',
                    hint: 'Enter quantity',
                    isNumeric: true,
                    validator: (v) {
                      final n = int.tryParse((v ?? '').trim());
                      if (n == null || n <= 0) return 'Enter valid qty > 0';
                      return null;
                    },
                    onChanged: (_) => setState(() {}),
                  ),
                  _buildTextField(
                    palette,
                    _unitCostCtrl,
                    'Unit Purchase Price (₹) *',
                    hint: 'Enter unit price',
                    isNumeric: true,
                    validator: (v) {
                      final n = double.tryParse((v ?? '').trim());
                      if (n == null || n < 0) return 'Enter valid price';
                      return null;
                    },
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: palette.emeraldPillBg,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 10,
                    runSpacing: 4,
                    children: [
                      Text(
                        'New Closing Balance: ${baseStock + qty} $uom',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: palette.emeraldPillText,
                        ),
                      ),
                      Text(
                        'GRN Value: ${InvFormatters.formatInrFull(qty * unitCost)}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: palette.emeraldPillText,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                _buildTextField(
                  palette,
                  _receivedByCtrl,
                  'Received & Verified By *',
                  hint: 'Enter receiver name',
                ),
                const SizedBox(height: 12),
                _buildTextField(
                  palette,
                  _remarksCtrl,
                  'Inspection / Batch Remarks',
                  hint: 'Enter remarks (optional)',
                  requiredField: false,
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
            backgroundColor: InvPalette.emeraldText,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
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
            _isSubmitting
                ? 'Posting...'
                : (isCompact ? 'Post GRN' : 'Post GRN & Update Stock'),
          ),
          onPressed: _isSubmitting
              ? null
              : () async {
            if (!_formKey.currentState!.validate()) return;
            final prod = _selectedProduct;
            if (prod == null || qty <= 0) return;

            setState(() => _isSubmitting = true);
            try {
              await widget.service.receiveStockGrn(
                product: prod,
                qtyReceived: qty,
                unitCost: unitCost,
                supplierName: _supplierCtrl.text.trim(),
                poReferenceNo: _poRefCtrl.text.trim(),
                targetWarehouseName: _warehouseCtrl.text.trim(),
                targetBinCode: _binCtrl.text.trim(),
                receivedBy: _receivedByCtrl.text.trim(),
                remarks: _remarksCtrl.text.trim(),
              );

              if (!context.mounted) return;
              await ErpConfirmPopup.popAndShow(
                context,
                title: 'GRN Posted Successfully!',
                message: '+$qty ${prod.uom} added to ${prod.productName}.',
                isSuccess: true,
                details: {
                  'GRN Ref': _poRefCtrl.text.trim(),
                  'Product': '${prod.skuCode} • ${prod.productName}',
                  'Location':
                  '${_warehouseCtrl.text.trim()} (${_binCtrl.text.trim()})',
                  'Qty Added': '+$qty ${prod.uom}',
                  'GRN Value':
                  InvFormatters.formatInrFull(qty * unitCost),
                },
              );
            } catch (e) {
              if (!context.mounted) return;
              setState(() => _isSubmitting = false);
              await ErpConfirmPopup.show(
                context,
                title: 'GRN Post Failed',
                message: e.toString().replaceFirst('Exception: ', ''),
                isSuccess: false,
              );
            }
          },
        ),
      ],
    );
  }

  Widget _buildLockedField(
      InvPalette palette,
      TextEditingController ctrl,
      String label,
      ) {
    return TextFormField(
      controller: ctrl,
      readOnly: true,
      canRequestFocus: false,
      enableInteractiveSelection: false,
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: palette.textSecondary,
      ),
      decoration: InputDecoration(
        labelText: label,
        filled: true,
        fillColor: palette.cardElevated,
        suffixIcon: Icon(
          Icons.lock_outline_rounded,
          size: 16,
          color: palette.textMuted,
        ),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: palette.border),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 12,
        ),
      ),
    );
  }

  Widget _buildTextField(
      InvPalette palette,
      TextEditingController ctrl,
      String label, {
        String? hint,
        bool isNumeric = false,
        bool requiredField = true,
        String? Function(String?)? validator,
        ValueChanged<String>? onChanged,
      }) {
    return TextFormField(
      controller: ctrl,
      keyboardType: isNumeric ? TextInputType.number : TextInputType.text,
      onChanged: onChanged,
      style: TextStyle(fontSize: 13, color: palette.textPrimary),
      validator: validator ??
          (requiredField
              ? (v) => (v == null || v.trim().isEmpty) ? 'Required' : null
              : null),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 12,
        ),
      ),
    );
  }
}