import 'dart:ui';
import 'package:flutter/material.dart';

class RewindStyle {
  // User's OG warm taupe / stone-grey accent (Hue 8°, Sat 9%, Bri 65% ≈ #9E8E8A)
  static const double defaultAccentHue = 8.0;
  static const double defaultAccentSaturation = 0.09;
  static const double defaultAccentValue = 0.65;

  static Color defaultAccentColor() => HSVColor.fromAHSV(
        1.0,
        defaultAccentHue,
        defaultAccentSaturation,
        defaultAccentValue,
      ).toColor();

  static const double cornerRadius = 9.0;
  static const double topHeaderHeight = 46.0;
  static const double compactPadding = 12.0;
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
    final onAccent = lum > 0.36 ? const Color(0xFF141418) : Colors.white;
    final hsv = HSVColor.fromColor(accent);
    final highlight = hsv
        .withValue((hsv.value + 0.12).clamp(0.0, 1.0))
        .withSaturation((hsv.saturation * 0.92).clamp(0.0, 1.0))
        .toColor();
    final readable = isLight
        ? hsv.withValue(hsv.value.clamp(0.24, 0.58)).toColor()
        : hsv.withValue(hsv.value.clamp(0.64, 0.98)).toColor();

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

/// Builds a complete Material 3 ThemeData locked to RewindThemePalette so
/// Material's default pale blue/purple never leaks into controls, buttons,
/// switches, sliders, segmented controls, or menus.
ThemeData buildRewindThemeData({
  required bool isLight,
  required Color accent,
}) {
  final p = RewindThemePalette.from(isLight: isLight, accent: accent);
  final brightness = isLight ? Brightness.light : Brightness.dark;

  final colorScheme = ColorScheme(
    brightness: brightness,
    primary: p.accentPrimary,
    onPrimary: p.onAccent,
    primaryContainer: p.accentPrimary.withOpacity(isLight ? 0.18 : 0.28),
    onPrimaryContainer: p.textPrimary,
    secondary: p.accentPrimary,
    onSecondary: p.onAccent,
    secondaryContainer: p.accentPrimary,
    onSecondaryContainer: p.onAccent,
    tertiary: p.accentHighlight,
    onTertiary: p.onAccent,
    error: const Color(0xFFEF4444),
    onError: Colors.white,
    surface: p.cardBg,
    onSurface: p.textPrimary,
    surfaceContainerLowest: p.canvasBg,
    surfaceContainerLow: p.sidebarBg,
    surfaceContainer: p.cardBg,
    surfaceContainerHigh: p.secondaryCardBg,
    surfaceContainerHighest: p.chipBg,
    onSurfaceVariant: p.textSecondary,
    outline: p.border,
    outlineVariant: p.divider,
    shadow: Colors.black,
    scrim: Colors.black54,
    inverseSurface: p.textPrimary,
    onInverseSurface: p.canvasBg,
    inversePrimary: p.accentReadable,
  );

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: colorScheme,
    scaffoldBackgroundColor: p.canvasBg,
    canvasColor: p.cardBg,
    dividerColor: p.divider,
    visualDensity: VisualDensity.compact,
    splashColor: p.accentPrimary.withOpacity(0.14),
    highlightColor: p.accentPrimary.withOpacity(0.08),
    iconTheme: IconThemeData(color: p.textPrimary, size: 18),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: p.accentReadable,
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: p.accentPrimary,
        foregroundColor: p.onAccent,
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(RewindStyle.cornerRadius),
        ),
        textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: p.accentPrimary,
        foregroundColor: p.onAccent,
        elevation: 0,
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(RewindStyle.cornerRadius),
        ),
        textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: p.textPrimary,
        side: BorderSide(color: p.border),
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(RewindStyle.cornerRadius),
        ),
        textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        visualDensity: VisualDensity.compact,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        padding: WidgetStateProperty.all(
          const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        ),
        minimumSize: WidgetStateProperty.all(const Size(0, 32)),
        textStyle: WidgetStateProperty.all(
          const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return p.accentPrimary;
          return p.secondaryCardBg;
        }),
        foregroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return p.onAccent;
          return p.textSecondary;
        }),
        side: WidgetStateProperty.all(BorderSide(color: p.border, width: 1)),
        shape: WidgetStateProperty.all(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
      ),
    ),
    switchTheme: SwitchThemeData(
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      thumbColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return p.onAccent;
        return p.textSecondary;
      }),
      trackColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return p.accentPrimary;
        return p.chipBg;
      }),
      trackOutlineColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return Colors.transparent;
        return p.border;
      }),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: p.accentPrimary,
      inactiveTrackColor: p.chipBg,
      thumbColor: p.accentPrimary,
      overlayColor: p.accentPrimary.withOpacity(0.16),
      trackHeight: 3.0,
      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6.5),
      overlayShape: const RoundSliderOverlayShape(overlayRadius: 13.0),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: p.cardBg,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: p.border),
      ),
      textStyle: TextStyle(color: p.textPrimary, fontSize: 12.5),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.secondaryCardBg,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      hintStyle: TextStyle(color: p.textMuted, fontSize: 12.5),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: p.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: p.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: p.accentPrimary, width: 1.2),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: p.cardBg,
      contentTextStyle: TextStyle(color: p.textPrimary, fontSize: 12.5),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: p.border),
      ),
    ),
  );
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
    this.borderRadius = 11,
    this.enabled = true,
    this.fallbackColor,
    this.padding,
  });

  @override
  Widget build(BuildContext context) {
    final bg = fallbackColor ?? const Color(0xCC16161D);
    if (!enabled) {
      return Container(
        padding: padding,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(borderRadius),
          border: Border.all(color: Colors.white.withOpacity(0.11), width: 0.9),
        ),
        child: child,
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: bg.withOpacity(0.72),
            borderRadius: BorderRadius.circular(borderRadius),
            border: Border.all(color: Colors.white.withOpacity(0.13), width: 0.9),
          ),
          child: child,
        ),
      ),
    );
  }
}

/// Exact OG Rewind 1.45:1 cassette logo (cream shell, accent left reel with
/// double dark rewind triangles, dark charcoal right ring with hollow center,
/// and bottom trapezoid cutout).
class RewindCassetteLogo extends StatelessWidget {
  final double height;
  final Color accentColor;
  final bool showBackdrop;

  const RewindCassetteLogo({
    super.key,
    this.height = 24,
    required this.accentColor,
    this.showBackdrop = false,
  });

  @override
  Widget build(BuildContext context) {
    if (showBackdrop) {
      return Container(
        width: height,
        height: height,
        decoration: BoxDecoration(
          color: accentColor,
          borderRadius: BorderRadius.circular(height * 0.22),
        ),
        alignment: Alignment.center,
        child: CustomPaint(
          size: Size(height * 0.78, height * 0.54),
          painter: _OGCassettePainter(accentColor: accentColor),
        ),
      );
    }
    return CustomPaint(
      size: Size(height * 1.45, height),
      painter: _OGCassettePainter(accentColor: accentColor),
    );
  }
}

class _OGCassettePainter extends CustomPainter {
  final Color accentColor;
  _OGCassettePainter({required this.accentColor});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    const cream = Color(0xFFF7F5EE);
    const charcoal = Color(0xFF212121);

    // 1. Cream cassette outer shell
    final shellRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, 0, w, h),
      Radius.circular(h * 0.14),
    );
    canvas.drawRRect(shellRect, Paint()..color = cream);

    // Subtle edge definition so the cream shell stays crisp in Light Mode
    canvas.drawRRect(
      shellRect,
      Paint()
        ..color = charcoal.withOpacity(0.14)
        ..style = PaintingStyle.stroke
        ..strokeWidth = (h * 0.025).clamp(0.6, 1.5),
    );

    final reelY = h * 0.44;
    final reelR = h * 0.255;

    // 2. Left reel: solid accent/taupe circle + crisp double rewind triangles (◀◀)
    final leftCenter = Offset(w * 0.285, reelY);
    canvas.drawCircle(leftCenter, reelR, Paint()..color = accentColor);

    final triH = reelR * 0.66;
    final triW = reelR * 0.56;
    final triPaint = Paint()..color = charcoal;

    // First (left) rewind triangle
    final tri1 = Path()
      ..moveTo(leftCenter.dx - triW * 0.88, leftCenter.dy)
      ..lineTo(leftCenter.dx - triW * 0.02, leftCenter.dy - triH * 0.52)
      ..lineTo(leftCenter.dx - triW * 0.02, leftCenter.dy + triH * 0.52)
      ..close();
    canvas.drawPath(tri1, triPaint);

    // Second (right) rewind triangle
    final tri2 = Path()
      ..moveTo(leftCenter.dx - triW * 0.06, leftCenter.dy)
      ..lineTo(leftCenter.dx + triW * 0.80, leftCenter.dy - triH * 0.52)
      ..lineTo(leftCenter.dx + triW * 0.80, leftCenter.dy + triH * 0.52)
      ..close();
    canvas.drawPath(tri2, triPaint);

    // 3. Right reel: thick dark charcoal ring with cream center hole
    final rightCenter = Offset(w * 0.715, reelY);
    canvas.drawCircle(rightCenter, reelR, Paint()..color = charcoal);
    canvas.drawCircle(rightCenter, reelR * 0.41, Paint()..color = cream);

    // 4. Bottom dark charcoal trapezoid cutout
    final trap = Path()
      ..moveTo(w * 0.245, h)
      ..lineTo(w * 0.315, h * 0.77)
      ..lineTo(w * 0.685, h * 0.77)
      ..lineTo(w * 0.755, h)
      ..close();
    canvas.drawPath(trap, Paint()..color = charcoal);
  }

  @override
  bool shouldRepaint(covariant _OGCassettePainter oldDelegate) =>
      oldDelegate.accentColor != accentColor;
}
