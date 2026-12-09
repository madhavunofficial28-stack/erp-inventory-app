import 'dart:async';
import 'package:flutter/material.dart';

class ErpConfirmPopup {
  /// Shows an animated confirmation popup with a live-drawing checkmark (or cross for error).
  /// Safe to call right after closing a form dialog if you pass the parent context
  /// or use `showAfterPop(...)`.
  static Future<void> show(
      BuildContext context, {
        required String title,
        required String message,
        bool isSuccess = true,
        Map<String, String>? details,
        String buttonLabel = 'Done',
        Duration? autoCloseAfter,
      }) async {
    if (!context.mounted) return;

    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: title,
      barrierColor: Colors.black.withValues(alpha: 0.42),
      transitionDuration: const Duration(milliseconds: 280),
      pageBuilder: (dialogCtx, _, __) {
        return _AnimatedConfirmDialog(
          title: title,
          message: message,
          isSuccess: isSuccess,
          details: details,
          buttonLabel: buttonLabel,
          autoCloseAfter: autoCloseAfter,
        );
      },
      transitionBuilder: (ctx, anim, _, child) {
        final scaleAnim = CurvedAnimation(
          parent: anim,
          curve: Curves.easeOutBack,
          reverseCurve: Curves.easeInCubic,
        );
        final fadeAnim = CurvedAnimation(
          parent: anim,
          curve: Curves.easeOut,
        );
        return FadeTransition(
          opacity: fadeAnim,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.82, end: 1.0).animate(scaleAnim),
            child: child,
          ),
        );
      },
    );
  }

  /// Helper for Form Modals: closes the current dialog and immediately opens
  /// the animated confirmation popup using the root navigator's context.
  static Future<void> popAndShow(
      BuildContext dialogContext, {
        required String title,
        required String message,
        bool isSuccess = true,
        Map<String, String>? details,
        String buttonLabel = 'Done',
        Duration? autoCloseAfter,
      }) async {
    final rootNav = Navigator.of(dialogContext, rootNavigator: true);
    if (Navigator.canPop(dialogContext)) {
      Navigator.pop(dialogContext);
    }
    await Future<void>.delayed(const Duration(milliseconds: 80));
    if (!rootNav.mounted) return;
    await show(
      rootNav.context,
      title: title,
      message: message,
      isSuccess: isSuccess,
      details: details,
      buttonLabel: buttonLabel,
      autoCloseAfter: autoCloseAfter,
    );
  }
}

class _AnimatedConfirmDialog extends StatefulWidget {
  final String title;
  final String message;
  final bool isSuccess;
  final Map<String, String>? details;
  final String buttonLabel;
  final Duration? autoCloseAfter;

  const _AnimatedConfirmDialog({
    required this.title,
    required this.message,
    required this.isSuccess,
    this.details,
    required this.buttonLabel,
    this.autoCloseAfter,
  });

  @override
  State<_AnimatedConfirmDialog> createState() => _AnimatedConfirmDialogState();
}

class _AnimatedConfirmDialogState extends State<_AnimatedConfirmDialog>
    with TickerProviderStateMixin {
  late final AnimationController _iconCtrl;
  late final Animation<double> _circleScale;
  late final Animation<double> _strokeProgress;
  late final Animation<double> _rippleProgress;
  Timer? _autoCloseTimer;

  @override
  void initState() {
    super.initState();

    _iconCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 850),
    );

    _circleScale = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween(begin: 0.0, end: 1.12)
            .chain(CurveTween(curve: Curves.easeOutCubic)),
        weight: 55,
      ),
      TweenSequenceItem(
        tween: Tween(begin: 1.12, end: 1.0)
            .chain(CurveTween(curve: Curves.easeInOut)),
        weight: 45,
      ),
    ]).animate(
      CurvedAnimation(parent: _iconCtrl, curve: const Interval(0.0, 0.55)),
    );

    _strokeProgress = CurvedAnimation(
      parent: _iconCtrl,
      curve: const Interval(0.35, 0.85, curve: Curves.easeOutCubic),
    );

    _rippleProgress = CurvedAnimation(
      parent: _iconCtrl,
      curve: const Interval(0.25, 1.0, curve: Curves.easeOut),
    );

    _iconCtrl.forward();

    if (widget.autoCloseAfter != null) {
      _autoCloseTimer = Timer(widget.autoCloseAfter!, () {
        if (mounted && Navigator.canPop(context)) {
          Navigator.pop(context);
        }
      });
    }
  }

  @override
  void dispose() {
    _autoCloseTimer?.cancel();
    _iconCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final Color cardBg = isDark ? const Color(0xFF15261D) : Colors.white;
    final Color elevatedBg =
    isDark ? const Color(0xFF1D3327) : const Color(0xFFF6F9F7);
    final Color borderColor =
    isDark ? const Color(0xFF2B4738) : const Color(0xFFE2EAE5);
    final Color textPrimary = isDark ? Colors.white : const Color(0xFF0F172A);
    final Color textSecondary =
    isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569);

    final Color accent = widget.isSuccess
        ? const Color(0xFF059669)
        : const Color(0xFFDC2626);
    final Color softBg = accent.withValues(alpha: isDark ? 0.18 : 0.11);

    final details = widget.details;

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Material(
          color: Colors.transparent,
          child: Container(
            width: 400,
            padding: const EdgeInsets.fromLTRB(24, 28, 24, 22),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: borderColor),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.20),
                  blurRadius: 32,
                  offset: const Offset(0, 14),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Animated Ripple + Circle + Live-Drawn Checkmark / Cross
                SizedBox(
                  width: 96,
                  height: 96,
                  child: AnimatedBuilder(
                    animation: _iconCtrl,
                    builder: (_, __) {
                      final rippleVal = _rippleProgress.value;
                      return Stack(
                        alignment: Alignment.center,
                        children: [
                          // Expanding outer ripple ring
                          Opacity(
                            opacity: (1.0 - rippleVal).clamp(0.0, 1.0) * 0.45,
                            child: Transform.scale(
                              scale: 0.75 + (rippleVal * 0.65),
                              child: Container(
                                width: 72,
                                height: 72,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(color: accent, width: 2.5),
                                ),
                              ),
                            ),
                          ),
                          // Main popping circle
                          Transform.scale(
                            scale: _circleScale.value,
                            child: Container(
                              width: 72,
                              height: 72,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: softBg,
                                border: Border.all(
                                  color: accent.withValues(alpha: 0.35),
                                  width: 2,
                                ),
                              ),
                              child: Center(
                                child: Container(
                                  width: 54,
                                  height: 54,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: accent,
                                    boxShadow: [
                                      BoxShadow(
                                        color: accent.withValues(alpha: 0.35),
                                        blurRadius: 14,
                                        offset: const Offset(0, 4),
                                      ),
                                    ],
                                  ),
                                  child: CustomPaint(
                                    painter: _AnimatedMarkPainter(
                                      progress: _strokeProgress.value,
                                      isSuccess: widget.isSuccess,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
                const SizedBox(height: 16),

                // Title
                Text(
                  widget.title,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 18.5,
                    fontWeight: FontWeight.w800,
                    color: textPrimary,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 6),

                // Subtitle / Message
                Text(
                  widget.message,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: textSecondary,
                    height: 1.4,
                  ),
                ),

                // Optional Summary Details Card
                if (details != null && details.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 11,
                    ),
                    decoration: BoxDecoration(
                      color: elevatedBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: borderColor),
                    ),
                    child: Column(
                      children: details.entries.map((entry) {
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 3.5),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                entry.key,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: textSecondary,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Flexible(
                                child: Text(
                                  entry.value,
                                  textAlign: TextAlign.right,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w800,
                                    color: textPrimary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ],

                const SizedBox(height: 20),

                // Confirm / Done Button
                SizedBox(
                  width: double.infinity,
                  height: 42,
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(context),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: accent,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: Text(
                      widget.buttonLabel,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Draws a smooth animated checkmark (✓) or cross (✕) using PathMetrics.
class _AnimatedMarkPainter extends CustomPainter {
  final double progress;
  final bool isSuccess;
  final Color color;

  _AnimatedMarkPainter({
    required this.progress,
    required this.isSuccess,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0) return;

    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final w = size.width;
    final h = size.height;

    if (isSuccess) {
      final path = Path()
        ..moveTo(w * 0.27, h * 0.52)
        ..lineTo(w * 0.44, h * 0.68)
        ..lineTo(w * 0.74, h * 0.34);

      for (final metric in path.computeMetrics()) {
        final extract = metric.extractPath(0, metric.length * progress);
        canvas.drawPath(extract, paint);
      }
    } else {
      final line1 = Path()
        ..moveTo(w * 0.32, h * 0.32)
        ..lineTo(w * 0.68, h * 0.68);
      final line2 = Path()
        ..moveTo(w * 0.68, h * 0.32)
        ..lineTo(w * 0.32, h * 0.68);

      final p1 = (progress * 2).clamp(0.0, 1.0);
      final p2 = ((progress - 0.5) * 2).clamp(0.0, 1.0);

      for (final m in line1.computeMetrics()) {
        canvas.drawPath(m.extractPath(0, m.length * p1), paint);
      }
      if (p2 > 0) {
        for (final m in line2.computeMetrics()) {
          canvas.drawPath(m.extractPath(0, m.length * p2), paint);
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _AnimatedMarkPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.isSuccess != isSuccess;
  }
}