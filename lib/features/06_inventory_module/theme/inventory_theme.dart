import 'package:flutter/material.dart';
import '../models/inventory_models.dart';
import 'erp_theme.dart';

export 'erp_theme.dart';

class InvPalette {
  // Brand & Semantic accents mapped to ErpColors
  static const Color primaryIndigo = ErpColors.teal;
  static const Color primaryIndigoSoft = ErpColors.emeraldSoft;
  static const Color accentCobalt = ErpColors.blue;
  static const Color accentTeal = ErpColors.emerald;

  static const Color emeraldText = ErpColors.emerald;
  static const Color amberText = ErpColors.amber;
  static const Color roseText = ErpColors.red;
  static const Color roseBorder = Color(0xFFFCA5A5);

  final bool isDark;
  final Color canvasBg;
  final Color cardBg;
  final Color cardElevated;
  final Color glassHeader;
  final Color border;
  final Color borderStrong;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;

  final Color emeraldPillBg;
  final Color emeraldPillText;
  final Color amberPillBg;
  final Color amberPillText;
  final Color rosePillBg;
  final Color rosePillText;

  const InvPalette._({
    required this.isDark,
    required this.canvasBg,
    required this.cardBg,
    required this.cardElevated,
    required this.glassHeader,
    required this.border,
    required this.borderStrong,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.emeraldPillBg,
    required this.emeraldPillText,
    required this.amberPillBg,
    required this.amberPillText,
    required this.rosePillBg,
    required this.rosePillText,
  });

  /// Supports `InvPalette(isDark: _isDarkMode)` in InventoryService
  factory InvPalette({required bool isDark}) => isDark ? dark : light;

  /// Light Mode — 100% synced with ErpColors & ErpTheme
  static const InvPalette light = InvPalette._(
    isDark: false,
    canvasBg: ErpColors.canvas,
    cardBg: ErpColors.surface,
    cardElevated: ErpColors.softSurface,
    glassHeader: ErpColors.surface,
    border: ErpColors.border,
    borderStrong: ErpColors.borderWarm,
    textPrimary: ErpColors.textPrimary,
    textSecondary: ErpColors.textSecondary,
    textMuted: ErpColors.textMuted,
    emeraldPillBg: ErpColors.emeraldSoft,
    emeraldPillText: ErpColors.emeraldDeep,
    amberPillBg: ErpColors.amberSoft,
    amberPillText: ErpColors.amber,
    rosePillBg: ErpColors.redSoft,
    rosePillText: ErpColors.red,
  );

  /// Dark Mode — Deep Emerald Sidebar tone (ErpColors.sidebar)
  static const InvPalette dark = InvPalette._(
    isDark: true,
    canvasBg: Color(0xFF0B1410),
    cardBg: ErpColors.sidebar,
    cardElevated: Color(0xFF1A3024),
    glassHeader: ErpColors.sidebar,
    border: Color(0xFF243E30),
    borderStrong: Color(0xFF2F503E),
    textPrimary: Color(0xFFF8FAFC),
    textSecondary: Color(0xFF94A3B8),
    textMuted: Color(0xFF64748B),
    emeraldPillBg: Color(0xFF064E3B),
    emeraldPillText: ErpColors.mint,
    amberPillBg: Color(0xFF451A03),
    amberPillText: ErpColors.amberBright,
    rosePillBg: Color(0xFF4C0519),
    rosePillText: Color(0xFFFDA4AF),
  );
}

/// Bento Card using ErpRadius.card (22px), 1px border & soft elevation
class BentoCard extends StatelessWidget {
  final InvPalette palette;
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? accentBorderColor;
  final Color? topStripeColor;

  const BentoCard({
    super.key,
    required this.palette,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.onTap,
    this.accentBorderColor,
    this.topStripeColor,
  });

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(ErpRadius.card);

    final Widget content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (topStripeColor != null)
          Container(height: 3.5, color: topStripeColor),
        Padding(padding: padding, child: child),
      ],
    );

    return Container(
      decoration: BoxDecoration(
        color: palette.cardBg,
        borderRadius: radius,
        border: Border.all(
          color: accentBorderColor ?? palette.border,
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: palette.isDark ? 0.22 : 0.04),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: onTap != null
            ? Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: radius,
            child: content,
          ),
        )
            : content,
      ),
    );
  }
}

/// Pill Status Badge using ErpRadius.pill
class GlowingStatusBadge extends StatelessWidget {
  final String label;
  final Color textColor;
  final Color bgColor;

  const GlowingStatusBadge({
    super.key,
    required this.label,
    required this.textColor,
    required this.bgColor,
  });

  factory GlowingStatusBadge.fromHealth(
      StockHealth health,
      InvPalette palette,
      ) {
    final name = health.name.toLowerCase();
    if (name.contains('out')) {
      return GlowingStatusBadge(
        label: 'Out of Stock',
        textColor: palette.rosePillText,
        bgColor: palette.rosePillBg,
      );
    }
    if (name.contains('low')) {
      return GlowingStatusBadge(
        label: 'Low Stock',
        textColor: palette.amberPillText,
        bgColor: palette.amberPillBg,
      );
    }
    return GlowingStatusBadge(
      label: 'In Stock',
      textColor: palette.emeraldPillText,
      bgColor: palette.emeraldPillBg,
    );
  }

  factory GlowingStatusBadge.fromTxnType(
      TxnType type,
      InvPalette palette,
      ) {
    final name = type.name.toLowerCase();
    if (name.contains('inward') || name.contains('grn')) {
      return GlowingStatusBadge(
        label: 'GRN Inward',
        textColor: palette.emeraldPillText,
        bgColor: palette.emeraldPillBg,
      );
    }
    if (name.contains('issue') || name.contains('out')) {
      return GlowingStatusBadge(
        label: 'Material Issue',
        textColor: palette.rosePillText,
        bgColor: palette.rosePillBg,
      );
    }
    if (name.contains('transfer')) {
      return const GlowingStatusBadge(
        label: 'Stock Transfer',
        textColor: ErpColors.sky,
        bgColor: ErpColors.skySoft,
      );
    }
    if (name.contains('adjust')) {
      return GlowingStatusBadge(
        label: 'Adjustment',
        textColor: palette.amberPillText,
        bgColor: palette.amberPillBg,
      );
    }
    return GlowingStatusBadge(
      label: type.name.toUpperCase(),
      textColor: InvPalette.primaryIndigo,
      bgColor: InvPalette.primaryIndigoSoft,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4.5),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(ErpRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: textColor,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: textColor,
            ),
          ),
        ],
      ),
    );
  }
}

/// Warehouse + Bin Tag using ErpColors.softSurface & ErpRadius.sm
class BinLocationTag extends StatelessWidget {
  final String warehouseName;
  final String binCode;
  final InvPalette palette;

  const BinLocationTag({
    super.key,
    required this.warehouseName,
    required this.binCode,
    required this.palette,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4.5),
      decoration: BoxDecoration(
        color: palette.cardElevated,
        borderRadius: BorderRadius.circular(ErpRadius.sm),
        border: Border.all(color: palette.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.warehouse_outlined,
            size: 13,
            color: palette.textSecondary,
          ),
          const SizedBox(width: 5),
          Text(
            '$warehouseName • $binCode',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: palette.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

/// Indian Rupee (₹) & DateTime Formatting Helpers
abstract final class InvFormatters {
  static String formatInrFull(double value) {
    final bool isNeg = value < 0;
    final int rounded = value.abs().round();
    final String str = rounded.toString();
    if (str.length <= 3) return '${isNeg ? '-' : ''}₹$str';

    final String last3 = str.substring(str.length - 3);
    String rest = str.substring(0, str.length - 3);
    final List<String> groups = [];
    while (rest.length > 2) {
      groups.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) groups.insert(0, rest);
    return '${isNeg ? '-' : ''}₹${groups.join(',')},$last3';
  }

  static String formatInrCompact(double value) {
    final double absVal = value.abs();
    final String sign = value < 0 ? '-' : '';
    if (absVal >= 10000000) {
      return '$sign₹${(absVal / 10000000).toStringAsFixed(2)}Cr';
    }
    if (absVal >= 100000) {
      return '$sign₹${(absVal / 100000).toStringAsFixed(2)}L';
    }
    if (absVal >= 1000) {
      return '$sign₹${(absVal / 1000).toStringAsFixed(1)}K';
    }
    return '$sign₹${absVal.toStringAsFixed(0)}';
  }

  static String formatDateTime(DateTime dt) {
    final local = dt.isUtc ? dt.toLocal() : dt;
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final int hour12 = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final String amPm = local.hour >= 12 ? 'PM' : 'AM';
    final String min = local.minute.toString().padLeft(2, '0');
    return '${local.day.toString().padLeft(2, '0')} ${months[local.month - 1]} ${local.year}, $hour12:$min $amPm';
  }
}