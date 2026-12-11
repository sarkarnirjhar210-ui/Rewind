import 'dart:ui';
import 'package:flutter/material.dart';

class RewindStyle {
  // User's custom default warm stone-grey / taupe accent (Hue 8°, Sat 9%, Bri 65%)
  static const double defaultAccentHue = 8.0;
  static const double defaultAccentSaturation = 0.09;
  static const double defaultAccentValue = 0.65;

  static Color defaultAccentColor() => HSVColor.fromAHSV(
        1.0,
        defaultAccentHue,
        defaultAccentSaturation,
        defaultAccentValue,
      ).toColor();

  static const double cornerRadius = 10.0;
  static const double topHeaderHeight = 56.0;
}

class RewindThemePalette {
  final bool isLight;
  final Color accentPrimary;
  final Color accentHighlight;
  final Color accentReadable;
  final Color onAccent;
  final Color canvasBg;
  final Color sidebarBg;
  final Color cardBg;
  final Color secondaryCardBg;
  final Color chipBg;
  final Color border;
  final Color divider;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;

  const RewindThemePalette({
    required this.isLight,
    required this.accentPrimary,
    required this.accentHighlight,
    required this.accentReadable,
    required this.onAccent,
    required this.canvasBg,
    required this.sidebarBg,
    required this.cardBg,
    required this.secondaryCardBg,
    required this.chipBg,
    required this.border,
    required this.divider,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
  });

  factory RewindThemePalette.from({
    required bool isLight,
    required Color accent,
  }) {
    final lum = accent.computeLuminance();
    final onAccent = lum > 0.38 ? const Color(0xFF141418) : Colors.white;
    final hsv = HSVColor.fromColor(accent);
    final highlight = hsv
        .withValue((hsv.value + 0.12).clamp(0.0, 1.0))
        .withSaturation((hsv.saturation * 0.92).clamp(0.0, 1.0))
        .toColor();
    final readable = isLight
        ? hsv.withValue(hsv.value.clamp(0.25, 0.62)).toColor()
        : hsv.withValue(hsv.value.clamp(0.62, 0.98)).toColor();

    if (isLight) {
      return RewindThemePalette(
        isLight: true,
        accentPrimary: accent,
        accentHighlight: highlight,
        accentReadable: readable,
        onAccent: onAccent,
        canvasBg: const Color(0xFFF3F3F6),
        sidebarBg: const Color(0xFFEAEAEF),
        cardBg: Colors.white,
        secondaryCardBg: const Color(0xFFF7F7FA),
        chipBg: const Color(0xFFE4E4EA),
        border: Colors.black.withOpacity(0.09),
        divider: Colors.black.withOpacity(0.08),
        textPrimary: const Color(0xFF141418),
        textSecondary: const Color(0xFF52525B),
        textMuted: const Color(0xFF71717A),
      );
    }

    return RewindThemePalette(
      isLight: false,
      accentPrimary: accent,
      accentHighlight: highlight,
      accentReadable: readable,
      onAccent: onAccent,
      canvasBg: const Color(0xFF0E0E12),
      sidebarBg: const Color(0xFF14141A),
      cardBg: const Color(0xFF1A1A22),
      secondaryCardBg: const Color(0xFF21212B),
      chipBg: const Color(0xFF24242E),
      border: Colors.white.withOpacity(0.08),
      divider: Colors.white.withOpacity(0.08),
      textPrimary: const Color(0xFFF4F4F6),
      textSecondary: const Color(0xFFA1A1AA),
      textMuted: const Color(0xFF71717A),
    );
  }
}

/// Translucent Liquid Glass container matching Rewind's iPadOS design language.
class RewindGlassBox extends StatelessWidget {
  final Widget child;
  final double borderRadius;
  final bool enabled;
  final Color? fallbackColor;
  final EdgeInsetsGeometry? padding;

  const RewindGlassBox({
    super.key,
    required this.child,
    this.borderRadius = 12,
    this.enabled = true,
    this.fallbackColor,
    this.padding,
  });

  @override
  Widget build(BuildContext context) {
    final bg = fallbackColor ?? const Color(0xCC181820);
    if (!enabled) {
      return Container(
        padding: padding,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(borderRadius),
          border: Border.all(color: Colors.white.withOpacity(0.12), width: 1),
        ),
        child: child,
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: bg.withOpacity(0.72),
            borderRadius: BorderRadius.circular(borderRadius),
            border: Border.all(color: Colors.white.withOpacity(0.14), width: 1),
          ),
          child: child,
        ),
      ),
    );
  }
}

/// Rewind's signature 1.45:1 cassette logo rendered natively via CustomPainter.
class RewindCassetteLogo extends StatelessWidget {
  final double height;
  final Color accentColor;

  const RewindCassetteLogo({
    super.key,
    this.height = 24,
    required this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(height * 1.45, height),
      painter: _CassettePainter(accentColor: accentColor),
    );
  }
}

class _CassettePainter extends CustomPainter {
  final Color accentColor;
  _CassettePainter({required this.accentColor});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final outerRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, 0, w, h),
      Radius.circular(h * 0.16),
    );
    final bodyPaint = Paint()..color = accentColor;
    canvas.drawRRect(outerRect, bodyPaint);

    // Inner dark label window
    final winRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.10, h * 0.14, w * 0.80, h * 0.56),
      Radius.circular(h * 0.10),
    );
    canvas.drawRRect(winRect, Paint()..color = const Color(0xFF141419));

    // Left reel (rewind icon tint) & right reel
    final reelY = h * 0.42;
    final reelR = h * 0.16;
    canvas.drawCircle(
      Offset(w * 0.31, reelY),
      reelR,
      Paint()..color = accentColor,
    );
    canvas.drawCircle(
      Offset(w * 0.31, reelY),
      reelR * 0.42,
      Paint()..color = const Color(0xFF141419),
    );

    canvas.drawCircle(
      Offset(w * 0.69, reelY),
      reelR,
      Paint()..color = Colors.white.withOpacity(0.92),
    );
    canvas.drawCircle(
      Offset(w * 0.69, reelY),
      reelR * 0.42,
      Paint()..color = const Color(0xFF141419),
    );

    // Bottom trapezoid tape housing cutout
    final trap = Path()
      ..moveTo(w * 0.24, h)
      ..lineTo(w * 0.31, h * 0.78)
      ..lineTo(w * 0.69, h * 0.78)
      ..lineTo(w * 0.76, h)
      ..close();
    canvas.drawPath(trap, Paint()..color = const Color(0xFF141419));
  }

  @override
  bool shouldRepaint(covariant _CassettePainter oldDelegate) =>
      oldDelegate.accentColor != accentColor;
}
