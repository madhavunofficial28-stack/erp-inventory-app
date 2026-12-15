import 'dart:math';
import 'package:flutter/material.dart';
import '../models/inventory_models.dart';
import '../services/inventory_service.dart';
import '../theme/inventory_theme.dart';
import '../theme/erp_confirm_popup.dart';

enum _ExpiryState { none, expired, expiringSoon, valid }

const List<String> _kMonthLabels = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

String _formatDisplayDate(DateTime date) {
  final d = date.day.toString().padLeft(2, '0');
  return '$d ${_kMonthLabels[date.month - 1]} ${date.year}';
}

String _normalizeName(String raw) =>
    raw.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();

InputDecoration _erpInputDecoration({
  required String labelText,
  String? hintText,
  String? prefixText,
  TextStyle? prefixStyle,
  String? helperText,
  TextStyle? helperStyle,
  Widget? prefixIcon,
  Widget? suffixIcon,
}) {
  return InputDecoration(
    labelText: labelText,
    hintText: hintText,
    prefixText: prefixText,
    prefixStyle: prefixStyle,
    helperText: helperText,
    helperStyle: helperStyle,
    prefixIcon: prefixIcon,
    suffixIcon: suffixIcon,
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
  );
}

class ProductMasterScreen extends StatefulWidget {
  final InventoryService service;

  const ProductMasterScreen({super.key, required this.service});

  /// Reusable static modal launcher to Add or Edit an SKU Product from any screen
  static Future<ProductModel?> showProductFormModal(
      BuildContext context,
      InventoryService service, {
        ProductModel? existingProduct,
        String? prefillProductName,
        String? prefillUom,
        double? prefillPurchasePrice,
        bool lockOpeningStockToZero = false,
        bool skipSuccessPopup = false,
      }) {
    return showDialog<ProductModel>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _ProductFormDialog(
        service: service,
        existingProduct: existingProduct,
        prefillProductName: prefillProductName,
        prefillUom: prefillUom,
        prefillPurchasePrice: prefillPurchasePrice,
        lockOpeningStockToZero: lockOpeningStockToZero,
        skipSuccessPopup: skipSuccessPopup,
      ),
    );
  }

  /// Reusable static modal launcher to raise a Product Request to Purchase Module
  static void showProductRequestModal(
      BuildContext context,
      InventoryService service, {
        ProductModel? preselectedProduct,
      }) {
    if (service.products.isEmpty) {
      ErpConfirmPopup.show(
        context,
        title: 'No Products Available',
        message:
        'Add at least one product in Product Master before raising a request.',
        isSuccess: false,
      );
      return;
    }

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _ProductRequestDialog(
        service: service,
        preselectedProduct: preselectedProduct,
      ),
    );
  }

  @override
  State<ProductMasterScreen> createState() => _ProductMasterScreenState();
}

class _ProductMasterScreenState extends State<ProductMasterScreen> {
  static const int _expiryWarningDays = 30;

  int _currentPage = 0;
  int _rowsPerPage = 8;
  String _subCategoryFilter = 'All';
  String _expiryFilter = 'All';
  String _monthFilter = 'All';
  String _yearFilter = 'All';
  bool _wasOnProductTab = false;

  InventoryService get _service => widget.service;

  @override
  void initState() {
    super.initState();
    _wasOnProductTab = _service.activeTabIndex == 1;
    _service.addListener(_handleTabNavigation);
  }

  void _handleTabNavigation() {
    final bool isOnProductTab = _service.activeTabIndex == 1;
    if (_wasOnProductTab && !isOnProductTab) {
      _subCategoryFilter = 'All';
      _expiryFilter = 'All';
      _monthFilter = 'All';
      _yearFilter = 'All';
      _currentPage = 0;
      _resetServiceProductFiltersIfNeeded(clearSearch: true);
    }
    _wasOnProductTab = isOnProductTab;
  }

  void _resetServiceProductFiltersIfNeeded({bool clearSearch = false}) {
    final bool needsFilterReset = _service.productCategoryFilter != 'All' ||
        _service.productWarehouseFilter != 'All' ||
        _service.productHealthFilter != 'All';
    final bool needsSearchReset =
        clearSearch && _service.globalSearchQuery.isNotEmpty;

    if (needsFilterReset || needsSearchReset) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (needsFilterReset) {
          _service.updateProductFilters(
            category: 'All',
            warehouse: 'All',
            health: 'All',
          );
        }
        if (needsSearchReset && _service.globalSearchQuery.isNotEmpty) {
          _service.setGlobalSearch('');
        }
      });
    }
  }

  @override
  void dispose() {
    _service.removeListener(_handleTabNavigation);
    _resetServiceProductFiltersIfNeeded(
      clearSearch: _service.activeTabIndex == 1,
    );
    super.dispose();
  }

  static int? _daysUntilExpiry(DateTime? expiryDate) {
    if (expiryDate == null) return null;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final exp = DateTime(expiryDate.year, expiryDate.month, expiryDate.day);
    return exp.difference(today).inDays;
  }

  static _ExpiryState _getExpiryState(DateTime? expiryDate) {
    final days = _daysUntilExpiry(expiryDate);
    if (days == null) return _ExpiryState.none;
    if (days < 0) return _ExpiryState.expired;
    if (days <= _expiryWarningDays) return _ExpiryState.expiringSoon;
    return _ExpiryState.valid;
  }

  List<String> _getYearFilterItems() {
    final years = <int>{
      DateTime.now().year,
      ..._service.products.map((p) => p.updatedAt.year),
      ..._service.transactions.map((t) => t.timestamp.year),
    }.toList()
      ..sort((a, b) => b.compareTo(a));

    return ['All', ...years.map((y) => y.toString())];
  }

  bool _matchesMonthYear(ProductModel item) {
    if (_monthFilter == 'All' && _yearFilter == 'All') return true;

    final int? targetYear =
    _yearFilter == 'All' ? null : int.tryParse(_yearFilter);
    final int? targetMonth = _monthFilter == 'All'
        ? null
        : (_kMonthLabels.indexOf(_monthFilter) + 1);

    bool matchesDate(DateTime dt) {
      final yearOk = targetYear == null || dt.year == targetYear;
      final monthOk = targetMonth == null || dt.month == targetMonth;
      return yearOk && monthOk;
    }

    final skuTxns = _service.transactions.where(
          (t) =>
      t.productId == item.id ||
          t.skuCode.toLowerCase() == item.skuCode.toLowerCase(),
    );

    if (skuTxns.isNotEmpty) {
      return skuTxns.any((t) => matchesDate(t.timestamp));
    }
    return matchesDate(item.updatedAt);
  }

  List<ProductModel> _getFilteredProducts() {
    final query = _service.globalSearchQuery.toLowerCase();
    final catFilter = _service.productCategoryFilter;
    final whFilter = _service.productWarehouseFilter;
    final healthFilter = _service.productHealthFilter;

    return _service.products.where((item) {
      final matchesQuery = query.isEmpty ||
          item.productName.toLowerCase().contains(query) ||
          item.skuCode.toLowerCase().contains(query) ||
          item.binCode.toLowerCase().contains(query) ||
          item.category.toLowerCase().contains(query) ||
          item.subCategory.toLowerCase().contains(query);

      final matchesCat = catFilter == 'All' || item.category == catFilter;

      final itemSub =
      item.subCategory.trim().isEmpty ? 'General' : item.subCategory.trim();
      final matchesSubCat = catFilter == 'All' ||
          _subCategoryFilter == 'All' ||
          itemSub.toLowerCase() == _subCategoryFilter.toLowerCase();

      final matchesWh = whFilter == 'All' || item.warehouseName == whFilter;

      final bool matchesHealth = switch (healthFilter) {
        'In Stock' => item.health == StockHealth.inStock,
        'Low Stock' => item.health == StockHealth.lowStock,
        'Out of Stock' => item.health == StockHealth.outOfStock,
        'Low & Out' => item.health != StockHealth.inStock,
        _ => true,
      };

      final expState = _getExpiryState(item.expiryDate);
      final bool matchesExpiry = switch (_expiryFilter) {
        'Expired' => expState == _ExpiryState.expired,
        'Expiring Soon' => expState == _ExpiryState.expiringSoon,
        'Expired & Soon' => expState == _ExpiryState.expired ||
            expState == _ExpiryState.expiringSoon,
        'Valid' => expState == _ExpiryState.valid,
        'No Expiry' => expState == _ExpiryState.none,
        _ => true,
      };

      return matchesQuery &&
          matchesCat &&
          matchesSubCat &&
          matchesWh &&
          matchesHealth &&
          matchesExpiry &&
          _matchesMonthYear(item);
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

  @override
  Widget build(BuildContext context) {
    final palette = _service.palette;

    final expiredProducts = _service.products
        .where((p) => _getExpiryState(p.expiryDate) == _ExpiryState.expired)
        .toList();
    final expiringSoonProducts = _service.products
        .where(
            (p) => _getExpiryState(p.expiryDate) == _ExpiryState.expiringSoon)
        .toList();

    final categoryFilterItems = <String>{
      'All',
      ..._service.categoryNames,
      ..._service.products
          .map((p) => p.category)
          .where((name) => name.trim().isNotEmpty),
    }.toList();

    final String activeCat = _service.productCategoryFilter;
    final subCategoryFilterItems = <String>{
      'All',
      if (activeCat != 'All') ..._service.getSubCategories(activeCat),
      if (activeCat != 'All')
        ..._service.products
            .where((p) => p.category == activeCat)
            .map((p) => p.subCategory.trim().isEmpty
            ? 'General'
            : p.subCategory.trim()),
    }.toList();

    if (activeCat == 'All' ||
        !subCategoryFilterItems.contains(_subCategoryFilter)) {
      _subCategoryFilter = 'All';
    }

    final warehouseFilterItems = <String>{
      'All',
      ..._service.warehouses.map((w) => w.name),
      ..._service.products
          .map((p) => p.warehouseName)
          .where((name) => name.trim().isNotEmpty),
    }.toList();

    final monthFilterItems = ['All', ..._kMonthLabels];
    final yearFilterItems = _getYearFilterItems();
    if (!yearFilterItems.contains(_yearFilter)) {
      _yearFilter = 'All';
    }

    final filtered = _getFilteredProducts();

    final int totalItems = filtered.length;
    final int totalPages =
    totalItems == 0 ? 1 : (totalItems / _rowsPerPage).ceil();
    final int safePage = _currentPage.clamp(0, totalPages - 1);
    final int startIndex = safePage * _rowsPerPage;
    final int endIndex = (startIndex + _rowsPerPage).clamp(0, totalItems);
    final List<ProductModel> paginatedProducts =
    totalItems == 0 ? [] : filtered.sublist(startIndex, endIndex);

    return LayoutBuilder(
      builder: (context, constraints) {
        final bool isMobile = constraints.maxWidth < 600;
        final bool isWideTable = constraints.maxWidth >= 920;

        return SingleChildScrollView(
          padding: EdgeInsets.all(isMobile ? 16 : 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (expiredProducts.isNotEmpty ||
                  expiringSoonProducts.isNotEmpty) ...[
                _buildExpiryAlertBanner(
                  palette: palette,
                  expiredCount: expiredProducts.length,
                  expiringSoonCount: expiringSoonProducts.length,
                ),
                const SizedBox(height: 14),
              ],
              BentoCard(
                palette: palette,
                padding: const EdgeInsets.all(16),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _buildFilterPillDropdown(
                          palette: palette,
                          label: 'Category',
                          value: _service.productCategoryFilter,
                          items: categoryFilterItems,
                          onChanged: (val) {
                            setState(() {
                              _currentPage = 0;
                              _subCategoryFilter = 'All';
                            });
                            _service.updateProductFilters(category: val);
                          },
                        ),
                        if (activeCat != 'All')
                          _buildFilterPillDropdown(
                            palette: palette,
                            label: 'Sub-Category',
                            value: _subCategoryFilter,
                            items: subCategoryFilterItems,
                            onChanged: (val) {
                              setState(() {
                                _subCategoryFilter = val ?? 'All';
                                _currentPage = 0;
                              });
                            },
                          ),
                        _buildFilterPillDropdown(
                          palette: palette,
                          label: 'Warehouse',
                          value: _service.productWarehouseFilter,
                          items: warehouseFilterItems,
                          onChanged: (val) {
                            setState(() => _currentPage = 0);
                            _service.updateProductFilters(warehouse: val);
                          },
                        ),
                        _buildFilterPillDropdown(
                          palette: palette,
                          label: 'Stock Health',
                          value: _service.productHealthFilter,
                          items: const [
                            'All',
                            'In Stock',
                            'Low Stock',
                            'Out of Stock',
                            'Low & Out',
                          ],
                          onChanged: (val) {
                            setState(() => _currentPage = 0);
                            _service.updateProductFilters(health: val);
                          },
                        ),
                        _buildFilterPillDropdown(
                          palette: palette,
                          label: 'Expiry',
                          value: _expiryFilter,
                          items: const [
                            'All',
                            'Expired & Soon',
                            'Expired',
                            'Expiring Soon',
                            'Valid',
                            'No Expiry',
                          ],
                          onChanged: (val) {
                            setState(() {
                              _expiryFilter = val ?? 'All';
                              _currentPage = 0;
                            });
                          },
                        ),
                        if (_service.productCategoryFilter != 'All' ||
                            _subCategoryFilter != 'All' ||
                            _service.productWarehouseFilter != 'All' ||
                            _service.productHealthFilter != 'All' ||
                            _expiryFilter != 'All' ||
                            _monthFilter != 'All' ||
                            _yearFilter != 'All' ||
                            _service.globalSearchQuery.isNotEmpty)
                          TextButton.icon(
                            onPressed: () {
                              setState(() {
                                _currentPage = 0;
                                _subCategoryFilter = 'All';
                                _expiryFilter = 'All';
                                _monthFilter = 'All';
                                _yearFilter = 'All';
                              });
                              _service.resetAllFilters();
                            },
                            icon:
                            const Icon(Icons.restart_alt_rounded, size: 16),
                            label: const Text('Clear Filters'),
                          ),
                      ],
                    ),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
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
              if (filtered.isEmpty)
                BentoCard(
                  palette: palette,
                  padding: const EdgeInsets.all(40),
                  child: Center(
                    child: Column(
                      children: [
                        Icon(
                          Icons.search_off_rounded,
                          size: 42,
                          color: palette.textMuted,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'No matching SKUs found for the selected filters.',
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
                            label: const Text('Show All Time SKUs'),
                          ),
                        ],
                      ],
                    ),
                  ),
                )
              else if (isWideTable)
                _buildDesktopDataGrid(
                  context,
                  palette,
                  paginatedProducts,
                  safePage: safePage,
                  totalPages: totalPages,
                  startIndex: startIndex,
                  endIndex: endIndex,
                  totalItems: totalItems,
                )
              else ...[
                  _buildMobileInventoryCards(context, palette, paginatedProducts),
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

  Widget _buildExpiryAlertBanner({
    required InvPalette palette,
    required int expiredCount,
    required int expiringSoonCount,
  }) {
    final bool hasExpired = expiredCount > 0;
    final Color accentColor =
    hasExpired ? palette.rosePillText : Colors.orange.shade700;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: accentColor.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accentColor.withValues(alpha: 0.35)),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 10,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                hasExpired
                    ? Icons.error_outline_rounded
                    : Icons.warning_amber_rounded,
                color: accentColor,
                size: 20,
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Expiry Alerts',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: accentColor,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        if (expiredCount > 0)
                          '$expiredCount SKU${expiredCount > 1 ? 's' : ''} expired',
                        if (expiringSoonCount > 0)
                          '$expiringSoonCount SKU${expiringSoonCount > 1 ? 's' : ''} expiring within $_expiryWarningDays days',
                      ].join('  •  '),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: palette.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              if (expiredCount > 0)
                OutlinedButton(
                  onPressed: () {
                    setState(() {
                      _expiryFilter =
                      _expiryFilter == 'Expired' ? 'All' : 'Expired';
                      _currentPage = 0;
                    });
                  },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: palette.rosePillText,
                    backgroundColor: _expiryFilter == 'Expired'
                        ? palette.rosePillText.withValues(alpha: 0.14)
                        : null,
                    side: BorderSide(
                      color: palette.rosePillText.withValues(alpha: 0.45),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  child: Text(
                    'Expired ($expiredCount)',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              if (expiringSoonCount > 0)
                OutlinedButton(
                  onPressed: () {
                    setState(() {
                      _expiryFilter = _expiryFilter == 'Expiring Soon'
                          ? 'All'
                          : 'Expiring Soon';
                      _currentPage = 0;
                    });
                  },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.orange.shade800,
                    backgroundColor: _expiryFilter == 'Expiring Soon'
                        ? Colors.orange.withValues(alpha: 0.16)
                        : null,
                    side: BorderSide(
                      color: Colors.orange.shade700.withValues(alpha: 0.45),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  child: Text(
                    'Expiring Soon ($expiringSoonCount)',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildExpiryCell(InvPalette palette, DateTime? expiryDate) {
    if (expiryDate == null) {
      return Text(
        '—',
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: palette.textMuted,
        ),
      );
    }

    final int daysLeft = _daysUntilExpiry(expiryDate)!;
    final _ExpiryState state = _getExpiryState(expiryDate);
    final String formatted = _formatDisplayDate(expiryDate);

    final (Color pillColor, String subText) = switch (state) {
      _ExpiryState.expired => (
      palette.rosePillText,
      'Expired ${daysLeft.abs()}d ago',
      ),
      _ExpiryState.expiringSoon => (
      Colors.orange.shade700,
      daysLeft == 0 ? 'Expires today' : 'In ${daysLeft}d',
      ),
      _ExpiryState.valid => (palette.emeraldPillText, 'Valid'),
      _ExpiryState.none => (palette.textMuted, ''),
    };

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          formatted,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: state == _ExpiryState.expired
                ? palette.rosePillText
                : palette.textPrimary,
          ),
        ),
        const SizedBox(height: 2),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: pillColor.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(5),
          ),
          child: Text(
            subText,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: pillColor,
            ),
          ),
        ),
      ],
    );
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

  Widget _buildDesktopDataGrid(
      BuildContext context,
      InvPalette palette,
      List<ProductModel> items, {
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
                  dataRowMinHeight: 58,
                  dataRowMaxHeight: 66,
                  columns: const [
                    DataColumn(label: Text('SKU CODE')),
                    DataColumn(label: Text('PRODUCT & VALUATION')),
                    DataColumn(label: Text('CATEGORY & SUB')),
                    DataColumn(label: Text('WAREHOUSE & BIN')),
                    DataColumn(label: Text('BUY / SELL (MARGIN)')),
                    DataColumn(label: Text('MIN LEVEL')),
                    DataColumn(label: Text('AVAILABLE STOCK')),
                    DataColumn(label: Text('EXPIRY DATE')),
                    DataColumn(label: Text('STATUS')),
                    DataColumn(label: Text('ACTIONS')),
                  ],
                  rows: items.map((item) {
                    return DataRow(
                      cells: [
                        DataCell(
                          Text(
                            item.skuCode,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 12.5,
                              color: InvPalette.primaryIndigo,
                            ),
                          ),
                        ),
                        DataCell(
                          Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.productName,
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                  color: palette.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Stock Value: ${InvFormatters.formatInrFull(item.totalValuation)}',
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
                                item.category,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: palette.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                item.subCategory.isNotEmpty
                                    ? item.subCategory
                                    : 'General',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w500,
                                  color: palette.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        DataCell(
                          BinLocationTag(
                            warehouseName: item.warehouseName,
                            binCode: item.binCode,
                            palette: palette,
                          ),
                        ),
                        DataCell(
                          Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '₹${item.purchasePrice.toStringAsFixed(0)} → ₹${item.sellingPrice.toStringAsFixed(0)}',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: palette.textPrimary,
                                ),
                              ),
                              Text(
                                '+${item.marginPercent.toStringAsFixed(1)}% Margin',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: palette.emeraldPillText,
                                ),
                              ),
                            ],
                          ),
                        ),
                        DataCell(
                          Text(
                            '${item.minReorderLevel} ${item.uom}',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: palette.textSecondary,
                            ),
                          ),
                        ),
                        DataCell(
                          Text(
                            '${item.currentStock} ${item.uom}',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13.5,
                              color: palette.textPrimary,
                            ),
                          ),
                        ),
                        DataCell(_buildExpiryCell(palette, item.expiryDate)),
                        DataCell(
                          GlowingStatusBadge.fromHealth(item.health, palette),
                        ),
                        DataCell(
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: 'Create Product Request (To Purchase)',
                                icon: Icon(
                                  Icons.shopping_cart_checkout_rounded,
                                  size: 18,
                                  color: palette.emeraldPillText,
                                ),
                                onPressed: () =>
                                    ProductMasterScreen.showProductRequestModal(
                                      context,
                                      _service,
                                      preselectedProduct: item,
                                    ),
                              ),
                              IconButton(
                                tooltip: 'Edit SKU Details',
                                icon: Icon(
                                  Icons.edit_outlined,
                                  size: 18,
                                  color: palette.textSecondary,
                                ),
                                onPressed: () =>
                                    ProductMasterScreen.showProductFormModal(
                                      context,
                                      _service,
                                      existingProduct: item,
                                    ),
                              ),
                              IconButton(
                                tooltip: 'Inspect SKU Audit Ledger',
                                icon: const Icon(
                                  Icons.history_rounded,
                                  size: 18,
                                  color: InvPalette.primaryIndigo,
                                ),
                                onPressed: () => _service.navigateToTab(
                                  2,
                                  skuForLedger: item.skuCode,
                                ),
                              ),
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
                'Showing ${startIndex + 1}–$endIndex of $totalItems SKUs',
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

  Widget _buildMobileInventoryCards(
      BuildContext context,
      InvPalette palette,
      List<ProductModel> items,
      ) {
    return Column(
      children: items.map((item) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: BentoCard(
            palette: palette,
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      item.skuCode,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 12.5,
                        color: InvPalette.primaryIndigo,
                      ),
                    ),
                    GlowingStatusBadge.fromHealth(item.health, palette),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  item.productName,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: palette.textPrimary,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '${item.category} → ${item.subCategory.isNotEmpty ? item.subCategory : 'General'}',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: palette.textSecondary,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    BinLocationTag(
                      warehouseName: item.warehouseName,
                      binCode: item.binCode,
                      palette: palette,
                    ),
                    if (item.expiryDate != null)
                      _buildExpiryCell(palette, item.expiryDate),
                  ],
                ),
                Divider(height: 22, color: palette.border),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _buildMobileMetric(
                      palette,
                      'Available',
                      '${item.currentStock} ${item.uom}',
                    ),
                    _buildMobileMetric(
                      palette,
                      'Min Safety',
                      '${item.minReorderLevel} ${item.uom}',
                    ),
                    _buildMobileMetric(
                      palette,
                      'Buy Cost',
                      '₹${item.purchasePrice.toStringAsFixed(0)}',
                    ),
                    _buildMobileMetric(
                      palette,
                      'Valuation',
                      InvFormatters.formatInrCompact(item.totalValuation),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.end,
                  children: [
                    TextButton.icon(
                      onPressed: () => _service.navigateToTab(
                        2,
                        skuForLedger: item.skuCode,
                      ),
                      icon: const Icon(Icons.history_rounded, size: 15),
                      label: const Text('Ledger'),
                    ),
                    TextButton.icon(
                      onPressed: () => ProductMasterScreen.showProductFormModal(
                        context,
                        _service,
                        existingProduct: item,
                      ),
                      icon: const Icon(Icons.edit_outlined, size: 15),
                      label: const Text('Edit'),
                    ),
                    ElevatedButton.icon(
                      onPressed: () =>
                          ProductMasterScreen.showProductRequestModal(
                            context,
                            _service,
                            preselectedProduct: item,
                          ),
                      icon: const Icon(
                        Icons.shopping_cart_checkout_rounded,
                        size: 14,
                      ),
                      label: const Text('Product Request'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: InvPalette.emeraldText,
                        foregroundColor: Colors.white,
                        elevation: 0,
                      ),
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

  Widget _buildMobileMetric(InvPalette palette, String label, String val) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(fontSize: 11, color: palette.textSecondary),
        ),
        const SizedBox(height: 2),
        Text(
          val,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w800,
            color: palette.textPrimary,
          ),
        ),
      ],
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
// ADD / EDIT SKU PRODUCT FORM MODAL
// (LIVE MATCHING PRODUCT LIST + UNIQUE SKU & PRODUCT NAME VALIDATION)
// ============================================================================
class _ProductFormDialog extends StatefulWidget {
  final InventoryService service;
  final ProductModel? existingProduct;
  final String? prefillProductName;
  final String? prefillUom;
  final double? prefillPurchasePrice;
  final bool lockOpeningStockToZero;
  final bool skipSuccessPopup;

  const _ProductFormDialog({
    required this.service,
    this.existingProduct,
    this.prefillProductName,
    this.prefillUom,
    this.prefillPurchasePrice,
    this.lockOpeningStockToZero = false,
    this.skipSuccessPopup = false,
  });

  @override
  State<_ProductFormDialog> createState() => _ProductFormDialogState();
}

class _ProductFormDialogState extends State<_ProductFormDialog> {
  final _formKey = GlobalKey<FormState>();

  late TextEditingController _skuCtrl;
  late TextEditingController _nameCtrl;
  late TextEditingController _categoryCtrl;
  late FocusNode _categoryFocusNode;
  late TextEditingController _subCategoryCtrl;
  late TextEditingController _warehouseCtrl;
  late FocusNode _warehouseFocusNode;
  late TextEditingController _binCtrl;
  late TextEditingController _boxSuffixCtrl;
  late TextEditingController _buyCtrl;
  late TextEditingController _sellCtrl;
  late TextEditingController _reorderCtrl;
  late TextEditingController _stockCtrl;
  late TextEditingController _expiryCtrl;

  late String _uom;
  DateTime? _expiryDate;
  bool _isSubmitting = false;

  bool get _isEdit => widget.existingProduct != null;
  List<String> get _allCategoryNames => widget.service.categoryNames;

  bool _isDuplicateSku(String rawSku) {
    final normalized = rawSku.trim().toUpperCase();
    if (normalized.isEmpty) return false;
    return widget.service.products.any(
          (p) =>
      p.id != widget.existingProduct?.id &&
          p.skuCode.trim().toUpperCase() == normalized,
    );
  }

  ProductModel? _findDuplicateProductByName(String rawName) {
    final normalized = _normalizeName(rawName);
    if (normalized.isEmpty) return null;
    for (final p in widget.service.products) {
      if (p.id == widget.existingProduct?.id) continue;
      if (_normalizeName(p.productName) == normalized) {
        return p;
      }
    }
    return null;
  }

  List<ProductModel> _findSimilarProductsByName(String rawName) {
    final query = _normalizeName(rawName);
    if (query.isEmpty) return const [];

    final matches = widget.service.products.where((p) {
      if (p.id == widget.existingProduct?.id) return false;
      final normalizedProd = _normalizeName(p.productName);
      return normalizedProd.contains(query) || query.contains(normalizedProd);
    }).toList();

    matches.sort((a, b) {
      final na = _normalizeName(a.productName);
      final nb = _normalizeName(b.productName);
      final aExact = na == query ? 0 : (na.startsWith(query) ? 1 : 2);
      final bExact = nb == query ? 0 : (nb.startsWith(query) ? 1 : 2);
      if (aExact != bExact) return aExact.compareTo(bExact);
      return na.compareTo(nb);
    });

    return matches;
  }

  String _generateUniqueAutoSku() {
    final String cat = _matchedCategory ?? _categoryCtrl.text.trim();
    final String sub = _subCategoryCtrl.text.trim();
    return widget.service
        .generateAutoSku(cat, subCategory: sub)
        .toUpperCase();
  }

  String? get _matchedCategory {
    final entered = _categoryCtrl.text.trim().toLowerCase();
    if (entered.isEmpty) return null;
    for (final cat in _allCategoryNames) {
      if (cat.toLowerCase() == entered) return cat;
    }
    return null;
  }

  WarehouseModel? get _matchedWarehouse {
    final entered = _warehouseCtrl.text.trim().toLowerCase();
    if (entered.isEmpty) return null;
    for (final w in widget.service.warehouses) {
      if (w.name.toLowerCase() == entered ||
          w.warehouseCode.toLowerCase() == entered) {
        return w;
      }
    }
    return null;
  }

  /// Deduplicated, clean bin list without "-ALL" (e.g. L1-S1, L1-S4, GEN-R01-B01)
  List<String> _cleanBinsForWarehouse(WarehouseModel? wh) {
    if (wh == null) return <String>[];
    final seen = <String>{};
    final result = <String>[];
    for (final b in wh.bins) {
      final clean = InventoryService.normalizeBinGroup(b.fullBinCode);
      if (clean.isNotEmpty && seen.add(clean.toLowerCase())) {
        result.add(clean);
      }
    }
    return result;
  }

  String _composeFinalBinCode() {
    final base = _binCtrl.text.trim();
    final box =
    _boxSuffixCtrl.text.trim().replaceFirst(RegExp(r'^[\s\-/]+'), '');
    if (base.isEmpty) return '';
    return box.isEmpty ? base : '$base-$box';
  }

  @override
  void initState() {
    super.initState();
    final existing = widget.existingProduct;

    _uom = existing?.uom ?? widget.prefillUom ?? 'Pcs';
    _expiryDate = existing?.expiryDate;

    String initialBaseBin = '';
    String initialBoxSuffix = '';
    if (existing != null && existing.binCode.trim().isNotEmpty) {
      final raw = existing.binCode.trim();
      initialBaseBin = InventoryService.normalizeBinGroup(raw);
      if (raw.toLowerCase().startsWith(initialBaseBin.toLowerCase()) &&
          raw.length > initialBaseBin.length) {
        final rest = raw
            .substring(initialBaseBin.length)
            .replaceFirst(RegExp(r'^[\s\-/]+'), '')
            .trim();
        if (rest.toUpperCase() != 'ALL') {
          initialBoxSuffix = rest;
        }
      }
    }

    _skuCtrl = TextEditingController(text: existing?.skuCode ?? '');
    _nameCtrl = TextEditingController(
      text: existing?.productName ?? widget.prefillProductName ?? '',
    );
    _categoryCtrl = TextEditingController(text: existing?.category ?? '');
    _categoryFocusNode = FocusNode();
    _subCategoryCtrl = TextEditingController(
      text: existing != null && existing.subCategory.trim().isNotEmpty
          ? existing.subCategory.trim()
          : '',
    );
    _warehouseCtrl = TextEditingController(text: existing?.warehouseName ?? '');
    _warehouseFocusNode = FocusNode();
    _binCtrl = TextEditingController(text: initialBaseBin);
    _boxSuffixCtrl = TextEditingController(text: initialBoxSuffix);
    _buyCtrl = TextEditingController(
      text: existing != null
          ? existing.purchasePrice.toStringAsFixed(0)
          : (widget.prefillPurchasePrice != null &&
          widget.prefillPurchasePrice! > 0
          ? widget.prefillPurchasePrice!.toStringAsFixed(0)
          : '250'),
    );
    _sellCtrl = TextEditingController(
      text: existing != null ? existing.sellingPrice.toStringAsFixed(0) : '340',
    );
    _reorderCtrl = TextEditingController(
      text: existing != null ? existing.minReorderLevel.toString() : '25',
    );
    _stockCtrl = TextEditingController(
      text: existing != null
          ? existing.currentStock.toString()
          : (widget.lockOpeningStockToZero ? '0' : '100'),
    );
    _expiryCtrl = TextEditingController(
      text: _expiryDate != null ? _formatDisplayDate(_expiryDate!) : '',
    );
  }

  @override
  void dispose() {
    _skuCtrl.dispose();
    _nameCtrl.dispose();
    _categoryCtrl.dispose();
    _categoryFocusNode.dispose();
    _subCategoryCtrl.dispose();
    _warehouseCtrl.dispose();
    _warehouseFocusNode.dispose();
    _binCtrl.dispose();
    _boxSuffixCtrl.dispose();
    _buyCtrl.dispose();
    _sellCtrl.dispose();
    _reorderCtrl.dispose();
    _stockCtrl.dispose();
    _expiryCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickExpiryDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final initial = (_expiryDate != null && !_expiryDate!.isBefore(today))
        ? _expiryDate!
        : now.add(const Duration(days: 180));

    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: today,
      lastDate: DateTime(2040),
    );
    if (picked != null) {
      setState(() {
        _expiryDate = picked;
        _expiryCtrl.text = _formatDisplayDate(picked);
      });
    }
  }

  Widget _buildLiveMatchingProductsBox(
      InvPalette palette,
      List<ProductModel> matches,
      ProductModel? exactMatch,
      ) {
    final bool hasExact = exactMatch != null;
    final Color borderColor = hasExact
        ? palette.rosePillText.withValues(alpha: 0.55)
        : palette.border;
    final Color headerBg = hasExact
        ? palette.rosePillText.withValues(alpha: 0.10)
        : palette.cardElevated;

    return Container(
      margin: const EdgeInsets.only(top: 8),
      decoration: BoxDecoration(
        color: palette.cardBg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: headerBg,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(7),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  hasExact
                      ? Icons.error_outline_rounded
                      : Icons.info_outline_rounded,
                  size: 15,
                  color: hasExact
                      ? palette.rosePillText
                      : InvPalette.primaryIndigo,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    hasExact
                        ? 'Product already exists under SKU: ${exactMatch.skuCode} (Duplicate not allowed)'
                        : 'Existing matching products (${matches.length}) — verify before registering:',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: hasExact
                          ? palette.rosePillText
                          : palette.textSecondary,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 135),
            child: ListView.separated(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              itemCount: matches.length,
              separatorBuilder: (_, __) =>
                  Divider(height: 1, color: palette.border),
              itemBuilder: (context, index) {
                final item = matches[index];
                final bool isExactRow = exactMatch?.id == item.id;
                return Container(
                  color: isExactRow
                      ? palette.rosePillText.withValues(alpha: 0.06)
                      : Colors.transparent,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    item.productName,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: isExactRow
                                          ? palette.rosePillText
                                          : palette.textPrimary,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (isExactRow) ...[
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 5,
                                      vertical: 1,
                                    ),
                                    decoration: BoxDecoration(
                                      color: palette.rosePillText
                                          .withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      'EXACT MATCH',
                                      style: TextStyle(
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w800,
                                        color: palette.rosePillText,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${item.category} • ${item.warehouseName} (${item.binCode})',
                              style: TextStyle(
                                fontSize: 10.5,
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
                            item.skuCode,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: InvPalette.primaryIndigo,
                            ),
                          ),
                          Text(
                            'Stock: ${item.currentStock} ${item.uom}',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              color: item.currentStock <= 0
                                  ? palette.rosePillText
                                  : palette.emeraldPillText,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = widget.service.palette;
    final double buy = double.tryParse(_buyCtrl.text.trim()) ?? 0;
    final double sell = double.tryParse(_sellCtrl.text.trim()) ?? 0;
    final double marginPct = buy > 0 ? ((sell - buy) / buy) * 100 : 0;

    final ProductModel? exactNameMatch =
    _findDuplicateProductByName(_nameCtrl.text);
    final List<ProductModel> matchingProducts =
    _findSimilarProductsByName(_nameCtrl.text);

    final String? matchedCat = _matchedCategory;
    final List<String> availableSubCategories = matchedCat != null
        ? <String>{
      ...widget.service.getSubCategories(matchedCat),
      if (_isEdit &&
          widget.existingProduct!.category.toLowerCase() ==
              matchedCat.toLowerCase() &&
          widget.existingProduct!.subCategory.trim().isNotEmpty)
        widget.existingProduct!.subCategory.trim(),
    }.toList()
        : <String>[];

    final WarehouseModel? matchedWh = _matchedWarehouse;
    final List<String> availableBins = _cleanBinsForWarehouse(matchedWh);
    final bool hasSelectedBin = availableBins.contains(_binCtrl.text);
    final bool isStockLocked = !_isEdit && widget.lockOpeningStockToZero;

    return AlertDialog(
      backgroundColor: palette.cardBg,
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
                    color: InvPalette.primaryIndigo.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.inventory_2_outlined,
                    color: InvPalette.primaryIndigo,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _isEdit
                        ? 'Edit SKU Master Record'
                        : 'Register New SKU in Catalogue',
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
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 3,
                      child: TextFormField(
                        controller: _skuCtrl,
                        readOnly: true,
                        enableInteractiveSelection: false,
                        autovalidateMode: AutovalidateMode.onUserInteraction,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: InvPalette.primaryIndigo,
                        ),
                        validator: (val) {
                          if (val == null || val.trim().isEmpty) {
                            return 'Select Category & Sub-Category';
                          }
                          final normalized = val.trim().toUpperCase();
                          if (_isDuplicateSku(normalized)) {
                            return 'SKU "$normalized" already exists!';
                          }
                          return null;
                        },
                        decoration: _erpInputDecoration(
                          labelText: 'SKU Code (Auto-Locked) *',
                          hintText: 'Select Category & Sub-Category',
                          suffixIcon: Icon(
                            Icons.lock_outline_rounded,
                            size: 16,
                            color: palette.textMuted,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: _buildDropdown(
                        palette: palette,
                        label: 'Unit (UoM)',
                        value: _uom,
                        items: const ['Pcs', 'Kg', 'Box', 'Ltr', 'Mtr'],
                        onChanged: (val) => setState(() => _uom = val!),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _nameCtrl,
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  onChanged: (_) => setState(() {}),
                  style: TextStyle(fontSize: 13, color: palette.textPrimary),
                  validator: (val) {
                    if (val == null || val.trim().isEmpty) {
                      return 'Required';
                    }
                    final dup = _findDuplicateProductByName(val);
                    if (dup != null) {
                      return 'Already registered under SKU "${dup.skuCode}"!';
                    }
                    return null;
                  },
                  decoration: _erpInputDecoration(
                    labelText: 'Product / Material Description *',
                    hintText:
                    'e.g. 10K 0603 SMD Resistor / SS-316L Steel Coil',
                  ),
                ),
                if (matchingProducts.isNotEmpty)
                  _buildLiveMatchingProductsBox(
                    palette,
                    matchingProducts,
                    exactNameMatch,
                  ),
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: _buildCategoryAutocomplete(palette)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _buildDependentDropdown(
                        palette: palette,
                        label: 'Sub-Category *',
                        parentSelected: matchedCat != null,
                        parentMissingHint: 'Select category first',
                        parentMissingError: 'Select valid category first',
                        emptyHint: 'No sub-categories found',
                        emptyError: 'Add sub-category first',
                        selectHint: 'Select Sub-Category',
                        items: availableSubCategories,
                        currentValue: _subCategoryCtrl.text,
                        onChanged: (val) {
                          setState(() {
                            _subCategoryCtrl.text = val ?? '';
                            if (!_isEdit &&
                                _matchedCategory != null &&
                                _subCategoryCtrl.text.trim().isNotEmpty) {
                              _skuCtrl.text = _generateUniqueAutoSku();
                            }
                          });
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: _buildWarehouseAutocomplete(palette)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _buildDependentDropdown(
                        palette: palette,
                        label: 'Assigned Rack Bin *',
                        parentSelected: matchedWh != null,
                        parentMissingHint: 'Select warehouse first',
                        parentMissingError: 'Select valid warehouse first',
                        emptyHint: 'No rack bins found',
                        emptyError: 'Add rack bin in warehouse first',
                        selectHint: 'Select Rack Bin (e.g. L1-S1)',
                        items: availableBins,
                        currentValue: _binCtrl.text,
                        onChanged: (val) =>
                            setState(() => _binCtrl.text = val ?? ''),
                      ),
                    ),
                  ],
                ),
                if (hasSelectedBin) ...[
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _boxSuffixCtrl,
                    onChanged: (_) => setState(() {}),
                    style: TextStyle(fontSize: 13, color: palette.textPrimary),
                    decoration: _erpInputDecoration(
                      labelText: 'Box / Sub-Location Name (Optional)',
                      hintText: 'e.g. BOX-1-C-01, BOX-3, Shelf-A',
                      prefixText: '${_binCtrl.text.trim()}-',
                      prefixStyle: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: InvPalette.primaryIndigo,
                      ),
                      helperText: 'Final Bin: ${_composeFinalBinCode()}',
                      helperStyle: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: palette.emeraldPillText,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _buildField(
                        palette: palette,
                        controller: _buyCtrl,
                        label: 'Purchase Cost (₹) *',
                        hint: '250',
                        isNumeric: true,
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _buildField(
                        palette: palette,
                        controller: _sellCtrl,
                        label: 'Selling Price (₹) *',
                        hint: '340',
                        isNumeric: true,
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: palette.cardElevated,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: palette.border),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Estimated Gross Margin:',
                        style: TextStyle(
                          fontSize: 12,
                          color: palette.textSecondary,
                        ),
                      ),
                      Text(
                        '₹${(sell - buy).toStringAsFixed(1)} / $_uom (${marginPct.toStringAsFixed(1)}%)',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: marginPct >= 0
                              ? palette.emeraldPillText
                              : palette.rosePillText,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _buildField(
                        palette: palette,
                        controller: _reorderCtrl,
                        label: 'Min Safety Reorder Level *',
                        hint: '25',
                        isNumeric: true,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _buildField(
                        palette: palette,
                        controller: _stockCtrl,
                        label: _isEdit
                            ? 'Current Bin Stock *'
                            : 'Opening Stock Balance *',
                        hint: isStockLocked ? '0' : '100',
                        isNumeric: true,
                        readOnly: isStockLocked,
                        helperText: isStockLocked
                            ? 'PO delivery qty will be added automatically'
                            : null,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _expiryCtrl,
                  readOnly: true,
                  onTap: _pickExpiryDate,
                  style: TextStyle(fontSize: 13, color: palette.textPrimary),
                  decoration: _erpInputDecoration(
                    labelText: 'Expiry Date (Optional)',
                    hintText: 'Select expiry date if applicable',
                    prefixIcon: Icon(
                      Icons.event_outlined,
                      size: 18,
                      color: palette.textSecondary,
                    ),
                    suffixIcon: _expiryDate != null
                        ? IconButton(
                      tooltip: 'Clear Expiry Date',
                      icon: Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: palette.textSecondary,
                      ),
                      onPressed: () {
                        setState(() {
                          _expiryDate = null;
                          _expiryCtrl.clear();
                        });
                      },
                    )
                        : null,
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
            _isSubmitting
                ? (_isEdit ? 'Saving...' : 'Registering...')
                : (_isEdit ? 'Save SKU Changes' : 'Register SKU'),
          ),
          onPressed: (_isSubmitting || exactNameMatch != null)
              ? null
              : () async {
            if (!_formKey.currentState!.validate()) return;

            final String? validCat = _matchedCategory;
            final WarehouseModel? validWh = _matchedWarehouse;
            if (validCat == null || validWh == null) return;

            final String baseBin = _binCtrl.text.trim();
            BinLocationModel? validBin;
            for (final b in validWh.bins) {
              if (InventoryService.matchesBinGroup(
                  b.fullBinCode, baseBin)) {
                validBin = b;
                break;
              }
            }
            if (validBin == null) return;

            setState(() => _isSubmitting = true);

            final product = ProductModel(
              id: widget.existingProduct?.id ??
                  'PRD-${DateTime.now().millisecondsSinceEpoch}',
              skuCode: _skuCtrl.text.trim().toUpperCase(),
              productName: _nameCtrl.text
                  .trim()
                  .replaceAll(RegExp(r'\s+'), ' '),
              category: validCat,
              subCategory: _subCategoryCtrl.text.trim(),
              uom: _uom,
              warehouseId: validWh.id,
              warehouseName: validWh.name,
              binId: validBin.id,
              binCode: _composeFinalBinCode(),
              purchasePrice:
              double.tryParse(_buyCtrl.text.trim()) ?? 0.0,
              sellingPrice:
              double.tryParse(_sellCtrl.text.trim()) ?? 0.0,
              minReorderLevel:
              int.tryParse(_reorderCtrl.text.trim()) ?? 10,
              currentStock: int.tryParse(_stockCtrl.text.trim()) ?? 0,
              expiryDate: _expiryDate,
            );

            final result = await widget.service.saveProduct(
              product,
              isEdit: _isEdit,
            );
            if (!context.mounted) return;

            if (!result.success) {
              setState(() => _isSubmitting = false);
              await ErpConfirmPopup.show(
                context,
                title: 'Duplicate / Save Failed',
                message: result.message,
                isSuccess: false,
              );
              return;
            }

            if (widget.skipSuccessPopup) {
              Navigator.pop(context, product);
              return;
            }

            await ErpConfirmPopup.popAndShow(
              context,
              title: _isEdit ? 'SKU Updated!' : 'Product Registered!',
              message: _isEdit
                  ? '${product.productName} changes have been saved successfully.'
                  : '${product.productName} has been added to Product Master.',
              details: {
                'SKU Code': product.skuCode,
                'Category':
                '${product.category} (${product.subCategory})',
                'Location':
                '${product.warehouseName} • ${product.binCode}',
                'Stock': '${product.currentStock} ${product.uom}',
              },
            );
          },
        ),
      ],
    );
  }

  Widget _buildCategoryAutocomplete(InvPalette palette) {
    final categories = _allCategoryNames;

    return LayoutBuilder(
      builder: (context, constraints) {
        return RawAutocomplete<String>(
          textEditingController: _categoryCtrl,
          focusNode: _categoryFocusNode,
          displayStringForOption: (String cat) => cat,
          optionsBuilder: (TextEditingValue textEditingValue) {
            final query = textEditingValue.text.trim().toLowerCase();
            if (query.isEmpty) return categories;
            return categories.where((cat) {
              if (cat.toLowerCase().contains(query)) return true;
              final subs = widget.service.getSubCategories(cat);
              return subs.any((s) => s.toLowerCase().contains(query));
            });
          },
          onSelected: (String selectedCat) {
            setState(() {
              _categoryCtrl.text = selectedCat;
              final subs = widget.service.getSubCategories(selectedCat);
              if (!subs.contains(_subCategoryCtrl.text)) {
                _subCategoryCtrl.clear();
                if (!_isEdit) _skuCtrl.clear();
              }
            });
          },
          fieldViewBuilder: (
              context,
              textEditingController,
              focusNode,
              onFieldSubmitted,
              ) {
            return TextFormField(
              controller: textEditingController,
              focusNode: focusNode,
              onChanged: (_) {
                setState(() {
                  final matched = _matchedCategory;
                  if (matched != null) {
                    final subs = widget.service.getSubCategories(matched);
                    if (!subs.contains(_subCategoryCtrl.text)) {
                      _subCategoryCtrl.clear();
                    }
                  } else {
                    _subCategoryCtrl.clear();
                  }
                });
              },
              style: TextStyle(fontSize: 13, color: palette.textPrimary),
              validator: (val) {
                if (val == null || val.trim().isEmpty) return 'Required';
                if (_matchedCategory == null) {
                  return 'Select a created category';
                }
                return null;
              },
              decoration: _erpInputDecoration(
                labelText: 'Category *',
                hintText: categories.isEmpty
                    ? 'Create category first'
                    : 'Type to search category...',
                suffixIcon: Icon(
                  Icons.arrow_drop_down_rounded,
                  color: palette.textSecondary,
                ),
              ),
            );
          },
          optionsViewBuilder: (context, onSelected, options) {
            return Align(
              alignment: Alignment.topLeft,
              child: Material(
                elevation: 6,
                color: palette.cardBg,
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  width: constraints.maxWidth,
                  constraints: const BoxConstraints(maxHeight: 210),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: palette.border),
                  ),
                  child: ListView.separated(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    shrinkWrap: true,
                    itemCount: options.length,
                    separatorBuilder: (_, __) =>
                        Divider(height: 1, color: palette.border),
                    itemBuilder: (context, index) {
                      final cat = options.elementAt(index);
                      final subList = widget.service.getSubCategories(cat);
                      final subPreview = subList.isEmpty
                          ? 'No sub-categories'
                          : '${subList.length} Sub-Categories (${subList.take(2).join(', ')}${subList.length > 2 ? '...' : ''})';
                      return ListTile(
                        dense: true,
                        visualDensity: VisualDensity.compact,
                        title: Text(
                          cat,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: palette.textPrimary,
                          ),
                        ),
                        subtitle: Text(
                          subPreview,
                          style: TextStyle(
                            fontSize: 11,
                            color: palette.textSecondary,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        onTap: () => onSelected(cat),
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

  Widget _buildWarehouseAutocomplete(InvPalette palette) {
    final warehouses = widget.service.warehouses;

    return LayoutBuilder(
      builder: (context, constraints) {
        return RawAutocomplete<WarehouseModel>(
          textEditingController: _warehouseCtrl,
          focusNode: _warehouseFocusNode,
          displayStringForOption: (WarehouseModel wh) => wh.name,
          optionsBuilder: (TextEditingValue textEditingValue) {
            final query = textEditingValue.text.trim().toLowerCase();
            if (query.isEmpty) return warehouses;
            return warehouses.where((wh) {
              return wh.name.toLowerCase().contains(query) ||
                  wh.warehouseCode.toLowerCase().contains(query);
            });
          },
          onSelected: (WarehouseModel selectedWh) {
            setState(() {
              _warehouseCtrl.text = selectedWh.name;
              final cleanBins = _cleanBinsForWarehouse(selectedWh);
              if (!cleanBins.contains(_binCtrl.text)) {
                _binCtrl.clear();
                _boxSuffixCtrl.clear();
              }
            });
          },
          fieldViewBuilder: (
              context,
              textEditingController,
              focusNode,
              onFieldSubmitted,
              ) {
            return TextFormField(
              controller: textEditingController,
              focusNode: focusNode,
              onChanged: (_) {
                setState(() {
                  final wh = _matchedWarehouse;
                  if (wh != null) {
                    final cleanBins = _cleanBinsForWarehouse(wh);
                    if (!cleanBins.contains(_binCtrl.text)) {
                      _binCtrl.clear();
                      _boxSuffixCtrl.clear();
                    }
                  } else {
                    _binCtrl.clear();
                    _boxSuffixCtrl.clear();
                  }
                });
              },
              style: TextStyle(fontSize: 13, color: palette.textPrimary),
              validator: (val) {
                if (val == null || val.trim().isEmpty) return 'Required';
                if (_matchedWarehouse == null) {
                  return 'Select a created warehouse';
                }
                return null;
              },
              decoration: _erpInputDecoration(
                labelText: 'Assigned Warehouse *',
                hintText: warehouses.isEmpty
                    ? 'Create warehouse first'
                    : 'Type to search warehouse...',
                suffixIcon: Icon(
                  Icons.arrow_drop_down_rounded,
                  color: palette.textSecondary,
                ),
              ),
            );
          },
          optionsViewBuilder: (context, onSelected, options) {
            return Align(
              alignment: Alignment.topLeft,
              child: Material(
                elevation: 6,
                color: palette.cardBg,
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  width: constraints.maxWidth,
                  constraints: const BoxConstraints(maxHeight: 210),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: palette.border),
                  ),
                  child: ListView.separated(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    shrinkWrap: true,
                    itemCount: options.length,
                    separatorBuilder: (_, __) =>
                        Divider(height: 1, color: palette.border),
                    itemBuilder: (context, index) {
                      final wh = options.elementAt(index);
                      final binCount = _cleanBinsForWarehouse(wh).length;
                      return ListTile(
                        dense: true,
                        visualDensity: VisualDensity.compact,
                        title: Text(
                          wh.name,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: palette.textPrimary,
                          ),
                        ),
                        subtitle: Text(
                          '${wh.warehouseCode} • $binCount Rack Bins',
                          style: TextStyle(
                            fontSize: 11,
                            color: palette.textSecondary,
                          ),
                        ),
                        onTap: () => onSelected(wh),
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

  Widget _buildDependentDropdown({
    required InvPalette palette,
    required String label,
    required bool parentSelected,
    required String parentMissingHint,
    required String parentMissingError,
    required String emptyHint,
    required String emptyError,
    required String selectHint,
    required List<String> items,
    required String currentValue,
    required ValueChanged<String?> onChanged,
  }) {
    if (!parentSelected || items.isEmpty) {
      return DropdownButtonFormField<String>(
        value: null,
        isExpanded: true,
        items: const [],
        onChanged: null,
        validator: (_) => parentSelected ? emptyError : parentMissingError,
        decoration: _erpInputDecoration(
          labelText: label,
          hintText: parentSelected ? emptyHint : parentMissingHint,
        ),
      );
    }

    final String? safeVal = items.contains(currentValue) ? currentValue : null;

    return DropdownButtonFormField<String>(
      value: safeVal,
      isExpanded: true,
      menuMaxHeight: 220, // Zyada items hone par smooth scroll hoga, overflow nahi
      borderRadius: BorderRadius.circular(10),
      dropdownColor: palette.cardBg,
      style: TextStyle(fontSize: 13, color: palette.textPrimary),
      hint: Text(
        selectHint,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 13, color: palette.textSecondary),
      ),
      validator: (val) =>
      (val == null || val.trim().isEmpty) ? 'Required' : null,
      decoration: _erpInputDecoration(labelText: label),
      items: items
          .map(
            (e) => DropdownMenuItem<String>(
          value: e,
          child: Text(
            e,
            overflow: TextOverflow.ellipsis,
            maxLines: 1,
          ),
        ),
      )
          .toList(),
      onChanged: onChanged,
    );
  }

  Widget _buildField({
    required InvPalette palette,
    required TextEditingController controller,
    required String label,
    required String hint,
    bool isNumeric = false,
    bool readOnly = false,
    String? helperText,
    ValueChanged<String>? onChanged,
  }) {
    return TextFormField(
      controller: controller,
      readOnly: readOnly,
      keyboardType: isNumeric ? TextInputType.number : TextInputType.text,
      onChanged: onChanged,
      style: TextStyle(
        fontSize: 13,
        color: readOnly ? palette.textSecondary : palette.textPrimary,
      ),
      validator: (val) =>
      (val == null || val.trim().isEmpty) ? 'Required' : null,
      decoration: _erpInputDecoration(
        labelText: label,
        hintText: hint,
        helperText: helperText,
        helperStyle: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: palette.emeraldPillText,
        ),
      ),
    );
  }

  Widget _buildDropdown({
    required InvPalette palette,
    required String label,
    required String value,
    required List<String> items,
    required ValueChanged<String?> onChanged,
  }) {
    return DropdownButtonFormField<String>(
      value: items.contains(value) ? value : items.first,
      isExpanded: true,
      dropdownColor: palette.cardBg,
      style: TextStyle(fontSize: 13, color: palette.textPrimary),
      decoration: _erpInputDecoration(labelText: label),
      items: items
          .map((e) => DropdownMenuItem(value: e, child: Text(e)))
          .toList(),
      onChanged: onChanged,
    );
  }
}

// ============================================================================
// CREATE PRODUCT REQUEST MODAL (SENT TO PURCHASE MODULE)
// ============================================================================
class _ProductRequestDialog extends StatefulWidget {
  final InventoryService service;
  final ProductModel? preselectedProduct;

  const _ProductRequestDialog({
    required this.service,
    this.preselectedProduct,
  });

  @override
  State<_ProductRequestDialog> createState() => _ProductRequestDialogState();
}

class _ProductRequestDialogState extends State<_ProductRequestDialog> {
  final _formKey = GlobalKey<FormState>();

  ProductModel? _selectedProduct;

  late TextEditingController _skuSearchCtrl;
  late FocusNode _skuSearchFocusNode;
  late TextEditingController _reqNoCtrl;
  late TextEditingController _qtyCtrl;
  late TextEditingController _priceCtrl;
  late TextEditingController _requestedByCtrl;
  late TextEditingController _requiredDateCtrl;
  late TextEditingController _remarksCtrl;

  RequestPriority _priority = RequestPriority.normal;
  late DateTime _requiredByDate;
  bool _isSubmitting = false;

  static String _formatProductDisplay(ProductModel p) =>
      '${p.skuCode} — ${p.productName} (Stock: ${p.currentStock} ${p.uom})';

  static String _priorityLabel(RequestPriority p) => switch (p) {
    RequestPriority.normal => 'Normal',
    RequestPriority.urgent => 'Urgent',
    RequestPriority.critical => 'Critical (Immediate)',
  };

  @override
  void initState() {
    super.initState();
    _selectedProduct = widget.preselectedProduct;
    _requiredByDate = DateTime.now().add(const Duration(days: 7));

    _skuSearchCtrl = TextEditingController(
      text: _selectedProduct != null
          ? _formatProductDisplay(_selectedProduct!)
          : '',
    );
    _skuSearchFocusNode = FocusNode();

    _reqNoCtrl = TextEditingController(
      text: widget.service.generateNextRequestNo(),
    );
    _qtyCtrl = TextEditingController();
    _priceCtrl = TextEditingController(
      text: (_selectedProduct != null && _selectedProduct!.purchasePrice > 0)
          ? _selectedProduct!.purchasePrice.toStringAsFixed(0)
          : '',
    );
    _requestedByCtrl = TextEditingController();
    _requiredDateCtrl = TextEditingController(
      text: _formatDisplayDate(_requiredByDate),
    );
    _remarksCtrl = TextEditingController();
  }

  @override
  void dispose() {
    _skuSearchCtrl.dispose();
    _skuSearchFocusNode.dispose();
    _reqNoCtrl.dispose();
    _qtyCtrl.dispose();
    _priceCtrl.dispose();
    _requestedByCtrl.dispose();
    _requiredDateCtrl.dispose();
    _remarksCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickRequiredDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _requiredByDate,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null) {
      setState(() {
        _requiredByDate = picked;
        _requiredDateCtrl.text = _formatDisplayDate(picked);
      });
    }
  }

  Widget _buildDownwardSkuSelector(InvPalette palette) {
    final products = widget.service.products;
    final String? selectedDisplay = _selectedProduct != null
        ? _formatProductDisplay(_selectedProduct!)
        : null;

    return LayoutBuilder(
      builder: (context, constraints) {
        return RawAutocomplete<ProductModel>(
          textEditingController: _skuSearchCtrl,
          focusNode: _skuSearchFocusNode,
          optionsViewOpenDirection: OptionsViewOpenDirection.down,
          displayStringForOption: _formatProductDisplay,
          optionsBuilder: (TextEditingValue textEditingValue) {
            final query = textEditingValue.text.trim().toLowerCase();
            if (query.isEmpty ||
                (selectedDisplay != null &&
                    query == selectedDisplay.toLowerCase())) {
              return products;
            }
            return products.where((p) {
              return p.skuCode.toLowerCase().contains(query) ||
                  p.productName.toLowerCase().contains(query) ||
                  p.warehouseName.toLowerCase().contains(query) ||
                  p.binCode.toLowerCase().contains(query);
            });
          },
          onSelected: (ProductModel prod) {
            setState(() {
              _selectedProduct = prod;
              _skuSearchCtrl.text = _formatProductDisplay(prod);
              _priceCtrl.text = prod.purchasePrice > 0
                  ? prod.purchasePrice.toStringAsFixed(0)
                  : '';
            });
            _skuSearchFocusNode.unfocus();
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
                if (_selectedProduct != null &&
                    val.trim().toLowerCase() !=
                        _formatProductDisplay(_selectedProduct!).toLowerCase()) {
                  setState(() {
                    _selectedProduct = null;
                    _priceCtrl.clear();
                  });
                }
              },
              validator: (_) => _selectedProduct != null
                  ? null
                  : 'Please select a valid SKU from the list',
              style: TextStyle(fontSize: 13, color: palette.textPrimary),
              decoration: _erpInputDecoration(
                labelText: 'Select Material / SKU *',
                hintText: 'Search SKU code or product name...',
                suffixIcon: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (textEditingController.text.isNotEmpty)
                      IconButton(
                        tooltip: 'Clear & search SKU',
                        icon: Icon(
                          Icons.close_rounded,
                          size: 16,
                          color: palette.textSecondary,
                        ),
                        onPressed: () {
                          textEditingController.clear();
                          setState(() {
                            _selectedProduct = null;
                            _priceCtrl.clear();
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
              ),
            );
          },
          optionsViewBuilder: (context, onSelected, options) {
            return Align(
              alignment: Alignment.topLeft,
              child: Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Material(
                  elevation: 8,
                  color: palette.cardBg,
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    width: constraints.maxWidth,
                    constraints: const BoxConstraints(maxHeight: 220),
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
                        final bool isSelected = _selectedProduct?.id == p.id;
                        return ListTile(
                          dense: true,
                          visualDensity: VisualDensity.compact,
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
                            '${p.warehouseName} • ${p.binCode}',
                            style: TextStyle(
                              fontSize: 11,
                              color: palette.textSecondary,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: Text(
                            'Stock: ${p.currentStock} ${p.uom}',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: p.currentStock <= 0
                                  ? palette.rosePillText
                                  : palette.emeraldPillText,
                            ),
                          ),
                          onTap: () => onSelected(p),
                        );
                      },
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildDownwardPrioritySelector(InvPalette palette) {
    return PopupMenuButton<RequestPriority>(
      tooltip: '',
      initialValue: _priority,
      position: PopupMenuPosition.under,
      offset: const Offset(0, 4),
      elevation: 6,
      color: palette.cardBg,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: palette.border),
      ),
      onSelected: (val) => setState(() => _priority = val),
      itemBuilder: (context) => RequestPriority.values.map((p) {
        final bool isSelected = p == _priority;
        return PopupMenuItem<RequestPriority>(
          value: p,
          height: 38,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                _priorityLabel(p),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                  color: isSelected
                      ? InvPalette.primaryIndigo
                      : palette.textPrimary,
                ),
              ),
              if (isSelected)
                const Icon(
                  Icons.check_rounded,
                  size: 16,
                  color: InvPalette.primaryIndigo,
                ),
            ],
          ),
        );
      }).toList(),
      child: InputDecorator(
        decoration: _erpInputDecoration(labelText: 'Priority *'),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                _priorityLabel(_priority),
                style: TextStyle(fontSize: 13, color: palette.textPrimary),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Icon(
              Icons.arrow_drop_down_rounded,
              color: palette.textSecondary,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReadOnlyInfoTile(
      InvPalette palette,
      String label,
      String value,
      ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: palette.cardElevated,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 11, color: palette.textSecondary),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: palette.textPrimary,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = widget.service.palette;
    final prod = _selectedProduct;
    final int reqQty = int.tryParse(_qtyCtrl.text.trim()) ?? 0;
    final double unitPrice = double.tryParse(_priceCtrl.text.trim()) ?? 0.0;
    final double estValue = reqQty * unitPrice;

    return AlertDialog(
      backgroundColor: palette.cardBg,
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
                    Icons.shopping_cart_checkout_rounded,
                    color: palette.emeraldPillText,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Create Product Request (To Purchase)',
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
        width: 540,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildDownwardSkuSelector(palette),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _reqNoCtrl,
                        style: TextStyle(
                          fontSize: 13,
                          color: palette.textPrimary,
                        ),
                        validator: (v) =>
                        (v == null || v.trim().isEmpty) ? 'Required' : null,
                        decoration:
                        _erpInputDecoration(labelText: 'Request No. *'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(child: _buildDownwardPrioritySelector(palette)),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _buildReadOnlyInfoTile(
                        palette,
                        'Target Warehouse',
                        prod?.warehouseName ?? '—',
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _buildReadOnlyInfoTile(
                        palette,
                        'Target Rack Bin',
                        prod?.binCode ?? '—',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _qtyCtrl,
                        keyboardType: TextInputType.number,
                        onChanged: (_) => setState(() {}),
                        style: TextStyle(
                          fontSize: 13,
                          color: palette.textPrimary,
                        ),
                        validator: (v) {
                          final n = int.tryParse(v?.trim() ?? '');
                          if (n == null || n <= 0) return 'Enter valid qty';
                          return null;
                        },
                        decoration: _erpInputDecoration(
                          labelText: prod != null
                              ? 'Required Quantity (${prod.uom}) *'
                              : 'Required Quantity *',
                          hintText: 'Enter quantity',
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _priceCtrl,
                        keyboardType: TextInputType.number,
                        onChanged: (_) => setState(() {}),
                        style: TextStyle(
                          fontSize: 13,
                          color: palette.textPrimary,
                        ),
                        validator: (v) {
                          final n = double.tryParse(v?.trim() ?? '');
                          if (n == null || n < 0) return 'Enter valid price';
                          return null;
                        },
                        decoration: _erpInputDecoration(
                          labelText: 'Est. Unit Price (₹) *',
                          hintText: 'Enter unit price',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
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
                        prod != null
                            ? 'Current Stock: ${prod.currentStock} ${prod.uom}'
                            : 'Current Stock: —',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: palette.emeraldPillText,
                        ),
                      ),
                      Text(
                        'Est. Value: ${InvFormatters.formatInrFull(estValue)}',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: palette.emeraldPillText,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _requestedByCtrl,
                        style: TextStyle(
                          fontSize: 13,
                          color: palette.textPrimary,
                        ),
                        validator: (v) =>
                        (v == null || v.trim().isEmpty) ? 'Required' : null,
                        decoration: _erpInputDecoration(
                          labelText: 'Requested By *',
                          hintText: 'e.g. Store Lead / Engineer',
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _requiredDateCtrl,
                        readOnly: true,
                        onTap: _pickRequiredDate,
                        style: TextStyle(
                          fontSize: 13,
                          color: palette.textPrimary,
                        ),
                        decoration: _erpInputDecoration(
                          labelText: 'Required By Date *',
                          prefixIcon: Icon(
                            Icons.event_outlined,
                            size: 17,
                            color: palette.textSecondary,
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
                  decoration: _erpInputDecoration(
                    labelText: 'Purpose / Remarks (Optional)',
                    hintText: 'e.g. Low stock replenishment / Project BOM need',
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
            backgroundColor: InvPalette.emeraldText,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(9),
            ),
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
              : const Icon(Icons.send_rounded, size: 17),
          label: Text(
            _isSubmitting ? 'Sending...' : 'Send Request to Purchase',
          ),
          onPressed: _isSubmitting
              ? null
              : () async {
            if (!_formKey.currentState!.validate() ||
                _selectedProduct == null) {
              return;
            }
            final selectedProd = _selectedProduct!;
            setState(() => _isSubmitting = true);

            final result = await widget.service.createProductRequest(
              product: selectedProd,
              requestNo: _reqNoCtrl.text.trim(),
              requestedQty: int.tryParse(_qtyCtrl.text.trim()) ?? 0,
              estimatedUnitPrice:
              double.tryParse(_priceCtrl.text.trim()) ?? 0.0,
              priority: _priority,
              requestedBy: _requestedByCtrl.text.trim(),
              requiredByDate: _requiredByDate,
              remarks: _remarksCtrl.text.trim(),
            );

            if (!context.mounted) return;

            if (result.success) {
              await ErpConfirmPopup.popAndShow(
                context,
                title: 'Request Sent to Purchase!',
                message: result.message,
                details: {
                  'Request No.': _reqNoCtrl.text.trim(),
                  'Product': selectedProd.productName,
                  'Quantity':
                  '${_qtyCtrl.text.trim()} ${selectedProd.uom}',
                  'Warehouse': selectedProd.warehouseName,
                },
              );
            } else {
              setState(() => _isSubmitting = false);
              await ErpConfirmPopup.show(
                context,
                title: 'Request Failed',
                message: result.message,
                isSuccess: false,
              );
            }
          },
        ),
      ],
    );
  }
}