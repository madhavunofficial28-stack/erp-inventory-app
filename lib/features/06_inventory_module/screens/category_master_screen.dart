import 'dart:math';
import 'package:flutter/material.dart';
import '../models/inventory_models.dart';
import '../services/inventory_service.dart';
import '../theme/inventory_theme.dart';
import 'stock_ledger_screen.dart';
import '../theme/erp_confirm_popup.dart';

class CategoryMasterScreen extends StatefulWidget {
  final InventoryService service;

  const CategoryMasterScreen({super.key, required this.service});

  @override
  State<CategoryMasterScreen> createState() => _CategoryMasterScreenState();
}

class _CategoryMasterScreenState extends State<CategoryMasterScreen> {
  String? _openedCategoryId;
  String? _openedSubCategory;

  // Pagination state for Level 3 (Items inside Sub-Category)
  int _prodCurrentPage = 0;
  int _prodRowsPerPage = 8;

  InventoryService get _service => widget.service;

  CategoryModel? _resolveOpenedCategory() {
    if (_openedCategoryId == null) return null;
    for (final c in _service.categories) {
      if (c.id == _openedCategoryId) return c;
    }
    return null;
  }

  List<ProductModel> _productsForSubCategory(
      String categoryName,
      String subCategoryName,
      ) {
    final catLower = categoryName.trim().toLowerCase();
    final subLower = subCategoryName.trim().toLowerCase();
    return _service.products.where((p) {
      final pSub = p.subCategory.trim().isEmpty
          ? 'general'
          : p.subCategory.trim().toLowerCase();
      return p.category.trim().toLowerCase() == catLower && pSub == subLower;
    }).toList();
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

  Future<bool> _showDeleteCategoryDialog(
      BuildContext context,
      InvPalette palette,
      CategoryModel cat, {
        required int linkedSkuCount,
      }) async {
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
                  'Delete Category?',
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
                  'Are you sure you want to delete "${cat.name}" (${cat.categoryCode})?',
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
                            '$linkedSkuCount item(s) under this category & its sub-categories will also be permanently deleted.',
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
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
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
                await _service.deleteCategory(cat);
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
          title: 'Category Deleted!',
          message: '"${cat.name}" has been removed from Product Categories.',
          isSuccess: true,
          details: {
            'Category Code': cat.categoryCode,
            'Category': cat.name,
            if (linkedSkuCount > 0) 'Items Removed': '$linkedSkuCount',
          },
        );
      }
      return true;
    }
    return false;
  }

  Future<bool> _showDeleteSubCategoryDialog(
      BuildContext context,
      InvPalette palette, {
        required CategoryModel category,
        required String subCategory,
        required int linkedSkuCount,
      }) async {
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
                  'Delete Sub-Category?',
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
                  'Are you sure you want to delete "$subCategory" from "${category.name}"?',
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
                            '$linkedSkuCount item(s) inside "$subCategory" will also be permanently deleted.',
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
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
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
                await _service.deleteSubCategory(
                  category.name,
                  subCategory,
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
          title: 'Sub-Category Deleted!',
          message: '"$subCategory" has been removed from ${category.name}.',
          isSuccess: true,
          details: {
            'Category': category.name,
            'Sub-Category': subCategory,
            if (linkedSkuCount > 0) 'Items Removed': '$linkedSkuCount',
          },
        );
      }
      return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final palette = _service.palette;
    final CategoryModel? openedCategory = _resolveOpenedCategory();

    return PopScope(
      canPop: openedCategory == null && _openedSubCategory == null,
      onPopInvokedWithResult: (bool didPop, dynamic result) {
        if (didPop) return;
        if (_openedSubCategory != null) {
          setState(() => _openedSubCategory = null);
        } else if (_openedCategoryId != null) {
          setState(() => _openedCategoryId = null);
        }
      },
      child: openedCategory != null && _openedSubCategory != null
          ? _buildSubCategoryItemsView(
        context,
        palette,
        openedCategory,
        _openedSubCategory!,
      )
          : openedCategory != null
          ? _buildSubCategoryListView(context, palette, openedCategory)
          : _buildCategoryListView(context, palette),
    );
  }

  // ==========================================================================
  // LEVEL 1: ALL CATEGORIES GRID (NO PAGINATION)
  // ==========================================================================
  Widget _buildCategoryListView(BuildContext context, InvPalette palette) {
    final query = _service.globalSearchQuery.toLowerCase();
    final filteredCategories = _service.categories.where((cat) {
      if (query.isEmpty) return true;
      return cat.name.toLowerCase().contains(query) ||
          cat.categoryCode.toLowerCase().contains(query) ||
          cat.description.toLowerCase().contains(query);
    }).toList();

    return LayoutBuilder(
      builder: (context, constraints) {
        final bool isMobile = constraints.maxWidth < 600;
        int cols = 3;
        if (constraints.maxWidth < 680) {
          cols = 1;
        } else if (constraints.maxWidth < 1100) {
          cols = 2;
        }

        const double gap = 16.0;
        final double pad = isMobile ? 16.0 : 24.0;
        final double innerW = constraints.maxWidth - (pad * 2);
        final double cardW = (innerW - (gap * (cols - 1))) / cols;

        return SingleChildScrollView(
          padding: EdgeInsets.all(pad),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              BentoCard(
                palette: palette,
                padding: const EdgeInsets.all(16),
                child: isMobile
                    ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(9),
                          decoration: BoxDecoration(
                            color: InvPalette.primaryIndigoSoft,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.category_outlined,
                            color: InvPalette.primaryIndigo,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Product Categories Directory',
                                style: TextStyle(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w800,
                                  color: palette.textPrimary,
                                ),
                              ),
                              Text(
                                '${filteredCategories.length} categories • Tap to open Sub-Categories',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: palette.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton.icon(
                      onPressed: () =>
                          _showAddCategoryDialog(context, palette),
                      icon: const Icon(Icons.add_rounded, size: 17),
                      label: const Text('Add Category'),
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
                )
                    : Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(9),
                          decoration: BoxDecoration(
                            color: InvPalette.primaryIndigoSoft,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.category_outlined,
                            color: InvPalette.primaryIndigo,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Product Categories Directory',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: palette.textPrimary,
                              ),
                            ),
                            Text(
                              '${filteredCategories.length} active categories • Click any category to view its Sub-Categories',
                              style: TextStyle(
                                fontSize: 12,
                                color: palette.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    ElevatedButton.icon(
                      onPressed: () =>
                          _showAddCategoryDialog(context, palette),
                      icon: const Icon(Icons.add_rounded, size: 17),
                      label: const Text('Add Category'),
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
              const SizedBox(height: 18),
              if (filteredCategories.isEmpty)
                BentoCard(
                  palette: palette,
                  padding: const EdgeInsets.all(40),
                  child: Center(
                    child: Text(
                      'No categories found. Click "Add Category" to create one.',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: palette.textSecondary,
                      ),
                    ),
                  ),
                )
              else
                Wrap(
                  spacing: gap,
                  runSpacing: gap,
                  children: filteredCategories.map((cat) {
                    final catProducts = _service.products
                        .where((p) =>
                    p.category.toLowerCase() == cat.name.toLowerCase())
                        .toList();
                    final subCats = _service.getSubCategories(cat.name);
                    final double totalVal = catProducts.fold(
                      0.0,
                          (sum, p) => sum + p.totalValuation,
                    );
                    final int criticalCount = catProducts
                        .where((p) => p.health != StockHealth.inStock)
                        .length;

                    return SizedBox(
                      width: cardW,
                      child: BentoCard(
                        palette: palette,
                        topStripeColor: InvPalette.primaryIndigo,
                        padding: const EdgeInsets.all(18),
                        onTap: () => setState(() {
                          _openedCategoryId = cat.id;
                          _openedSubCategory = null;
                        }),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: InvPalette.primaryIndigoSoft,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    cat.categoryCode,
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800,
                                      color: InvPalette.primaryIndigo,
                                    ),
                                  ),
                                ),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: palette.emeraldPillBg,
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Text(
                                        cat.status,
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color: palette.emeraldPillText,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Tooltip(
                                      message: 'Edit Category',
                                      child: InkWell(
                                        borderRadius: BorderRadius.circular(6),
                                        onTap: () => _showEditCategoryDialog(
                                          context,
                                          palette,
                                          cat,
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
                                      message: 'Delete Category',
                                      child: InkWell(
                                        borderRadius: BorderRadius.circular(6),
                                        onTap: () => _showDeleteCategoryDialog(
                                          context,
                                          palette,
                                          cat,
                                          linkedSkuCount: catProducts.length,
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
                              cat.name,
                              style: TextStyle(
                                fontSize: 16.5,
                                fontWeight: FontWeight.w800,
                                color: palette.textPrimary,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              cat.description.isNotEmpty
                                  ? cat.description
                                  : 'Standard inventory product category',
                              style: TextStyle(
                                fontSize: 12,
                                color: palette.textSecondary,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Divider(height: 22, color: palette.border),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                _buildStatMini(
                                  palette,
                                  'Sub-Categories',
                                  '${subCats.length}',
                                ),
                                _buildStatMini(
                                  palette,
                                  'Total Items',
                                  '${catProducts.length}',
                                ),
                                _buildStatMini(
                                  palette,
                                  'Valuation',
                                  InvFormatters.formatInrCompact(totalVal),
                                  valueColor: palette.emeraldPillText,
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  criticalCount > 0
                                      ? '$criticalCount Low/Out Alert(s)'
                                      : 'All Items Healthy',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: criticalCount > 0
                                        ? palette.rosePillText
                                        : palette.emeraldPillText,
                                  ),
                                ),
                                const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      'Sub-Categories',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: InvPalette.primaryIndigo,
                                      ),
                                    ),
                                    SizedBox(width: 4),
                                    Icon(
                                      Icons.arrow_forward_rounded,
                                      size: 14,
                                      color: InvPalette.primaryIndigo,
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
                ),
            ],
          ),
        );
      },
    );
  }

  // ==========================================================================
  // LEVEL 2: SUB-CATEGORIES INSIDE SELECTED CATEGORY
  // ==========================================================================
  Widget _buildSubCategoryListView(
      BuildContext context,
      InvPalette palette,
      CategoryModel category,
      ) {
    final List<String> subCategories = _service.getSubCategories(category.name);

    return LayoutBuilder(
      builder: (context, constraints) {
        final bool isMobile = constraints.maxWidth < 600;
        int cols = 3;
        if (constraints.maxWidth < 680) {
          cols = 1;
        } else if (constraints.maxWidth < 1100) {
          cols = 2;
        }

        const double gap = 16.0;
        final double pad = isMobile ? 16.0 : 24.0;
        final double innerW = constraints.maxWidth - (pad * 2);
        final double cardW = (innerW - (gap * (cols - 1))) / cols;

        Widget buildSubGrid() {
          if (subCategories.isEmpty) {
            return BentoCard(
              palette: palette,
              padding: const EdgeInsets.all(36),
              child: Center(
                child: Text(
                  'No sub-categories under "${category.name}" yet. Click "Add Sub-Category" to create one.',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: palette.textSecondary,
                  ),
                ),
              ),
            );
          }

          return Wrap(
            spacing: gap,
            runSpacing: gap,
            children: subCategories.map((subCat) {
              final items = _productsForSubCategory(category.name, subCat);
              final int totalUnits =
              items.fold(0, (sum, p) => sum + p.currentStock);
              final double totalVal =
              items.fold(0.0, (sum, p) => sum + p.totalValuation);

              return SizedBox(
                width: cardW,
                child: BentoCard(
                  palette: palette,
                  topStripeColor: InvPalette.accentTeal,
                  padding: const EdgeInsets.all(16),
                  onTap: () => setState(() {
                    _openedSubCategory = subCat;
                    _prodCurrentPage = 0;
                  }),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3.5,
                            ),
                            decoration: BoxDecoration(
                              color: InvPalette.primaryIndigoSoft,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              category.categoryCode,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: InvPalette.primaryIndigo,
                              ),
                            ),
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Tooltip(
                                message: 'Edit Sub-Category',
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(6),
                                  onTap: () => _showEditSubCategoryDialog(
                                    context,
                                    palette,
                                    category: category,
                                    currentSubCategory: subCat,
                                    linkedSkuCount: items.length,
                                  ),
                                  child: Container(
                                    padding: const EdgeInsets.all(5),
                                    decoration: BoxDecoration(
                                      color: InvPalette.primaryIndigo
                                          .withValues(alpha: 0.10),
                                      borderRadius: BorderRadius.circular(6),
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
                                message: 'Delete Sub-Category',
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(6),
                                  onTap: () => _showDeleteSubCategoryDialog(
                                    context,
                                    palette,
                                    category: category,
                                    subCategory: subCat,
                                    linkedSkuCount: items.length,
                                  ),
                                  child: Container(
                                    padding: const EdgeInsets.all(5),
                                    decoration: BoxDecoration(
                                      color: palette.rosePillText
                                          .withValues(alpha: 0.10),
                                      borderRadius: BorderRadius.circular(6),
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
                      const SizedBox(height: 10),
                      Text(
                        subCat,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: palette.textPrimary,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${category.name} → $subCat',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: palette.textSecondary,
                        ),
                      ),
                      Divider(height: 20, color: palette.border),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          _buildStatMini(palette, 'Items', '${items.length}'),
                          _buildStatMini(palette, 'Balance', '$totalUnits'),
                          _buildStatMini(
                            palette,
                            'Value',
                            InvFormatters.formatInrCompact(totalVal),
                            valueColor: palette.emeraldPillText,
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      const Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Text(
                            'View Items',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: InvPalette.primaryIndigo,
                            ),
                          ),
                          SizedBox(width: 4),
                          Icon(
                            Icons.arrow_forward_rounded,
                            size: 14,
                            color: InvPalette.primaryIndigo,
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

        // MOBILE-ONLY: Sticky compact header + scrollable Sub-Categories
        if (isMobile) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () =>
                          setState(() => _openedCategoryId = null),
                      icon: Icon(
                        Icons.arrow_back_rounded,
                        color: palette.textPrimary,
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        '${category.name} • Sub-Categories',
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                          color: palette.textPrimary,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    IconButton(
                      onPressed: () =>
                          _showEditCategoryDialog(context, palette, category),
                      icon: const Icon(
                        Icons.edit_outlined,
                        color: InvPalette.primaryIndigo,
                        size: 19,
                      ),
                      tooltip: 'Edit Category',
                      visualDensity: VisualDensity.compact,
                    ),
                    ElevatedButton.icon(
                      onPressed: () => _showAddSubCategoryDialog(
                        context,
                        palette,
                        category,
                      ),
                      icon: const Icon(Icons.add_rounded, size: 16),
                      label: const Text('Add', style: TextStyle(fontSize: 12)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: InvPalette.primaryIndigo,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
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
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
                  child: buildSubGrid(),
                ),
              ),
            ],
          );
        }

        // DESKTOP / TABLET
        return SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              BentoCard(
                palette: palette,
                topStripeColor: InvPalette.primaryIndigo,
                padding: const EdgeInsets.all(16),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        OutlinedButton.icon(
                          onPressed: () =>
                              setState(() => _openedCategoryId = null),
                          icon: const Icon(Icons.arrow_back_rounded, size: 16),
                          label: const Text('Back'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: palette.textPrimary,
                            side: BorderSide(color: palette.borderStrong),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${category.name} (${category.categoryCode})',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                color: palette.textPrimary,
                              ),
                            ),
                            Text(
                              '${subCategories.length} Sub-Categories • Click any Sub-Category to view its Items',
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
                      spacing: 10,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: () =>
                              _showEditCategoryDialog(context, palette, category),
                          icon: const Icon(
                            Icons.edit_outlined,
                            size: 16,
                            color: InvPalette.primaryIndigo,
                          ),
                          label: const Text(
                            'Edit Category',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: InvPalette.primaryIndigo,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(
                              color: InvPalette.primaryIndigo
                                  .withValues(alpha: 0.4),
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 11,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                        ),
                        ElevatedButton.icon(
                          onPressed: () => _showAddSubCategoryDialog(
                            context,
                            palette,
                            category,
                          ),
                          icon: const Icon(Icons.add_rounded, size: 17),
                          label: const Text('Add Sub-Category'),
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
                  ],
                ),
              ),
              const SizedBox(height: 18),
              buildSubGrid(),
            ],
          ),
        );
      },
    );
  }

  // ==========================================================================
  // LEVEL 3: ITEMS INSIDE SELECTED SUB-CATEGORY (FULL-WIDTH TABLE + PAGINATION)
  // ==========================================================================
  Widget _buildSubCategoryItemsView(
      BuildContext context,
      InvPalette palette,
      CategoryModel category,
      String subCategory,
      ) {
    final items = _productsForSubCategory(category.name, subCategory);
    final int totalUnits = items.fold(0, (sum, p) => sum + p.currentStock);
    final double totalVal = items.fold(0.0, (sum, p) => sum + p.totalValuation);

    // Pagination
    final int totalItems = items.length;
    final int totalPages =
    totalItems == 0 ? 1 : (totalItems / _prodRowsPerPage).ceil();
    final int safePage = _prodCurrentPage.clamp(0, totalPages - 1);
    final int startIndex = safePage * _prodRowsPerPage;
    final int endIndex = (startIndex + _prodRowsPerPage).clamp(0, totalItems);
    final List<ProductModel> paginatedItems =
    totalItems == 0 ? [] : items.sublist(startIndex, endIndex);

    return LayoutBuilder(
      builder: (context, constraints) {
        final bool isMobile = constraints.maxWidth < 600;

        // MOBILE-ONLY: Compact sticky bar + scrollable item cards + pagination
        if (isMobile) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () =>
                          setState(() => _openedSubCategory = null),
                      icon: Icon(
                        Icons.arrow_back_rounded,
                        color: palette.textPrimary,
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            subCategory,
                            style: TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                              color: palette.textPrimary,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            '${category.name} • ${items.length} Items',
                            style: TextStyle(
                              fontSize: 11,
                              color: palette.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => _showEditSubCategoryDialog(
                        context,
                        palette,
                        category: category,
                        currentSubCategory: subCategory,
                        linkedSkuCount: items.length,
                      ),
                      icon: const Icon(
                        Icons.edit_outlined,
                        color: InvPalette.primaryIndigo,
                        size: 19,
                      ),
                      tooltip: 'Edit Sub-Category',
                      visualDensity: VisualDensity.compact,
                    ),
                    IconButton(
                      onPressed: () async {
                        final deleted = await _showDeleteSubCategoryDialog(
                          context,
                          palette,
                          category: category,
                          subCategory: subCategory,
                          linkedSkuCount: items.length,
                        );
                        if (deleted && mounted) {
                          setState(() => _openedSubCategory = null);
                        }
                      },
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        color: palette.rosePillText,
                        size: 20,
                      ),
                      tooltip: 'Delete Sub-Category',
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (items.isEmpty)
                        BentoCard(
                          palette: palette,
                          padding: const EdgeInsets.all(36),
                          child: Center(
                            child: Text(
                              'No items in "$subCategory" yet.',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: palette.textSecondary,
                              ),
                            ),
                          ),
                        )
                      else ...[
                        ...paginatedItems.map(
                              (p) => _buildMobileProductCard(context, palette, p),
                        ),
                        BentoCard(
                          palette: palette,
                          padding: EdgeInsets.zero,
                          child: _buildPaginationBar(
                            palette: palette,
                            itemLabel: 'Items',
                            safePage: safePage,
                            totalPages: totalPages,
                            startIndex: startIndex,
                            endIndex: endIndex,
                            totalItems: totalItems,
                            rowsPerPage: _prodRowsPerPage,
                            onPageChanged: (p) =>
                                setState(() => _prodCurrentPage = p),
                            onRowsPerPageChanged: (r) => setState(() {
                              _prodRowsPerPage = r;
                              _prodCurrentPage = 0;
                            }),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          );
        }

        // DESKTOP / TABLET
        return SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              BentoCard(
                palette: palette,
                topStripeColor: InvPalette.accentTeal,
                padding: const EdgeInsets.all(18),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        OutlinedButton.icon(
                          onPressed: () =>
                              setState(() => _openedSubCategory = null),
                          icon: const Icon(Icons.arrow_back_rounded, size: 16),
                          label: const Text('Back'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: palette.textPrimary,
                            side: BorderSide(color: palette.borderStrong),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              subCategory,
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                color: palette.textPrimary,
                              ),
                            ),
                            Text(
                              '${category.name} (${category.categoryCode}) → $subCategory',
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
                      spacing: 12,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _buildStatMini(palette, 'Items', '${items.length}'),
                        _buildStatMini(palette, 'Balance', '$totalUnits'),
                        _buildStatMini(
                          palette,
                          'Closing Value',
                          InvFormatters.formatInrFull(totalVal),
                          valueColor: palette.emeraldPillText,
                        ),
                        OutlinedButton.icon(
                          onPressed: () => _showEditSubCategoryDialog(
                            context,
                            palette,
                            category: category,
                            currentSubCategory: subCategory,
                            linkedSkuCount: items.length,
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
                              color: InvPalette.primaryIndigo
                                  .withValues(alpha: 0.4),
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                        ),
                        OutlinedButton.icon(
                          onPressed: () async {
                            final deleted = await _showDeleteSubCategoryDialog(
                              context,
                              palette,
                              category: category,
                              subCategory: subCategory,
                              linkedSkuCount: items.length,
                            );
                            if (deleted && mounted) {
                              setState(() => _openedSubCategory = null);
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
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              if (items.isEmpty)
                BentoCard(
                  palette: palette,
                  padding: const EdgeInsets.all(36),
                  child: Center(
                    child: Text(
                      'No items assigned to "$subCategory" yet.',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: palette.textSecondary,
                      ),
                    ),
                  ),
                )
              else
                BentoCard(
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
                              minWidth: max(880.0, tableBox.maxWidth),
                            ),
                            child: DataTable(
                              headingRowColor: WidgetStateProperty.all(
                                palette.cardElevated,
                              ),
                              headingTextStyle: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: palette.textSecondary,
                                letterSpacing: 0.3,
                              ),
                              dataRowMinHeight: 54,
                              dataRowMaxHeight: 62,
                              columns: const [
                                DataColumn(label: Text('SKU CODE')),
                                DataColumn(label: Text('ITEM NAME')),
                                DataColumn(label: Text('LOCATION (BOX / BIN)')),
                                DataColumn(label: Text('BALANCE')),
                                DataColumn(label: Text('VALUATION')),
                                DataColumn(label: Text('STATUS')),
                                DataColumn(label: Text('ACTION')),
                              ],
                              rows: paginatedItems.map((p) {
                                return DataRow(
                                  cells: [
                                    DataCell(
                                      Text(
                                        p.skuCode,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 12.5,
                                          color: InvPalette.primaryIndigo,
                                        ),
                                      ),
                                    ),
                                    DataCell(
                                      Text(
                                        p.productName,
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13,
                                          color: palette.textPrimary,
                                        ),
                                      ),
                                    ),
                                    DataCell(
                                      BinLocationTag(
                                        warehouseName: p.warehouseName,
                                        binCode: p.binCode,
                                        palette: palette,
                                      ),
                                    ),
                                    DataCell(
                                      Text(
                                        '${p.currentStock} ${p.uom}',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w800,
                                          color: palette.textPrimary,
                                        ),
                                      ),
                                    ),
                                    DataCell(
                                      Text(
                                        InvFormatters.formatInrFull(
                                          p.totalValuation,
                                        ),
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          color: palette.emeraldPillText,
                                        ),
                                      ),
                                    ),
                                    DataCell(
                                      GlowingStatusBadge.fromHealth(
                                        p.health,
                                        palette,
                                      ),
                                    ),
                                    DataCell(
                                      OutlinedButton.icon(
                                        onPressed: () => StockLedgerScreen
                                            .showGrnInwardModal(
                                          context,
                                          _service,
                                          preselectedProduct: p,
                                        ),
                                        icon: const Icon(
                                          Icons.south_west_rounded,
                                          size: 14,
                                        ),
                                        label: const Text(
                                          'GRN',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                          ),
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
                        itemLabel: 'Items',
                        safePage: safePage,
                        totalPages: totalPages,
                        startIndex: startIndex,
                        endIndex: endIndex,
                        totalItems: totalItems,
                        rowsPerPage: _prodRowsPerPage,
                        onPageChanged: (p) =>
                            setState(() => _prodCurrentPage = p),
                        onRowsPerPageChanged: (r) => setState(() {
                          _prodRowsPerPage = r;
                          _prodCurrentPage = 0;
                        }),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  // MOBILE-ONLY: Overflow-safe full-width item card
  Widget _buildMobileProductCard(
      BuildContext context,
      InvPalette palette,
      ProductModel p,
      ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: BentoCard(
        palette: palette,
        padding: const EdgeInsets.all(15),
        child: SizedBox(
          width: double.infinity,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    p.skuCode,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 12.5,
                      color: InvPalette.primaryIndigo,
                    ),
                  ),
                  GlowingStatusBadge.fromHealth(p.health, palette),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                p.productName,
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: palette.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              BinLocationTag(
                warehouseName: p.warehouseName,
                binCode: p.binCode,
                palette: palette,
              ),
              Divider(height: 20, color: palette.border),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _buildStatMini(
                    palette,
                    'Balance',
                    '${p.currentStock} ${p.uom}',
                  ),
                  _buildStatMini(
                    palette,
                    'Valuation',
                    InvFormatters.formatInrFull(p.totalValuation),
                    valueColor: palette.emeraldPillText,
                  ),
                  OutlinedButton.icon(
                    onPressed: () => StockLedgerScreen.showGrnInwardModal(
                      context,
                      _service,
                      preselectedProduct: p,
                    ),
                    icon: const Icon(Icons.south_west_rounded, size: 14),
                    label: const Text(
                      'GRN',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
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
  }

  Widget _buildPaginationBar({
    required InvPalette palette,
    required String itemLabel,
    required int safePage,
    required int totalPages,
    required int startIndex,
    required int endIndex,
    required int totalItems,
    required int rowsPerPage,
    required ValueChanged<int> onPageChanged,
    required ValueChanged<int> onRowsPerPageChanged,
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
                'Showing ${startIndex + 1}–$endIndex of $totalItems $itemLabel',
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
                    value: rowsPerPage,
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
                      if (val != null) onRowsPerPageChanged(val);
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
                onPressed:
                safePage > 0 ? () => onPageChanged(safePage - 1) : null,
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
                  onTap: () => onPageChanged(pageIndex),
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
                    ? () => onPageChanged(safePage + 1)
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

  // ==========================================================================
  // ADD & EDIT CATEGORY MODAL DIALOGS
  // ==========================================================================
  void _showAddCategoryDialog(BuildContext context, InvPalette palette) {
    final formKey = GlobalKey<FormState>();
    final codeCtrl = TextEditingController(
      text: _service.generateNextCategoryCode(),
    );
    final nameCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final subCatsCtrl = TextEditingController();
    bool isSaving = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: palette.cardBg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: InvPalette.primaryIndigoSoft,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      Icons.category_outlined,
                      color: InvPalette.primaryIndigo,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'Add New Category',
                    style: TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w800,
                      color: palette.textPrimary,
                    ),
                  ),
                ],
              ),
              IconButton(
                onPressed: isSaving ? null : () => Navigator.pop(ctx),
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
                  children: [
                    TextFormField(
                      controller: codeCtrl,
                      style:
                      TextStyle(fontSize: 13, color: palette.textPrimary),
                      validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Required' : null,
                      decoration: InputDecoration(
                        labelText: 'Category Code *',
                        hintText: 'e.g. CAT-RM',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: nameCtrl,
                      style:
                      TextStyle(fontSize: 13, color: palette.textPrimary),
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) return 'Required';
                        final exists = _service.categories.any(
                              (c) =>
                          c.name.toLowerCase() == v.trim().toLowerCase(),
                        );
                        if (exists) return 'Category already exists';
                        return null;
                      },
                      decoration: InputDecoration(
                        labelText: 'Category Name *',
                        hintText: 'e.g. Raw Material',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: subCatsCtrl,
                      style:
                      TextStyle(fontSize: 13, color: palette.textPrimary),
                      decoration: InputDecoration(
                        labelText: 'Initial Sub-Categories (comma separated)',
                        hintText: 'e.g. Resistor, Capacitor, IC',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: descCtrl,
                      maxLines: 2,
                      style:
                      TextStyle(fontSize: 13, color: palette.textPrimary),
                      decoration: InputDecoration(
                        labelText: 'Description',
                        hintText: 'Short note about items in this category',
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
              onPressed: isSaving ? null : () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: InvPalette.primaryIndigo,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 11,
                ),
              ),
              icon: isSaving
                  ? const SizedBox(
                width: 15,
                height: 15,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
                  : const Icon(Icons.check_rounded, size: 17),
              label: Text(isSaving ? 'Saving...' : 'Save Category'),
              onPressed: isSaving
                  ? null
                  : () async {
                if (!formKey.currentState!.validate()) return;
                setDialogState(() => isSaving = true);

                final catCode = codeCtrl.text.trim().toUpperCase();
                final catName = nameCtrl.text.trim();
                final subs = subCatsCtrl.text
                    .split(',')
                    .map((e) => e.trim())
                    .where((e) => e.isNotEmpty)
                    .toList();

                try {
                  await _service.addCategory(
                    categoryCode: catCode,
                    name: catName,
                    description: descCtrl.text.trim(),
                  );

                  for (final s in subs) {
                    await _service.addSubCategory(catName, s);
                  }

                  if (!ctx.mounted) return;
                  await ErpConfirmPopup.popAndShow(
                    ctx,
                    title: 'Category Added!',
                    message:
                    'Category "$catName" has been created successfully.',
                    isSuccess: true,
                    details: {
                      'Category Code': catCode,
                      'Category Name': catName,
                      if (subs.isNotEmpty)
                        'Sub-Categories': '${subs.length} Added',
                    },
                  );
                } catch (e) {
                  if (!ctx.mounted) return;
                  setDialogState(() => isSaving = false);
                  await ErpConfirmPopup.show(
                    ctx,
                    title: 'Could Not Add Category',
                    message: e.toString().replaceFirst('Exception: ', ''),
                    isSuccess: false,
                  );
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showEditCategoryDialog(
      BuildContext context,
      InvPalette palette,
      CategoryModel category,
      ) {
    final formKey = GlobalKey<FormState>();
    final codeCtrl = TextEditingController(text: category.categoryCode);
    final nameCtrl = TextEditingController(text: category.name);
    final descCtrl = TextEditingController(text: category.description);
    bool isSaving = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: palette.cardBg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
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
                  Text(
                    'Edit Category',
                    style: TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w800,
                      color: palette.textPrimary,
                    ),
                  ),
                ],
              ),
              IconButton(
                onPressed: isSaving ? null : () => Navigator.pop(ctx),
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
                  children: [
                    TextFormField(
                      controller: codeCtrl,
                      style:
                      TextStyle(fontSize: 13, color: palette.textPrimary),
                      validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Required' : null,
                      decoration: InputDecoration(
                        labelText: 'Category Code *',
                        hintText: 'e.g. CAT-01',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: nameCtrl,
                      style:
                      TextStyle(fontSize: 13, color: palette.textPrimary),
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) return 'Required';
                        final exists = _service.categories.any(
                              (c) =>
                          c.id != category.id &&
                              c.name.toLowerCase() == v.trim().toLowerCase(),
                        );
                        if (exists) return 'Category name already exists';
                        return null;
                      },
                      decoration: InputDecoration(
                        labelText: 'Category Name *',
                        hintText: 'e.g. Assets',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: descCtrl,
                      maxLines: 2,
                      style:
                      TextStyle(fontSize: 13, color: palette.textPrimary),
                      decoration: InputDecoration(
                        labelText: 'Description',
                        hintText: 'Short note about items in this category',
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
              onPressed: isSaving ? null : () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: InvPalette.primaryIndigo,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 11,
                ),
              ),
              icon: isSaving
                  ? const SizedBox(
                width: 15,
                height: 15,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
                  : const Icon(Icons.check_rounded, size: 17),
              label: Text(isSaving ? 'Saving...' : 'Save Changes'),
              onPressed: isSaving
                  ? null
                  : () async {
                if (!formKey.currentState!.validate()) return;
                setDialogState(() => isSaving = true);

                final newCode = codeCtrl.text.trim();
                final newName = nameCtrl.text.trim();

                final res = await _service.updateCategory(
                  category: category,
                  categoryCode: newCode,
                  name: newName,
                  description: descCtrl.text.trim(),
                );

                if (!ctx.mounted) return;
                if (res.success) {
                  await ErpConfirmPopup.popAndShow(
                    ctx,
                    title: 'Category Updated!',
                    message: res.message,
                    isSuccess: true,
                    details: {
                      'Category Code': newCode,
                      'Category Name': newName,
                    },
                  );
                } else {
                  setDialogState(() => isSaving = false);
                  await ErpConfirmPopup.show(
                    ctx,
                    title: 'Update Failed',
                    message: res.message,
                    isSuccess: false,
                  );
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================================================
  // ADD & EDIT SUB-CATEGORY MODAL DIALOGS
  // ==========================================================================
  void _showAddSubCategoryDialog(
      BuildContext context,
      InvPalette palette,
      CategoryModel category,
      ) {
    final formKey = GlobalKey<FormState>();
    final subCtrl = TextEditingController();
    bool isSaving = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: palette.cardBg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'Add Sub-Category',
                  style: TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                    color: palette.textPrimary,
                  ),
                ),
              ),
              IconButton(
                onPressed: isSaving ? null : () => Navigator.pop(ctx),
                icon: Icon(Icons.close_rounded, color: palette.textSecondary),
              ),
            ],
          ),
          content: SizedBox(
            width: 400,
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Parent Category: ${category.name}',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: palette.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: subCtrl,
                    autofocus: true,
                    style: TextStyle(fontSize: 13, color: palette.textPrimary),
                    validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Required' : null,
                    decoration: InputDecoration(
                      labelText: 'Sub-Category Name *',
                      hintText: 'e.g. Resistor, Capacitor, Potentiometer',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: isSaving ? null : () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: InvPalette.primaryIndigo,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
              ),
              icon: isSaving
                  ? const SizedBox(
                width: 15,
                height: 15,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
                  : const Icon(Icons.check_rounded, size: 17),
              label: Text(isSaving ? 'Adding...' : 'Add'),
              onPressed: isSaving
                  ? null
                  : () async {
                if (!formKey.currentState!.validate()) return;
                setDialogState(() => isSaving = true);

                final subName = subCtrl.text.trim();
                try {
                  await _service.addSubCategory(category.name, subName);
                  if (!ctx.mounted) return;
                  await ErpConfirmPopup.popAndShow(
                    ctx,
                    title: 'Sub-Category Added!',
                    message:
                    '"$subName" has been added under ${category.name}.',
                    isSuccess: true,
                    details: {
                      'Parent Category': category.name,
                      'Sub-Category': subName,
                    },
                  );
                } catch (e) {
                  if (!ctx.mounted) return;
                  setDialogState(() => isSaving = false);
                  await ErpConfirmPopup.show(
                    ctx,
                    title: 'Could Not Add Sub-Category',
                    message: e.toString().replaceFirst('Exception: ', ''),
                    isSuccess: false,
                  );
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showEditSubCategoryDialog(
      BuildContext context,
      InvPalette palette, {
        required CategoryModel category,
        required String currentSubCategory,
        required int linkedSkuCount,
      }) {
    final formKey = GlobalKey<FormState>();
    final subCtrl = TextEditingController(text: currentSubCategory);
    bool isSaving = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: palette.cardBg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'Edit Sub-Category',
                  style: TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                    color: palette.textPrimary,
                  ),
                ),
              ),
              IconButton(
                onPressed: isSaving ? null : () => Navigator.pop(ctx),
                icon: Icon(Icons.close_rounded, color: palette.textSecondary),
              ),
            ],
          ),
          content: SizedBox(
            width: 400,
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Parent Category: ${category.name}',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: palette.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: subCtrl,
                    autofocus: true,
                    style: TextStyle(fontSize: 13, color: palette.textPrimary),
                    validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Required' : null,
                    decoration: InputDecoration(
                      labelText: 'Sub-Category Name *',
                      hintText: 'e.g. Demo Unit',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                  if (linkedSkuCount > 0) ...[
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
                              '$linkedSkuCount item(s) under "$currentSubCategory" will automatically update to the new sub-category name.',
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
              onPressed: isSaving ? null : () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: InvPalette.primaryIndigo,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
              ),
              icon: isSaving
                  ? const SizedBox(
                width: 15,
                height: 15,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
                  : const Icon(Icons.check_rounded, size: 17),
              label: Text(isSaving ? 'Saving...' : 'Save'),
              onPressed: isSaving
                  ? null
                  : () async {
                if (!formKey.currentState!.validate()) return;
                setDialogState(() => isSaving = true);

                final newSubName = subCtrl.text.trim();
                final res = await _service.renameSubCategory(
                  categoryName: category.name,
                  oldSubCategoryName: currentSubCategory,
                  newSubCategoryName: newSubName,
                );

                if (!ctx.mounted) return;
                if (res.success) {
                  if (res.updatedSubName != null &&
                      _openedSubCategory != null &&
                      _openedSubCategory!.trim().toLowerCase() ==
                          currentSubCategory.trim().toLowerCase() &&
                      mounted) {
                    setState(
                          () => _openedSubCategory = res.updatedSubName,
                    );
                  }
                  await ErpConfirmPopup.popAndShow(
                    ctx,
                    title: 'Sub-Category Updated!',
                    message: res.message,
                    isSuccess: true,
                    details: {
                      'Parent Category': category.name,
                      'Previous Name': currentSubCategory,
                      'New Name': res.updatedSubName ?? newSubName,
                    },
                  );
                } else {
                  setDialogState(() => isSaving = false);
                  await ErpConfirmPopup.show(
                    ctx,
                    title: 'Update Failed',
                    message: res.message,
                    isSuccess: false,
                  );
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatMini(
      InvPalette palette,
      String label,
      String value, {
        Color? valueColor,
      }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            color: palette.textSecondary,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w800,
            color: valueColor ?? palette.textPrimary,
          ),
        ),
      ],
    );
  }
}