import 'dart:math';
import 'package:flutter/material.dart';
import '../models/inventory_models.dart';
import '../services/inventory_service.dart';
import '../theme/inventory_theme.dart';
import '../theme/erp_confirm_popup.dart';

class WarehouseLocationsScreen extends StatefulWidget {
  final InventoryService service;

  const WarehouseLocationsScreen({super.key, required this.service});

  static void showAddWarehouseModal(
      BuildContext context,
      InventoryService service,
      ) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _AddWarehouseDialog(service: service),
    );
  }

  static void showEditWarehouseModal(
      BuildContext context,
      InventoryService service,
      WarehouseModel warehouse,
      ) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _EditWarehouseDialog(
        service: service,
        warehouse: warehouse,
      ),
    );
  }

  static Future<String?> showEditBinDialog(
      BuildContext context,
      InventoryService service, {
        required WarehouseModel warehouse,
        required String currentBinCode,
        required int linkedSkuCount,
      }) {
    return showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _EditBinDialog(
        service: service,
        warehouse: warehouse,
        currentBinCode: currentBinCode,
        linkedSkuCount: linkedSkuCount,
      ),
    );
  }

  static Future<bool> showDeleteWarehouseDialog(
      BuildContext context,
      InventoryService service,
      WarehouseModel wh, {
        required int linkedSkuCount,
      }) async {
    final palette = service.palette;
    bool isDeleting = false;

    final bool? deleted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: palette.cardBg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: palette.rosePillText.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  Icons.delete_outline_rounded,
                  color: palette.rosePillText,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Delete Warehouse?',
                  style: TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                    color: palette.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Are you sure you want to delete "${wh.name}" (${wh.warehouseCode})?',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: palette.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'This will remove the warehouse and its ${wh.bins.length} configured rack bin(s) from your locations directory.',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: palette.textSecondary,
                  ),
                ),
                if (linkedSkuCount > 0) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: palette.rosePillText.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: palette.rosePillText.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.warning_amber_rounded,
                          size: 18,
                          color: palette.rosePillText,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '$linkedSkuCount SKU(s) inside this warehouse will also be permanently deleted from Product Master & all modules.',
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
          ),
          actions: [
            TextButton(
              onPressed: isDeleting ? null : () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: palette.rosePillText,
                foregroundColor: Colors.white,
                elevation: 0,
                padding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              icon: isDeleting
                  ? const SizedBox(
                width: 15,
                height: 15,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
                  : const Icon(Icons.delete_forever_rounded, size: 17),
              label: Text(isDeleting ? 'Deleting...' : 'Delete'),
              onPressed: isDeleting
                  ? null
                  : () async {
                setDialogState(() => isDeleting = true);
                await service.deleteWarehouse(wh.id);
                if (!ctx.mounted) return;
                Navigator.pop(ctx, true);
              },
            ),
          ],
        ),
      ),
    );

    if (deleted == true) {
      if (context.mounted) {
        await ErpConfirmPopup.show(
          context,
          title: 'Warehouse Deleted!',
          message: '"${wh.name}" has been removed from your storage locations.',
          isSuccess: true,
          details: {
            'Warehouse Code': wh.warehouseCode,
            'Warehouse': wh.name,
            'Bins Removed': '${wh.bins.length}',
            if (linkedSkuCount > 0) 'SKUs Removed': '$linkedSkuCount',
          },
        );
      }
      return true;
    }
    return false;
  }

  static Future<bool> showDeleteBinDialog(
      BuildContext context,
      InventoryService service, {
        required WarehouseModel warehouse,
        required String binCode,
        required int linkedSkuCount,
      }) async {
    final palette = service.palette;
    bool isDeleting = false;

    final bool? deleted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: palette.cardBg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: palette.rosePillText.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  Icons.delete_outline_rounded,
                  color: palette.rosePillText,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Delete Rack Bin?',
                  style: TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                    color: palette.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Are you sure you want to delete Rack Bin "$binCode" from "${warehouse.name}"?',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: palette.textPrimary,
                  ),
                ),
                if (linkedSkuCount > 0) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: palette.rosePillText.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: palette.rosePillText.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.warning_amber_rounded,
                          size: 18,
                          color: palette.rosePillText,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '$linkedSkuCount SKU(s) stored in "$binCode" will also be permanently deleted from Product Master & all modules.',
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
          ),
          actions: [
            TextButton(
              onPressed: isDeleting ? null : () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: palette.rosePillText,
                foregroundColor: Colors.white,
                elevation: 0,
                padding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              icon: isDeleting
                  ? const SizedBox(
                width: 15,
                height: 15,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
                  : const Icon(Icons.delete_forever_rounded, size: 17),
              label: Text(isDeleting ? 'Deleting...' : 'Delete Bin'),
              onPressed: isDeleting
                  ? null
                  : () async {
                setDialogState(() => isDeleting = true);
                await service.deleteBinFromWarehouse(
                  warehouse.id,
                  binCode,
                );
                if (!ctx.mounted) return;
                Navigator.pop(ctx, true);
              },
            ),
          ],
        ),
      ),
    );

    if (deleted == true) {
      if (context.mounted) {
        await ErpConfirmPopup.show(
          context,
          title: 'Rack Bin Deleted!',
          message:
          'Rack Bin "$binCode" has been removed from ${warehouse.name}.',
          isSuccess: true,
          details: {
            'Warehouse': warehouse.name,
            'Removed Bin': binCode,
            if (linkedSkuCount > 0) 'SKUs Removed': '$linkedSkuCount',
          },
        );
      }
      return true;
    }
    return false;
  }

  static void showAddBinDialog(
      BuildContext context,
      InventoryService service, {
        required WarehouseModel warehouse,
      }) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _AddBinDialog(
        service: service,
        warehouse: warehouse,
      ),
    );
  }

  @override
  State<WarehouseLocationsScreen> createState() =>
      _WarehouseLocationsScreenState();
}

class _WarehouseLocationsScreenState extends State<WarehouseLocationsScreen> {
  InventoryService get _service => widget.service;

  @override
  Widget build(BuildContext context) {
    final palette = _service.palette;
    final List<WarehouseModel> warehouses = _service.warehouses;

    return LayoutBuilder(
      builder: (context, constraints) {
        final bool isMobile = constraints.maxWidth < 600;

        return SingleChildScrollView(
          padding: EdgeInsets.all(isMobile ? 16 : 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // TOP TOOLBAR WITH "+ ADD WAREHOUSE" BUTTON
              BentoCard(
                palette: palette,
                padding: const EdgeInsets.all(16),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Warehouses & Storage Locations',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: palette.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${warehouses.length} Active Warehouses • Click any warehouse to open rack bins & stock',
                          style: TextStyle(
                            fontSize: 12,
                            color: palette.textSecondary,
                          ),
                        ),
                      ],
                    ),
                    ElevatedButton.icon(
                      onPressed: () =>
                          WarehouseLocationsScreen.showAddWarehouseModal(
                            context,
                            _service,
                          ),
                      icon: const Icon(Icons.add_business_rounded, size: 17),
                      label: const Text('Add Warehouse'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: InvPalette.primaryIndigo,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 11,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              if (warehouses.isEmpty)
                BentoCard(
                  palette: palette,
                  padding: const EdgeInsets.all(40),
                  child: Center(
                    child: Text(
                      'No warehouses found. Click "Add Warehouse" to create your first storage location.',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: palette.textSecondary,
                      ),
                    ),
                  ),
                )
              else
                LayoutBuilder(
                  builder: (context, box) {
                    int cols = 4;
                    if (box.maxWidth < 580) {
                      cols = 1;
                    } else if (box.maxWidth < 1100) {
                      cols = 2;
                    }
                    const double gap = 16.0;
                    final double cardW =
                        (box.maxWidth - (gap * (cols - 1))) / cols;

                    return Wrap(
                      spacing: gap,
                      runSpacing: gap,
                      children: warehouses.map((wh) {
                        final bool isSelected =
                            wh.id == _service.selectedWarehouseId;
                        final skusInWh = _service.products
                            .where((p) =>
                        p.warehouseId == wh.id ||
                            p.warehouseName.toLowerCase() ==
                                wh.name.toLowerCase())
                            .toList();
                        final double whValuation = skusInWh.fold(
                          0.0,
                              (sum, item) => sum + item.totalValuation,
                        );

                        return SizedBox(
                          width: cardW,
                          child: BentoCard(
                            palette: palette,
                            accentBorderColor:
                            isSelected ? InvPalette.primaryIndigo : null,
                            topStripeColor: isSelected
                                ? InvPalette.primaryIndigo
                                : InvPalette.accentTeal,
                            onTap: () {
                              _service.selectWarehouseForBins(wh.id);
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => WarehouseDetailScreen(
                                    service: _service,
                                    warehouse: wh,
                                  ),
                                ),
                              );
                            },
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                  MainAxisAlignment.spaceBetween,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 9,
                                        vertical: 3.5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: isSelected
                                            ? InvPalette.primaryIndigo
                                            : palette.cardElevated,
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        wh.warehouseCode,
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w800,
                                          color: isSelected
                                              ? Colors.white
                                              : palette.textSecondary,
                                        ),
                                      ),
                                    ),
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          InvFormatters.formatInrCompact(
                                            whValuation,
                                          ),
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w800,
                                            color: palette.emeraldPillText,
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Tooltip(
                                          message: 'Edit Warehouse',
                                          child: InkWell(
                                            borderRadius:
                                            BorderRadius.circular(6),
                                            onTap: () =>
                                                WarehouseLocationsScreen
                                                    .showEditWarehouseModal(
                                                  context,
                                                  _service,
                                                  wh,
                                                ),
                                            child: Container(
                                              padding: const EdgeInsets.all(5),
                                              decoration: BoxDecoration(
                                                color: InvPalette.primaryIndigo
                                                    .withValues(alpha: 0.10),
                                                borderRadius:
                                                BorderRadius.circular(6),
                                              ),
                                              child: const Icon(
                                                Icons.edit_outlined,
                                                size: 16,
                                                color: InvPalette.primaryIndigo,
                                              ),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 5),
                                        Tooltip(
                                          message: 'Delete Warehouse',
                                          child: InkWell(
                                            borderRadius:
                                            BorderRadius.circular(6),
                                            onTap: () =>
                                                WarehouseLocationsScreen
                                                    .showDeleteWarehouseDialog(
                                                  context,
                                                  _service,
                                                  wh,
                                                  linkedSkuCount: skusInWh.length,
                                                ),
                                            child: Container(
                                              padding: const EdgeInsets.all(5),
                                              decoration: BoxDecoration(
                                                color: palette.rosePillText
                                                    .withValues(alpha: 0.10),
                                                borderRadius:
                                                BorderRadius.circular(6),
                                              ),
                                              child: Icon(
                                                Icons.delete_outline_rounded,
                                                size: 16,
                                                color: palette.rosePillText,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  wh.name,
                                  style: TextStyle(
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w800,
                                    color: palette.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${wh.type} • Lead: ${wh.managerName}',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: palette.textSecondary,
                                  ),
                                ),
                                const SizedBox(height: 14),
                                Row(
                                  mainAxisAlignment:
                                  MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      '${wh.bins.length} Active Rack Bins • ${skusInWh.length} SKUs',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                        color: palette.textMuted,
                                      ),
                                    ),
                                    Icon(
                                      Icons.arrow_forward_rounded,
                                      size: 16,
                                      color: isSelected
                                          ? InvPalette.primaryIndigo
                                          : palette.textMuted,
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    );
                  },
                ),
            ],
          ),
        );
      },
    );
  }
}

// ============================================================================
// REDESIGNED WAREHOUSE DETAIL SCREEN (MASTER-DETAIL ERP LAYOUT)
// ============================================================================
class WarehouseDetailScreen extends StatefulWidget {
  final InventoryService service;
  final WarehouseModel warehouse;

  const WarehouseDetailScreen({
    super.key,
    required this.service,
    required this.warehouse,
  });

  @override
  State<WarehouseDetailScreen> createState() => _WarehouseDetailScreenState();
}

class _WarehouseDetailScreenState extends State<WarehouseDetailScreen> {
  String? _selectedBinCode;
  String _healthFilter = 'All';
  int _currentPage = 0;
  int _rowsPerPage = 10;
  bool _isMobileBinsExpanded = false;

  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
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

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.service,
      builder: (context, _) {
        final palette = widget.service.palette;

        // Live warehouse instance so edits/additions/deletions reflect instantly
        final WarehouseModel warehouse = widget.service.warehouses.firstWhere(
              (w) => w.id == widget.warehouse.id,
          orElse: () => widget.warehouse,
        );

        // All products in this warehouse
        final List<ProductModel> allWhProducts =
        widget.service.products.where((p) {
          return p.warehouseId == warehouse.id ||
              p.warehouseName.toLowerCase() == warehouse.name.toLowerCase();
        }).toList();

        // Filter 1: Selected Rack Bin
        final List<ProductModel> binFilteredProducts = _selectedBinCode == null
            ? allWhProducts
            : allWhProducts
            .where((p) => InventoryService.matchesBinGroup(
            p.binCode, _selectedBinCode!))
            .toList();

        // Filter 2: Health & Search inside selected bin
        final String query = _searchCtrl.text.trim().toLowerCase();
        final List<ProductModel> filteredProducts =
        binFilteredProducts.where((p) {
          if (_healthFilter == 'In Stock' && p.health != StockHealth.inStock) {
            return false;
          }
          if (_healthFilter == 'Low Stock' &&
              p.health != StockHealth.lowStock) {
            return false;
          }
          if (_healthFilter == 'Out of Stock' &&
              p.health != StockHealth.outOfStock) {
            return false;
          }
          if (query.isNotEmpty) {
            return p.skuCode.toLowerCase().contains(query) ||
                p.productName.toLowerCase().contains(query) ||
                p.category.toLowerCase().contains(query) ||
                p.subCategory.toLowerCase().contains(query) ||
                p.binCode.toLowerCase().contains(query);
          }
          return true;
        }).toList();

        final int totalQty = binFilteredProducts.fold(
          0,
              (sum, item) => sum + item.currentStock,
        );
        final double totalValuation = binFilteredProducts.fold(
          0.0,
              (sum, item) => sum + item.totalValuation,
        );
        final int lowOrOutCount = binFilteredProducts
            .where((p) => p.health != StockHealth.inStock)
            .length;

        // Safe pagination
        final int totalItems = filteredProducts.length;
        final int totalPages =
        totalItems == 0 ? 1 : (totalItems / _rowsPerPage).ceil();
        final int safePage = _currentPage.clamp(0, totalPages - 1);
        final int startIndex = safePage * _rowsPerPage;
        final int endIndex = (startIndex + _rowsPerPage).clamp(0, totalItems);
        final List<ProductModel> paginatedProducts = totalItems == 0
            ? []
            : filteredProducts.sublist(startIndex, endIndex);

        return Scaffold(
          backgroundColor: widget.service.isDarkMode
              ? palette.cardBg
              : const Color(0xFFF4F6F9),
          appBar: AppBar(
            backgroundColor: palette.cardBg,
            elevation: 0,
            surfaceTintColor: Colors.transparent,
            leading: IconButton(
              icon: Icon(Icons.arrow_back_rounded, color: palette.textPrimary),
              onPressed: () => Navigator.pop(context),
            ),
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: InvPalette.primaryIndigo,
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Text(
                    warehouse.warehouseCode,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        warehouse.name,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: palette.textPrimary,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        '${warehouse.type} • Lead: ${warehouse.managerName}',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: palette.textSecondary,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: OutlinedButton.icon(
                  onPressed: () =>
                      WarehouseLocationsScreen.showEditWarehouseModal(
                        context,
                        widget.service,
                        warehouse,
                      ),
                  icon: const Icon(
                    Icons.edit_outlined,
                    size: 16,
                    color: InvPalette.primaryIndigo,
                  ),
                  label: const Text(
                    'Edit',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: InvPalette.primaryIndigo,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(
                      color: InvPalette.primaryIndigo.withValues(alpha: 0.4),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 14),
                child: OutlinedButton.icon(
                  onPressed: () async {
                    final deleted = await WarehouseLocationsScreen
                        .showDeleteWarehouseDialog(
                      context,
                      widget.service,
                      warehouse,
                      linkedSkuCount: allWhProducts.length,
                    );
                    if (deleted && context.mounted) {
                      Navigator.pop(context);
                    }
                  },
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    size: 16,
                    color: palette.rosePillText,
                  ),
                  label: Text(
                    'Delete',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: palette.rosePillText,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(
                      color: palette.rosePillText.withValues(alpha: 0.4),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
              ),
            ],
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(1),
              child: Container(height: 1, color: palette.border),
            ),
          ),
          body: LayoutBuilder(
            builder: (context, constraints) {
              final bool isDesktop = constraints.maxWidth >= 980;
              final bool isMobile = constraints.maxWidth < 640;

              return SingleChildScrollView(
                padding: EdgeInsets.all(isMobile ? 16 : 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 1. TOP 4-CARD KPI SUMMARY STRIP
                    _buildKpiStrip(
                      palette: palette,
                      warehouse: warehouse,
                      activeScopeLabel: _selectedBinCode == null
                          ? 'All Warehouse Bins'
                          : 'Bin $_selectedBinCode',
                      skuCount: binFilteredProducts.length,
                      totalWhSkus: allWhProducts.length,
                      totalQty: totalQty,
                      totalValuation: totalValuation,
                      lowOrOutCount: lowOrOutCount,
                    ),
                    const SizedBox(height: 18),

                    // 2. MASTER-DETAIL WORKSPACE (DESKTOP) vs STACKED (MOBILE)
                    if (isDesktop)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: 315,
                            child: _buildDesktopBinsSidebar(
                              context: context,
                              palette: palette,
                              warehouse: warehouse,
                              allWhProducts: allWhProducts,
                            ),
                          ),
                          const SizedBox(width: 18),
                          Expanded(
                            child: _buildProductsPanel(
                              palette: palette,
                              warehouse: warehouse,
                              isDesktopTable: true,
                              paginatedProducts: paginatedProducts,
                              safePage: safePage,
                              totalPages: totalPages,
                              startIndex: startIndex,
                              endIndex: endIndex,
                              totalItems: totalItems,
                            ),
                          ),
                        ],
                      )
                    else ...[
                      _buildMobileBinsCard(
                        context: context,
                        palette: palette,
                        warehouse: warehouse,
                        allWhProducts: allWhProducts,
                      ),
                      const SizedBox(height: 16),
                      _buildProductsPanel(
                        palette: palette,
                        warehouse: warehouse,
                        isDesktopTable: false,
                        paginatedProducts: paginatedProducts,
                        safePage: safePage,
                        totalPages: totalPages,
                        startIndex: startIndex,
                        endIndex: endIndex,
                        totalItems: totalItems,
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }

  // ===========================================================================
  // 1. TOP 4-CARD KPI STRIP
  // ===========================================================================
  Widget _buildKpiStrip({
    required InvPalette palette,
    required WarehouseModel warehouse,
    required String activeScopeLabel,
    required int skuCount,
    required int totalWhSkus,
    required int totalQty,
    required double totalValuation,
    required int lowOrOutCount,
  }) {
    final cards = [
      (
      title: 'Configured Rack Bins',
      value: '${warehouse.bins.length} Bins',
      subtitle: 'Active scope: $activeScopeLabel',
      icon: Icons.grid_view_rounded,
      color: InvPalette.primaryIndigo,
      bg: InvPalette.primaryIndigoSoft,
      ),
      (
      title: 'Products in View',
      value: '$skuCount SKUs',
      subtitle: _selectedBinCode == null
          ? 'Across entire ${warehouse.name}'
          : 'Out of $totalWhSkus warehouse SKUs',
      icon: Icons.inventory_2_outlined,
      color: InvPalette.accentTeal,
      bg: InvPalette.accentTeal.withValues(alpha: 0.12),
      ),
      (
      title: 'Available Units',
      value: '$totalQty Units',
      subtitle: lowOrOutCount > 0
          ? '$lowOrOutCount SKU(s) low or out of stock'
          : 'All SKUs healthy in stock',
      icon: Icons.layers_outlined,
      color: lowOrOutCount > 0
          ? palette.amberPillText
          : palette.emeraldPillText,
      bg: lowOrOutCount > 0 ? palette.amberPillBg : palette.emeraldPillBg,
      ),
      (
      title: 'Stock Valuation',
      value: InvFormatters.formatInrFull(totalValuation),
      subtitle: _selectedBinCode == null
          ? 'Total warehouse asset value'
          : 'Valuation inside $_selectedBinCode',
      icon: Icons.account_balance_wallet_outlined,
      color: palette.emeraldPillText,
      bg: palette.emeraldPillBg,
      ),
    ];

    return LayoutBuilder(
      builder: (context, box) {
        final int cols =
        box.maxWidth < 560 ? 1 : (box.maxWidth < 1040 ? 2 : 4);
        const double gap = 14.0;
        final double cardW = (box.maxWidth - (gap * (cols - 1))) / cols;

        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: cards.map((c) {
            return SizedBox(
              width: cardW,
              child: BentoCard(
                palette: palette,
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: c.bg,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(c.icon, color: c.color, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            c.title,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: palette.textSecondary,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            c.value,
                            style: TextStyle(
                              fontSize: 16.5,
                              fontWeight: FontWeight.w800,
                              color: palette.textPrimary,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            c.subtitle,
                            style: TextStyle(
                              fontSize: 11,
                              color: palette.textMuted,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }

  // ===========================================================================
  // 2A. DESKTOP LEFT SIDEBAR: RACK BINS DIRECTORY
  // ===========================================================================
  Widget _buildDesktopBinsSidebar({
    required BuildContext context,
    required InvPalette palette,
    required WarehouseModel warehouse,
    required List<ProductModel> allWhProducts,
  }) {
    final bool isAllSelected = _selectedBinCode == null;

    return BentoCard(
      palette: palette,
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 12, 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Rack Bins (${warehouse.bins.length})',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                          color: palette.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Select a bin to inspect stock',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: palette.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                ElevatedButton.icon(
                  onPressed: () => WarehouseLocationsScreen.showAddBinDialog(
                    context,
                    widget.service,
                    warehouse: warehouse,
                  ),
                  icon: const Icon(Icons.add_rounded, size: 15),
                  label: const Text(
                    'Add',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: InvPalette.primaryIndigo,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 8,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: palette.border),

          Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              children: [
                // ALL BINS ROW
                _buildSidebarBinTile(
                  palette: palette,
                  label: 'All Bins',
                  subtitle: 'Complete warehouse stock',
                  skuCount: allWhProducts.length,
                  isSelected: isAllSelected,
                  icon: Icons.warehouse_outlined,
                  onTap: () => setState(() {
                    _selectedBinCode = null;
                    _currentPage = 0;
                  }),
                ),
                const SizedBox(height: 6),

                if (warehouse.bins.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 20,
                    ),
                    child: Text(
                      'No rack bins configured yet. Click "+ Add" above.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        color: palette.textSecondary,
                      ),
                    ),
                  )
                else
                  ...warehouse.bins.map((bin) {
                    final String binLabel = InventoryService.normalizeBinGroup(
                      bin.fullBinCode,
                    );
                    final bool isSelected = _selectedBinCode != null &&
                        InventoryService.matchesBinGroup(
                          binLabel,
                          _selectedBinCode!,
                        );
                    final binProds = allWhProducts
                        .where((p) => InventoryService.matchesBinGroup(
                      p.binCode,
                      binLabel,
                    ))
                        .toList();
                    final int binUnits = binProds.fold(
                      0,
                          (sum, item) => sum + item.currentStock,
                    );

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 5),
                      child: _buildSidebarBinTile(
                        palette: palette,
                        label: binLabel,
                        subtitle: '$binUnits units stored',
                        skuCount: binProds.length,
                        isSelected: isSelected,
                        icon: Icons.grid_view_rounded,
                        onTap: () => setState(() {
                          _selectedBinCode = isSelected ? null : binLabel;
                          _currentPage = 0;
                        }),
                        onEdit: () async {
                          final renamedTo = await WarehouseLocationsScreen
                              .showEditBinDialog(
                            context,
                            widget.service,
                            warehouse: warehouse,
                            currentBinCode: binLabel,
                            linkedSkuCount: binProds.length,
                          );
                          if (renamedTo != null &&
                              _selectedBinCode != null &&
                              InventoryService.matchesBinGroup(
                                binLabel,
                                _selectedBinCode!,
                              )) {
                            setState(() {
                              _selectedBinCode = renamedTo;
                              _currentPage = 0;
                            });
                          }
                        },
                        onDelete: () async {
                          final deleted = await WarehouseLocationsScreen
                              .showDeleteBinDialog(
                            context,
                            widget.service,
                            warehouse: warehouse,
                            binCode: binLabel,
                            linkedSkuCount: binProds.length,
                          );
                          if (deleted &&
                              _selectedBinCode != null &&
                              InventoryService.matchesBinGroup(
                                binLabel,
                                _selectedBinCode!,
                              )) {
                            setState(() {
                              _selectedBinCode = null;
                              _currentPage = 0;
                            });
                          }
                        },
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

  Widget _buildSidebarBinTile({
    required InvPalette palette,
    required String label,
    required String subtitle,
    required int skuCount,
    required bool isSelected,
    required IconData icon,
    required VoidCallback onTap,
    VoidCallback? onEdit,
    VoidCallback? onDelete,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
          decoration: BoxDecoration(
            color: isSelected
                ? InvPalette.primaryIndigo
                : palette.cardElevated.withValues(alpha: 0.65),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isSelected ? InvPalette.primaryIndigo : palette.border,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: isSelected
                      ? Colors.white.withValues(alpha: 0.18)
                      : InvPalette.primaryIndigoSoft,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  icon,
                  size: 16,
                  color: isSelected ? Colors.white : InvPalette.primaryIndigo,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: isSelected ? Colors.white : palette.textPrimary,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 11,
                        color: isSelected
                            ? Colors.white.withValues(alpha: 0.80)
                            : palette.textSecondary,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Container(
                constraints: const BoxConstraints(minWidth: 32),
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: isSelected
                      ? Colors.white.withValues(alpha: 0.22)
                      : palette.cardBg,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: isSelected
                        ? Colors.white.withValues(alpha: 0.25)
                        : palette.border,
                  ),
                ),
                child: Text(
                  '$skuCount',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: isSelected ? Colors.white : palette.textPrimary,
                  ),
                ),
              ),
              if (onEdit != null) ...[
                const SizedBox(width: 4),
                Tooltip(
                  message: 'Edit Rack Bin',
                  child: InkWell(
                    borderRadius: BorderRadius.circular(6),
                    onTap: onEdit,
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Icon(
                        Icons.edit_outlined,
                        size: 16,
                        color: isSelected
                            ? Colors.white.withValues(alpha: 0.90)
                            : InvPalette.primaryIndigo,
                      ),
                    ),
                  ),
                ),
              ],
              if (onDelete != null) ...[
                const SizedBox(width: 2),
                Tooltip(
                  message: 'Delete Rack Bin',
                  child: InkWell(
                    borderRadius: BorderRadius.circular(6),
                    onTap: onDelete,
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Icon(
                        Icons.delete_outline_rounded,
                        size: 16,
                        color: isSelected
                            ? Colors.white.withValues(alpha: 0.90)
                            : palette.rosePillText,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  // ===========================================================================
  // 2B. RIGHT MAIN PANEL: FULL-WIDTH PRODUCTS TABLE + SEARCH + PAGINATION
  // ===========================================================================
  Widget _buildProductsPanel({
    required InvPalette palette,
    required WarehouseModel warehouse,
    required bool isDesktopTable,
    required List<ProductModel> paginatedProducts,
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
          // PANEL HEADER + SEARCH + COMPACT SEGMENTED HEALTH FILTER
          Padding(
            padding: const EdgeInsets.all(16),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 14,
              runSpacing: 12,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _selectedBinCode == null
                              ? 'All Products in ${warehouse.name}'
                              : 'Rack Bin $_selectedBinCode',
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                            color: palette.textPrimary,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2.5,
                          ),
                          decoration: BoxDecoration(
                            color: InvPalette.primaryIndigoSoft,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            '$totalItems SKUs',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: InvPalette.primaryIndigo,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'SKU details, exact bin/box location, stock balance & valuation',
                      style: TextStyle(
                        fontSize: 12,
                        color: palette.textSecondary,
                      ),
                    ),
                  ],
                ),

                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    // Quick Search inside Bin
                    SizedBox(
                      width: 230,
                      height: 36,
                      child: TextField(
                        controller: _searchCtrl,
                        onChanged: (_) => setState(() => _currentPage = 0),
                        style: TextStyle(
                          fontSize: 12.5,
                          color: palette.textPrimary,
                        ),
                        decoration: InputDecoration(
                          hintText: 'Search SKU, item, box...',
                          hintStyle: TextStyle(
                            fontSize: 12.5,
                            color: palette.textMuted,
                          ),
                          prefixIcon: Icon(
                            Icons.search_rounded,
                            size: 17,
                            color: palette.textSecondary,
                          ),
                          suffixIcon: _searchCtrl.text.isNotEmpty
                              ? IconButton(
                            icon: Icon(
                              Icons.close_rounded,
                              size: 16,
                              color: palette.textSecondary,
                            ),
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() => _currentPage = 0);
                            },
                          )
                              : null,
                          filled: true,
                          fillColor: palette.cardElevated,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 0,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: BorderSide(color: palette.border),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: BorderSide(color: palette.border),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: const BorderSide(
                              color: InvPalette.primaryIndigo,
                              width: 1.4,
                            ),
                          ),
                        ),
                      ),
                    ),

                    // Compact Segmented Health Filter
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Container(
                        height: 36,
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          color: palette.cardElevated,
                          borderRadius: BorderRadius.circular(9),
                          border: Border.all(color: palette.border),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            'All',
                            'In Stock',
                            'Low Stock',
                            'Out of Stock',
                          ].map((status) {
                            final bool active = _healthFilter == status;
                            return InkWell(
                              borderRadius: BorderRadius.circular(6),
                              onTap: () => setState(() {
                                _healthFilter = status;
                                _currentPage = 0;
                              }),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 160),
                                curve: Curves.easeOutCubic,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 11,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: active
                                      ? InvPalette.primaryIndigo
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  status,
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
                          }).toList(),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          Divider(height: 1, color: palette.border),

          // EMPTY STATE OR TABLE / CARDS
          if (paginatedProducts.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 20),
              child: Column(
                children: [
                  Icon(
                    Icons.inventory_2_outlined,
                    size: 40,
                    color: palette.textMuted,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    _searchCtrl.text.trim().isNotEmpty || _healthFilter != 'All'
                        ? 'No products match the current search or filter.'
                        : (_selectedBinCode == null
                        ? 'No products stored in ${warehouse.name} yet.'
                        : 'No products stored in Rack Bin $_selectedBinCode yet.'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: palette.textSecondary,
                    ),
                  ),
                ],
              ),
            )
          else if (isDesktopTable)
            LayoutBuilder(
              builder: (context, tableBox) => SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minWidth: max(780.0, tableBox.maxWidth),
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
                      DataColumn(label: Text('PRODUCT & CATEGORY')),
                      DataColumn(label: Text('EXACT BIN / BOX')),
                      DataColumn(label: Text('AVAILABLE QTY')),
                      DataColumn(label: Text('VALUATION')),
                      DataColumn(label: Text('STATUS')),
                    ],
                    rows: paginatedProducts.map((item) {
                      return DataRow(
                        cells: [
                          DataCell(
                            Text(
                              item.skuCode,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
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
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: palette.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${item.category}${item.subCategory.isNotEmpty ? ' • ${item.subCategory}' : ''}',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: palette.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          DataCell(
                            BinLocationTag(
                              warehouseName: 'BIN',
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
                                  '${item.currentStock} ${item.uom}',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w800,
                                    color: palette.textPrimary,
                                  ),
                                ),
                                Text(
                                  'Min: ${item.minReorderLevel} ${item.uom}',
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
                                  InvFormatters.formatInrFull(
                                    item.totalValuation,
                                  ),
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                    color: palette.textPrimary,
                                  ),
                                ),
                                Text(
                                  '₹${item.purchasePrice.toStringAsFixed(0)} / ${item.uom}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: palette.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          DataCell(
                            GlowingStatusBadge.fromHealth(item.health, palette),
                          ),
                        ],
                      );
                    }).toList(),
                  ),
                ),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: paginatedProducts
                    .map((item) => _buildMobileProductItemCard(
                  palette: palette,
                  item: item,
                ))
                    .toList(),
              ),
            ),

          if (totalItems > 0) ...[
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
        ],
      ),
    );
  }

  // ===========================================================================
  // COMPACT PAGINATION BAR (MATCHING PRODUCT MASTER & STOCK LEDGER)
  // ===========================================================================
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

  // ===========================================================================
  // MOBILE / TABLET BINS SELECTOR CARD
  // ===========================================================================
  Widget _buildMobileBinsCard({
    required BuildContext context,
    required InvPalette palette,
    required WarehouseModel warehouse,
    required List<ProductModel> allWhProducts,
  }) {
    final bool isAllSelected = _selectedBinCode == null;
    final int selectedBinCount = _selectedBinCode == null
        ? allWhProducts.length
        : allWhProducts
        .where((p) =>
        InventoryService.matchesBinGroup(p.binCode, _selectedBinCode!))
        .length;

    return BentoCard(
      palette: palette,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Rack Bins (${warehouse.bins.length})',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: palette.textPrimary,
                ),
              ),
              ElevatedButton.icon(
                onPressed: () => WarehouseLocationsScreen.showAddBinDialog(
                  context,
                  widget.service,
                  warehouse: warehouse,
                ),
                icon: const Icon(Icons.add_rounded, size: 15),
                label: const Text(
                  'Add Bin',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: InvPalette.primaryIndigo,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 7,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () =>
                setState(() => _isMobileBinsExpanded = !_isMobileBinsExpanded),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: palette.cardElevated,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: palette.border),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.grid_view_rounded,
                        size: 16,
                        color: InvPalette.primaryIndigo,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        isAllSelected
                            ? 'All Bins ($selectedBinCount SKUs)'
                            : '$_selectedBinCode ($selectedBinCount SKUs)',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: palette.textPrimary,
                        ),
                      ),
                    ],
                  ),
                  Icon(
                    _isMobileBinsExpanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    size: 20,
                    color: palette.textSecondary,
                  ),
                ],
              ),
            ),
          ),
          if (_isMobileBinsExpanded) ...[
            const SizedBox(height: 8),
            _buildSidebarBinTile(
              palette: palette,
              label: 'All Bins',
              subtitle: 'Complete warehouse stock',
              skuCount: allWhProducts.length,
              isSelected: isAllSelected,
              icon: Icons.warehouse_outlined,
              onTap: () => setState(() {
                _selectedBinCode = null;
                _currentPage = 0;
                _isMobileBinsExpanded = false;
              }),
            ),
            const SizedBox(height: 6),
            ...warehouse.bins.map((bin) {
              final String binLabel = InventoryService.normalizeBinGroup(
                bin.fullBinCode,
              );
              final bool isSelected = _selectedBinCode != null &&
                  InventoryService.matchesBinGroup(
                    binLabel,
                    _selectedBinCode!,
                  );
              final binProds = allWhProducts
                  .where((p) => InventoryService.matchesBinGroup(
                p.binCode,
                binLabel,
              ))
                  .toList();
              final int binUnits = binProds.fold(
                0,
                    (sum, item) => sum + item.currentStock,
              );

              return Padding(
                padding: const EdgeInsets.only(bottom: 5),
                child: _buildSidebarBinTile(
                  palette: palette,
                  label: binLabel,
                  subtitle: '$binUnits units stored',
                  skuCount: binProds.length,
                  isSelected: isSelected,
                  icon: Icons.grid_view_rounded,
                  onTap: () => setState(() {
                    _selectedBinCode = binLabel;
                    _currentPage = 0;
                    _isMobileBinsExpanded = false;
                  }),
                  onEdit: () async {
                    final renamedTo =
                    await WarehouseLocationsScreen.showEditBinDialog(
                      context,
                      widget.service,
                      warehouse: warehouse,
                      currentBinCode: binLabel,
                      linkedSkuCount: binProds.length,
                    );
                    if (renamedTo != null &&
                        _selectedBinCode != null &&
                        InventoryService.matchesBinGroup(
                          binLabel,
                          _selectedBinCode!,
                        )) {
                      setState(() {
                        _selectedBinCode = renamedTo;
                        _currentPage = 0;
                      });
                    }
                  },
                  onDelete: () async {
                    final deleted =
                    await WarehouseLocationsScreen.showDeleteBinDialog(
                      context,
                      widget.service,
                      warehouse: warehouse,
                      binCode: binLabel,
                      linkedSkuCount: binProds.length,
                    );
                    if (deleted &&
                        _selectedBinCode != null &&
                        InventoryService.matchesBinGroup(
                          binLabel,
                          _selectedBinCode!,
                        )) {
                      setState(() {
                        _selectedBinCode = null;
                        _currentPage = 0;
                      });
                    }
                  },
                ),
              );
            }),
          ],
        ],
      ),
    );
  }

  Widget _buildMobileProductItemCard({
    required InvPalette palette,
    required ProductModel item,
  }) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.cardElevated,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                item.skuCode,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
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
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: palette.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          BinLocationTag(
            warehouseName: 'BIN',
            binCode: item.binCode,
            palette: palette,
          ),
          Divider(height: 18, color: palette.border),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Qty: ${item.currentStock} ${item.uom}',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: palette.textPrimary,
                ),
              ),
              Text(
                'Val: ${InvFormatters.formatInrFull(item.totalValuation)}',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: palette.emeraldPillText,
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
// ADD RACK BIN MODAL DIALOG
// ============================================================================
class _AddBinDialog extends StatefulWidget {
  final InventoryService service;
  final WarehouseModel warehouse;

  const _AddBinDialog({
    required this.service,
    required this.warehouse,
  });

  @override
  State<_AddBinDialog> createState() => _AddBinDialogState();
}

class _AddBinDialogState extends State<_AddBinDialog> {
  final _formKey = GlobalKey<FormState>();
  final _binCtrl = TextEditingController();
  bool _isSaving = false;

  @override
  void dispose() {
    _binCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = widget.service.palette;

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
                    color: InvPalette.primaryIndigoSoft,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.add_box_outlined,
                    color: InvPalette.primaryIndigo,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Add Rack Bin (${widget.warehouse.name})',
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
            onPressed: _isSaving ? null : () => Navigator.pop(context),
            icon: Icon(Icons.close_rounded, color: palette.textSecondary),
          ),
        ],
      ),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _formKey,
          child: TextFormField(
            controller: _binCtrl,
            autofocus: true,
            style: TextStyle(fontSize: 13.5, color: palette.textPrimary),
            validator: (val) => (val == null || val.trim().isEmpty)
                ? 'Please enter bin code'
                : null,
            decoration: InputDecoration(
              labelText: 'Bin Code(s) *',
              hintText: 'e.g. L1-S6  or  L1-S6, L1-S7',
              helperText:
              'Comma separated dal kar multiple bins add kar sakte ho',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 12,
              ),
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: InvPalette.primaryIndigo,
            foregroundColor: Colors.white,
            elevation: 0,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          icon: _isSaving
              ? const SizedBox(
            width: 15,
            height: 15,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: Colors.white,
            ),
          )
              : const Icon(Icons.add_rounded, size: 17),
          label: Text(_isSaving ? 'Adding...' : 'Add Bin'),
          onPressed: _isSaving
              ? null
              : () async {
            if (!_formKey.currentState!.validate()) return;
            setState(() => _isSaving = true);

            final enteredBins = _binCtrl.text.trim();
            final res = await widget.service.addBinsToWarehouse(
              widget.warehouse.id,
              enteredBins,
            );

            if (!context.mounted) return;
            if (res.success) {
              await ErpConfirmPopup.popAndShow(
                context,
                title: 'Rack Bin Added!',
                message: res.message,
                isSuccess: true,
                details: {
                  'Warehouse': widget.warehouse.name,
                  'Added Bin(s)': enteredBins,
                },
              );
            } else {
              setState(() => _isSaving = false);
              await ErpConfirmPopup.show(
                context,
                title: 'Could Not Add Bin',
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

// ============================================================================
// EDIT RACK BIN MODAL DIALOG
// ============================================================================
class _EditBinDialog extends StatefulWidget {
  final InventoryService service;
  final WarehouseModel warehouse;
  final String currentBinCode;
  final int linkedSkuCount;

  const _EditBinDialog({
    required this.service,
    required this.warehouse,
    required this.currentBinCode,
    required this.linkedSkuCount,
  });

  @override
  State<_EditBinDialog> createState() => _EditBinDialogState();
}

class _EditBinDialogState extends State<_EditBinDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _binCtrl;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _binCtrl = TextEditingController(text: widget.currentBinCode);
  }

  @override
  void dispose() {
    _binCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = widget.service.palette;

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
                    color: InvPalette.primaryIndigoSoft,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.edit_outlined,
                    color: InvPalette.primaryIndigo,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Edit Rack Bin (${widget.warehouse.name})',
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
            onPressed: _isSaving ? null : () => Navigator.pop(context),
            icon: Icon(Icons.close_rounded, color: palette.textSecondary),
          ),
        ],
      ),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextFormField(
                controller: _binCtrl,
                autofocus: true,
                style: TextStyle(fontSize: 13.5, color: palette.textPrimary),
                validator: (val) => (val == null || val.trim().isEmpty)
                    ? 'Please enter new bin code'
                    : null,
                decoration: InputDecoration(
                  labelText: 'Rack Bin Code *',
                  hintText: 'e.g. L1-S5 or Z1-R01-B02',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 12,
                  ),
                ),
              ),
              if (widget.linkedSkuCount > 0) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: InvPalette.primaryIndigoSoft,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.info_outline_rounded,
                        size: 17,
                        color: InvPalette.primaryIndigo,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${widget.linkedSkuCount} SKU(s) & ledger records linked to "${widget.currentBinCode}" will automatically update to the new bin name.',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: InvPalette.primaryIndigo,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: InvPalette.primaryIndigo,
            foregroundColor: Colors.white,
            elevation: 0,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          icon: _isSaving
              ? const SizedBox(
            width: 15,
            height: 15,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: Colors.white,
            ),
          )
              : const Icon(Icons.check_rounded, size: 17),
          label: Text(_isSaving ? 'Saving...' : 'Save Bin'),
          onPressed: _isSaving
              ? null
              : () async {
            if (!_formKey.currentState!.validate()) return;
            setState(() => _isSaving = true);

            final res = await widget.service.renameBinInWarehouse(
              warehouseId: widget.warehouse.id,
              oldBinCode: widget.currentBinCode,
              newBinCode: _binCtrl.text.trim(),
            );

            if (!context.mounted) return;
            if (res.success) {
              final rootNav = Navigator.of(context, rootNavigator: true);
              Navigator.pop(context, res.updatedBinLabel);
              await Future<void>.delayed(
                const Duration(milliseconds: 80),
              );
              if (!rootNav.mounted) return;
              await ErpConfirmPopup.show(
                rootNav.context,
                title: 'Rack Bin Updated!',
                message: res.message,
                isSuccess: true,
                details: {
                  'Warehouse': widget.warehouse.name,
                  'Previous Bin': widget.currentBinCode,
                  'New Bin': res.updatedBinLabel ?? _binCtrl.text.trim(),
                },
              );
            } else {
              setState(() => _isSaving = false);
              await ErpConfirmPopup.show(
                context,
                title: 'Update Failed',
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

// ============================================================================
// EDIT WAREHOUSE MODAL DIALOG
// ============================================================================
class _EditWarehouseDialog extends StatefulWidget {
  final InventoryService service;
  final WarehouseModel warehouse;

  const _EditWarehouseDialog({
    required this.service,
    required this.warehouse,
  });

  @override
  State<_EditWarehouseDialog> createState() => _EditWarehouseDialogState();
}

class _EditWarehouseDialogState extends State<_EditWarehouseDialog> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _codeCtrl;
  late final TextEditingController _nameCtrl;
  late final TextEditingController _typeCtrl;
  late final TextEditingController _managerCtrl;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _codeCtrl = TextEditingController(text: widget.warehouse.warehouseCode);
    _nameCtrl = TextEditingController(text: widget.warehouse.name);
    _typeCtrl = TextEditingController(text: widget.warehouse.type);
    _managerCtrl = TextEditingController(text: widget.warehouse.managerName);
  }

  @override
  void dispose() {
    _codeCtrl.dispose();
    _nameCtrl.dispose();
    _typeCtrl.dispose();
    _managerCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = widget.service.palette;

    return AlertDialog(
      backgroundColor: palette.cardBg,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: InvPalette.primaryIndigo.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.edit_outlined,
                  color: InvPalette.primaryIndigo,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                'Edit Warehouse',
                style: TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w800,
                  color: palette.textPrimary,
                ),
              ),
            ],
          ),
          IconButton(
            onPressed: _isSaving ? null : () => Navigator.pop(context),
            icon: Icon(Icons.close_rounded, color: palette.textSecondary),
          ),
        ],
      ),
      content: SizedBox(
        width: 520,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _buildField(
                        palette: palette,
                        controller: _codeCtrl,
                        label: 'Warehouse Code *',
                        hint: 'e.g. LPHC-01',
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: _buildField(
                        palette: palette,
                        controller: _nameCtrl,
                        label: 'Warehouse Name *',
                        hint: 'e.g. LPHC Main Store',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _buildField(
                        palette: palette,
                        controller: _typeCtrl,
                        label: 'Storage Type / Purpose *',
                        hint: 'e.g. Electronic Components',
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _buildField(
                        palette: palette,
                        controller: _managerCtrl,
                        label: 'Warehouse Lead / Manager *',
                        hint: 'e.g. Store Supervisor',
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: InvPalette.primaryIndigo,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
          ),
          icon: _isSaving
              ? const SizedBox(
            width: 15,
            height: 15,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: Colors.white,
            ),
          )
              : const Icon(Icons.check_circle_outline_rounded, size: 17),
          label: Text(_isSaving ? 'Saving...' : 'Save Changes'),
          onPressed: _isSaving
              ? null
              : () async {
            if (!_formKey.currentState!.validate()) return;
            setState(() => _isSaving = true);

            final code = _codeCtrl.text.trim();
            final name = _nameCtrl.text.trim();
            final type = _typeCtrl.text.trim();
            final manager = _managerCtrl.text.trim();

            final res = await widget.service.updateWarehouse(
              warehouseId: widget.warehouse.id,
              warehouseCode: code,
              name: name,
              type: type,
              managerName: manager,
            );

            if (!context.mounted) return;
            if (res.success) {
              await ErpConfirmPopup.popAndShow(
                context,
                title: 'Warehouse Updated!',
                message: res.message,
                isSuccess: true,
                details: {
                  'Warehouse Code': code,
                  'Warehouse Name': name,
                  'Type': type,
                  'Lead': manager,
                },
              );
            } else {
              setState(() => _isSaving = false);
              await ErpConfirmPopup.show(
                context,
                title: 'Update Failed',
                message: res.message,
                isSuccess: false,
              );
            }
          },
        ),
      ],
    );
  }

  Widget _buildField({
    required InvPalette palette,
    required TextEditingController controller,
    required String label,
    required String hint,
  }) {
    return TextFormField(
      controller: controller,
      style: TextStyle(fontSize: 13, color: palette.textPrimary),
      validator: (val) =>
      (val == null || val.trim().isEmpty) ? 'Required' : null,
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

// ============================================================================
// ADD NEW WAREHOUSE MODAL DIALOG
// ============================================================================
class _AddWarehouseDialog extends StatefulWidget {
  final InventoryService service;

  const _AddWarehouseDialog({required this.service});

  @override
  State<_AddWarehouseDialog> createState() => _AddWarehouseDialogState();
}

class _AddWarehouseDialogState extends State<_AddWarehouseDialog> {
  final _formKey = GlobalKey<FormState>();

  final _codeCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _typeCtrl = TextEditingController();
  final _managerCtrl = TextEditingController();
  final _binsCtrl = TextEditingController(text: 'Z1-R01-B01, Z1-R01-B02');
  bool _isSaving = false;

  @override
  void dispose() {
    _codeCtrl.dispose();
    _nameCtrl.dispose();
    _typeCtrl.dispose();
    _managerCtrl.dispose();
    _binsCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = widget.service.palette;

    return AlertDialog(
      backgroundColor: palette.cardBg,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: InvPalette.primaryIndigo.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.warehouse_outlined,
                  color: InvPalette.primaryIndigo,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                'Create New Warehouse',
                style: TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w800,
                  color: palette.textPrimary,
                ),
              ),
            ],
          ),
          IconButton(
            onPressed: _isSaving ? null : () => Navigator.pop(context),
            icon: Icon(Icons.close_rounded, color: palette.textSecondary),
          ),
        ],
      ),
      content: SizedBox(
        width: 520,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _buildField(
                        palette: palette,
                        controller: _codeCtrl,
                        label: 'Warehouse Code *',
                        hint: 'e.g. WH-01',
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: _buildField(
                        palette: palette,
                        controller: _nameCtrl,
                        label: 'Warehouse Name *',
                        hint: 'e.g. West Wing Dispatch Store',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _buildField(
                        palette: palette,
                        controller: _typeCtrl,
                        label: 'Storage Type / Purpose *',
                        hint: 'e.g. Spare Parts & Packaging',
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _buildField(
                        palette: palette,
                        controller: _managerCtrl,
                        label: 'Warehouse Lead / Manager *',
                        hint: 'e.g. Rohan Mehta',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _buildField(
                  palette: palette,
                  controller: _binsCtrl,
                  label: 'Initial Rack Bins (comma separated)',
                  hint: 'e.g. Z1-R01-B01, Z1-R01-B02, Z1-R02-B01',
                  requiredField: false,
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: InvPalette.primaryIndigo,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
          ),
          icon: _isSaving
              ? const SizedBox(
            width: 15,
            height: 15,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: Colors.white,
            ),
          )
              : const Icon(Icons.check_circle_outline_rounded, size: 17),
          label: Text(_isSaving ? 'Creating...' : 'Create Warehouse'),
          onPressed: _isSaving
              ? null
              : () async {
            if (!_formKey.currentState!.validate()) return;
            setState(() => _isSaving = true);

            final code = _codeCtrl.text.trim().toUpperCase();
            final name = _nameCtrl.text.trim();
            final type = _typeCtrl.text.trim();
            final manager = _managerCtrl.text.trim();
            final binCodes = _binsCtrl.text
                .split(',')
                .map((e) => e.trim())
                .where((e) => e.isNotEmpty)
                .toList();

            try {
              await widget.service.addWarehouse(
                warehouseCode: code,
                name: name,
                type: type,
                managerName: manager,
                maxCapacity: 1000,
                initialBinCodes: binCodes,
              );

              if (!context.mounted) return;
              await ErpConfirmPopup.popAndShow(
                context,
                title: 'Warehouse Created!',
                message:
                'Warehouse "$name" has been added to your locations directory.',
                isSuccess: true,
                details: {
                  'Warehouse Code': code,
                  'Warehouse Name': name,
                  'Lead': manager,
                  'Initial Bins': '${binCodes.length}',
                },
              );
            } catch (e) {
              if (!context.mounted) return;
              setState(() => _isSaving = false);
              await ErpConfirmPopup.show(
                context,
                title: 'Creation Failed',
                message: e.toString().replaceFirst('Exception: ', ''),
                isSuccess: false,
              );
            }
          },
        ),
      ],
    );
  }

  Widget _buildField({
    required InvPalette palette,
    required TextEditingController controller,
    required String label,
    required String hint,
    bool requiredField = true,
  }) {
    return TextFormField(
      controller: controller,
      style: TextStyle(fontSize: 13, color: palette.textPrimary),
      validator: requiredField
          ? (val) => (val == null || val.trim().isEmpty) ? 'Required' : null
          : null,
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