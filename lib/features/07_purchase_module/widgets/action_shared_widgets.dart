import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/purchase_models.dart';
import '../services/purchase_service.dart';
import '../theme/purchase_theme.dart';

/// Shared dialogs, buttons, chips & date formatting used by both
/// InventoryActionScreen and AccountsActionScreen.
abstract final class ActionSharedWidgets {
  static const List<String> months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  static String formatDate(DateTime? dt) {
    if (dt == null) return '—';
    return '${dt.day.toString().padLeft(2, '0')} ${months[dt.month - 1]} ${dt.year}';
  }

  static VendorModel? findVendorByName(
      PurchaseService purchaseService,
      String name,
      ) {
    final target = name.trim().toLowerCase();
    for (final v in purchaseService.vendors) {
      if (v.name.trim().toLowerCase() == target) {
        return v;
      }
    }
    return null;
  }

  static Widget buildDetailRow(
      InvPalette palette,
      String label,
      String value,
      ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: palette.textSecondary,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value.isEmpty ? '—' : value,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            color: palette.textPrimary,
          ),
        ),
      ],
    );
  }

  static Widget buildTabChip({
    required String label,
    required bool active,
    required InvPalette palette,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: active ? InvPalette.primaryIndigo : palette.cardElevated,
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
            color: active ? Colors.white : palette.textPrimary,
          ),
        ),
      ),
    );
  }

  static Widget buildAttachButton({
    required BuildContext context,
    required InvPalette palette,
    required PurchaseOrderModel order,
    required PurchaseService purchaseService,
    bool compact = false,
  }) {
    final bool isOnline = order.purchaseMode == PurchaseMode.online;

    return OutlinedButton.icon(
      onPressed: () => showAttachmentDialog(
        context: context,
        palette: palette,
        order: order,
        purchaseService: purchaseService,
      ),
      icon: Icon(
        isOnline ? Icons.link_rounded : Icons.attach_file_rounded,
        size: 14,
        color: InvPalette.primaryIndigo,
      ),
      label: Text(
        compact
            ? (isOnline ? 'Link' : 'Vendor')
            : (isOnline ? 'Online Link' : 'Vendor Info'),
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: InvPalette.primaryIndigo,
        ),
      ),
      style: OutlinedButton.styleFrom(
        backgroundColor: InvPalette.primaryIndigoSoft,
        side: BorderSide(
          color: InvPalette.primaryIndigo.withValues(alpha: 0.35),
        ),
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 10 : 11,
          vertical: compact ? 6 : 8,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
        ),
      ),
    );
  }

  static Widget buildInlineRejectionLink({
    required InvPalette palette,
    required String text,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 165),
            child: Text(
              text,
              overflow: TextOverflow.ellipsis,
              maxLines: 1,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: palette.rosePillText,
                decoration: TextDecoration.underline,
              ),
            ),
          ),
          const SizedBox(width: 4),
          Icon(
            Icons.info_outline_rounded,
            size: 13,
            color: palette.rosePillText,
          ),
        ],
      ),
    );
  }

  static Widget buildMobileRejectionBanner({
    required InvPalette palette,
    required String text,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: palette.rosePillBg,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                text,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: palette.rosePillText,
                ),
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              size: 16,
              color: palette.rosePillText,
            ),
          ],
        ),
      ),
    );
  }

  /// Shared Vendor Info (Offline) / Online Link Popup
  static void showAttachmentDialog({
    required BuildContext context,
    required InvPalette palette,
    required PurchaseOrderModel order,
    required PurchaseService purchaseService,
  }) {
    final bool isOnline = order.purchaseMode == PurchaseMode.online;
    final VendorModel? vendor = isOnline
        ? null
        : findVendorByName(purchaseService, order.companyOrStoreName);

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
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
                    child: Icon(
                      isOnline
                          ? Icons.link_rounded
                          : Icons.storefront_outlined,
                      color: InvPalette.primaryIndigo,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      isOnline
                          ? 'Online Purchase Details'
                          : 'Vendor Details (Offline Store)',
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
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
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
                        '${order.poNumber}  •  ${order.productName}',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: palette.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'SKU: ${order.skuCode}  •  Qty: ${order.quantity} ${order.uom}',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: palette.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                if (isOnline) ...[
                  buildDetailRow(
                    palette,
                    'Company / Store Name',
                    order.companyOrStoreName,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Product Link',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: palette.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: palette.cardElevated,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: palette.border),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: SelectableText(
                            order.productLink.isEmpty ? '—' : order.productLink,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: InvPalette.accentCobalt,
                            ),
                          ),
                        ),
                        if (order.productLink.isNotEmpty)
                          IconButton(
                            tooltip: 'Copy Link',
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(
                              Icons.copy_rounded,
                              size: 16,
                              color: InvPalette.primaryIndigo,
                            ),
                            onPressed: () {
                              Clipboard.setData(
                                ClipboardData(text: order.productLink),
                              );
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Product link copied!'),
                                  backgroundColor: InvPalette.emeraldText,
                                ),
                              );
                            },
                          ),
                      ],
                    ),
                  ),
                ] else ...[
                  buildDetailRow(
                    palette,
                    'Vendor Name',
                    vendor != null
                        ? '${vendor.name} (${vendor.vendorCode})'
                        : order.companyOrStoreName,
                  ),
                  if (vendor != null) ...[
                    const SizedBox(height: 10),
                    buildDetailRow(
                      palette,
                      'Contact Person',
                      vendor.contactPerson,
                    ),
                    const SizedBox(height: 10),
                    buildDetailRow(palette, 'Phone', vendor.phone),
                    if (vendor.email.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      buildDetailRow(palette, 'Email', vendor.email),
                    ],
                    if (vendor.gstin.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      buildDetailRow(palette, 'GSTIN', vendor.gstin),
                    ],
                    const SizedBox(height: 10),
                    buildDetailRow(
                      palette,
                      'Pincode',
                      vendor.pincode.isNotEmpty ? vendor.pincode : '—',
                    ),
                    if (vendor.address.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      buildDetailRow(palette, 'Address', vendor.address),
                    ],
                  ] else ...[
                    const SizedBox(height: 10),
                    Text(
                      'Additional vendor details not found in Vendor Master.',
                      style: TextStyle(
                        fontSize: 12,
                        fontStyle: FontStyle.italic,
                        color: palette.textMuted,
                      ),
                    ),
                  ],
                ],
              ],
            ),
          ),
        ),
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: InvPalette.primaryIndigo,
              foregroundColor: Colors.white,
              elevation: 0,
            ),
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  /// Shared Rejection Details Popup
  static void showRejectionDetailsDialog({
    required BuildContext context,
    required InvPalette palette,
    required String title,
    required String headerTitle,
    String? headerSubtitle,
    required String rejectedFrom,
    required String rejectedBy,
    required DateTime? rejectionDate,
    required String rejectionReason,
  }) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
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
                      color: palette.rosePillBg,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      Icons.report_gmailerrorred_rounded,
                      color: palette.rosePillText,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      title,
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
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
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
                      headerTitle,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: palette.textPrimary,
                      ),
                    ),
                    if (headerSubtitle != null && headerSubtitle.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        headerSubtitle,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: palette.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: buildDetailRow(
                      palette,
                      'Rejected From',
                      rejectedFrom,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: buildDetailRow(
                      palette,
                      'Rejected By',
                      rejectedBy,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              buildDetailRow(
                palette,
                'Rejection Date',
                formatDate(rejectionDate),
              ),
              const SizedBox(height: 12),
              Text(
                'Rejection Reason',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: palette.textSecondary,
                ),
              ),
              const SizedBox(height: 6),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: palette.rosePillBg,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: palette.rosePillText.withValues(alpha: 0.3),
                  ),
                ),
                child: Text(
                  rejectionReason.isEmpty
                      ? 'No reason provided.'
                      : rejectionReason,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: palette.rosePillText,
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: InvPalette.primaryIndigo,
              foregroundColor: Colors.white,
              elevation: 0,
            ),
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }
}