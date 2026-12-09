import 'package:flutter/material.dart';
import '../../06_inventory_module/theme/inventory_theme.dart';

// Inventory Module ki exact Bento UI theme aur components reuse karne ke liye
export '../../06_inventory_module/theme/inventory_theme.dart';

/// Shared Pagination Bar (Exact Inventory Module style)
class PurchasePaginationBar extends StatelessWidget {
  final InvPalette palette;
  final String itemLabel;
  final int safePage;
  final int totalPages;
  final int startIndex;
  final int endIndex;
  final int totalItems;
  final int rowsPerPage;
  final ValueChanged<int> onPageChanged;
  final ValueChanged<int> onRowsPerPageChanged;

  const PurchasePaginationBar({
    super.key,
    required this.palette,
    required this.itemLabel,
    required this.safePage,
    required this.totalPages,
    required this.startIndex,
    required this.endIndex,
    required this.totalItems,
    required this.rowsPerPage,
    required this.onPageChanged,
    required this.onRowsPerPageChanged,
  });

  @override
  Widget build(BuildContext context) {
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
              ...List.generate(totalPages, (index) {
                final bool isActive = index == safePage;
                return InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => onPageChanged(index),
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
                      '${index + 1}',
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
}