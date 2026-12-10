import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../domain/format.dart';
import '../domain/stats.dart';
import 'pixel/pixel_border.dart';

/// Color tokens of the 8-bit Macera look (NES palette).
abstract final class MeskColors {
  static const Color bg = Color(0xFF000000);
  static const Color surface = Color(0xFF000000);
  static const Color surfaceRaised = Color(0xFF101010);

  /// Pixel frame of cards and controls.
  static const Color frame = Color(0xFFFCFCFC);
  static const Color frameMuted = Color(0xFF686868);

  /// Old name of [frame], kept until the frames are redrawn.
  static const Color surfaceBorder = frame;
  static const Color divider = frameMuted;
  static const Color navBg = bg;
  static const Color text = Color(0xFFFCFCFC);
  static const Color muted = Color(0xFFBCBCBC);
  static const Color faint = Color(0xFF8C8C8C);
  static const Color accent = Color(0xFFF8B800);
  static const Color accentHover = accent;
  static const Color onAccent = Color(0xFF000000);
  static const Color xp = Color(0xFF58D854);
  static const Color info = Color(0xFF3CBCFC);
  static const Color track = Color(0xFF1C2C1C);

  /// Heatmap tones, empty to brightest.
  static const Color heat0 = Color(0xFF141414);
  static const Color heat1 = Color(0xFF005800);
  static const Color heat2 = Color(0xFF00A800);
  static const Color heat3 = Color(0xFF58D854);
  static const Color heat4 = Color(0xFFB8F818);

  /// Fill of selected chips.
  static const Color chipSelected = surfaceRaised;

  /// Red-orange for destructive actions.
  static const Color danger = Color(0xFFF87858);

  /// [bg] at 88 % behind celebration cards.
  static const Color scrim = Color(0xE0000000);

  /// Dark gold of a resting skill's patina and certificate fine rules.
  static const Color rust = Color(0xFFAC7C00);

  /// Ground and ink of a certificate.
  static const Color paper = Color(0xFFFCE0A8);
  static const Color ink = Color(0xFF1C1C1C);

  /// Old name of [paper].
  static const Color parchment = paper;

  static const Color giltDeep = rust;
  static const Color giltShade = surfaceRaised;

  /// Mosaic tile of a stat: darker than [statColor] so the ornament on top
  /// stays readable.
  static Color statTile(Stat s) => switch (s) {
    Stat.zihin => const Color(0xFF0058F8),
    Stat.beden => const Color(0xFFE45C10),
    Stat.yaraticilik => const Color(0xFF6844FC),
    Stat.karizma => const Color(0xFFD800CC),
    Stat.denge => const Color(0xFF008888),
    Stat.irade => const Color(0xFFC84C0C),
  };
}

Color statColor(Stat s) => switch (s) {
  Stat.zihin => const Color(0xFF3CBCFC),
  Stat.beden => const Color(0xFFF87858),
  Stat.yaraticilik => const Color(0xFF9878F8),
  Stat.karizma => const Color(0xFFF878F8),
  Stat.denge => const Color(0xFF00E8D8),
  Stat.irade => const Color(0xFFFCA044),
};

/// Border of a selected chip.
const BorderSide meskSelectedChipSide = BorderSide(
  color: MeskColors.accent,
  width: 3,
);

/// The shared chip look, also set as the theme's `chipTheme`.
const ChipThemeData meskChipTheme = ChipThemeData(
  shape: PixelBorder(color: MeskColors.frameMuted),
  showCheckmark: false,
  backgroundColor: MeskColors.surface,
  selectedColor: MeskColors.chipSelected,
  side: BorderSide(color: MeskColors.frameMuted, width: 3),
  labelStyle: MeskType.body14,
  padding: EdgeInsets.symmetric(horizontal: 6),
);

/// The Hesapla slider: a square block thumb on a flat track, no tick marks.
final SliderThemeData meskSliderTheme = SliderThemeData(
  trackHeight: 6,
  activeTrackColor: MeskColors.accent,
  inactiveTrackColor: MeskColors.track,
  thumbColor: MeskColors.frame,
  overlayColor: Colors.transparent,
  trackShape: const RectangularSliderTrackShape(),
  thumbShape: const _BlockThumb(),
  tickMarkShape: SliderTickMarkShape.noTickMark,
  showValueIndicator: ShowValueIndicator.never,
  // The thumb's edge lines up with the content; 18 + 2 x 15 = 48 px tall.
  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 15),
);

/// An 18 px square slider thumb with a black core.
class _BlockThumb extends SliderComponentShape {
  const _BlockThumb();

  static const double size = 18;

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) =>
      const Size.square(size);

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) {
    final canvas = context.canvas;
    final rect = Rect.fromCenter(center: center, width: size, height: size);
    canvas
      ..drawRect(
        rect,
        Paint()
          ..color = MeskColors.frame
          ..isAntiAlias = false,
      )
      ..drawRect(
        rect.deflate(6),
        Paint()
          ..color = MeskColors.accent
          ..isAntiAlias = false,
      );
  }
}

/// Type scale: Pixelify Sans for titles, VT323 for text.
abstract final class MeskType {
  /// Pixelify Sans has no lira sign (₺), so its styles fall back to [mono].
  static const String pixel = 'PixelifySans';
  static const String mono = 'VT323';

  /// Old families, still bundled until the last screens are converted.
  static const String serif = 'CormorantGaramond';
  static const String sans = 'Manrope';

  static const TextStyle screenTitle = TextStyle(
    fontFamily: pixel,
    fontFamilyFallback: [mono],
    fontWeight: FontWeight.w700,
    fontSize: 32,
    height: 1.05,
    color: MeskColors.text,
  );
  static const TextStyle sectionTitle = TextStyle(
    fontFamily: pixel,
    fontFamilyFallback: [mono],
    fontWeight: FontWeight.w600,
    fontSize: 22,
    height: 1.1,
    color: MeskColors.text,
  );
  static const TextStyle bigNumber = TextStyle(
    fontFamily: pixel,
    fontFamilyFallback: [mono],
    fontWeight: FontWeight.w700,
    fontSize: 44,
    height: 0.95,
    color: MeskColors.text,
  );
  static const TextStyle levelNumber = TextStyle(
    fontFamily: pixel,
    fontFamilyFallback: [mono],
    fontWeight: FontWeight.w600,
    fontSize: 20,
    height: 1,
    color: MeskColors.text,
  );

  /// Not italic any more; the name is kept for its callers.
  static const TextStyle titleItalic = TextStyle(
    fontFamily: pixel,
    fontFamilyFallback: [mono],
    fontWeight: FontWeight.w400,
    fontSize: 18,
    color: MeskColors.text,
  );
  static const TextStyle body15 = TextStyle(
    fontFamily: mono,
    fontWeight: FontWeight.w400,
    fontSize: 21,
    color: MeskColors.text,
  );
  static const TextStyle body14 = TextStyle(
    fontFamily: mono,
    fontWeight: FontWeight.w400,
    fontSize: 20,
    color: MeskColors.text,
  );
  static const TextStyle caption = TextStyle(
    fontFamily: mono,
    fontWeight: FontWeight.w400,
    fontSize: 17,
    color: MeskColors.muted,
  );

  /// Small caps-style label; use [MeskLabel] so the text is upper-cased with
  /// [trUpper].
  static const TextStyle label = TextStyle(
    fontFamily: mono,
    fontWeight: FontWeight.w400,
    fontSize: 16,
    letterSpacing: 1,
    color: MeskColors.muted,
  );
}

/// A [MeskType.label] whose text is upper-cased the Turkish way.
class MeskLabel extends StatelessWidget {
  const MeskLabel(this.text, {super.key, this.color});

  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) => Text(
    trUpper(text),
    style: color == null
        ? MeskType.label
        : MeskType.label.copyWith(color: color),
  );
}

/// WCAG 2.x contrast ratio between two opaque colors (1..21).
double contrastRatio(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

ThemeData buildMeskTheme() {
  const scheme = ColorScheme.dark(
    primary: MeskColors.accent,
    onPrimary: MeskColors.onAccent,
    secondary: MeskColors.accentHover,
    onSecondary: MeskColors.onAccent,
    surface: MeskColors.surface,
    onSurface: MeskColors.text,
    onSurfaceVariant: MeskColors.muted,
    outline: MeskColors.surfaceBorder,
    outlineVariant: MeskColors.divider,
  );
  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    fontFamily: MeskType.mono,
    scaffoldBackgroundColor: MeskColors.bg,
    canvasColor: MeskColors.bg,
    dividerColor: MeskColors.divider,
    splashFactory: NoSplash.splashFactory,
  );
  return base.copyWith(
    textTheme: base.textTheme
        .apply(
          bodyColor: MeskColors.text,
          displayColor: MeskColors.text,
          fontFamily: MeskType.mono,
        )
        .copyWith(
          headlineLarge: MeskType.screenTitle,
          headlineMedium: MeskType.sectionTitle,
          titleMedium: MeskType.body15,
          bodyLarge: MeskType.body15,
          bodyMedium: MeskType.body14,
          bodySmall: MeskType.caption,
          labelLarge: MeskType.body14,
          labelSmall: MeskType.label,
        ),
    chipTheme: meskChipTheme,
    sliderTheme: meskSliderTheme,
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? MeskColors.onAccent
            : MeskColors.muted,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? MeskColors.accent
            : MeskColors.track,
      ),
      trackOutlineColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? MeskColors.frame
            : MeskColors.frameMuted,
      ),
      trackOutlineWidth: const WidgetStatePropertyAll(3),
      thumbIcon: const WidgetStatePropertyAll(null),
      overlayColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    checkboxTheme: CheckboxThemeData(
      shape: const PixelBorder(thickness: 0),
      side: const BorderSide(color: MeskColors.frame, width: 3),
      fillColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? MeskColors.accent
            : Colors.transparent,
      ),
      checkColor: const WidgetStatePropertyAll(MeskColors.onAccent),
      overlayColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    inputDecorationTheme: const InputDecorationTheme(
      filled: true,
      fillColor: MeskColors.surface,
      border: _PixelInputBorder(MeskColors.frameMuted),
      enabledBorder: _PixelInputBorder(MeskColors.frameMuted),
      focusedBorder: _PixelInputBorder(MeskColors.accent),
      errorBorder: _PixelInputBorder(MeskColors.danger),
      focusedErrorBorder: _PixelInputBorder(MeskColors.danger),
      disabledBorder: _PixelInputBorder(MeskColors.track),
      hintStyle: TextStyle(
        fontFamily: MeskType.mono,
        fontSize: 20,
        color: MeskColors.faint,
      ),
      labelStyle: TextStyle(
        fontFamily: MeskType.mono,
        fontSize: 20,
        color: MeskColors.muted,
      ),
      contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    ),
    dialogTheme: const DialogThemeData(
      backgroundColor: MeskColors.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: PixelBorder(),
      titleTextStyle: MeskType.sectionTitle,
      contentTextStyle: MeskType.body15,
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: MeskColors.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      modalElevation: 0,
      shape: _SheetTopRule(),
      clipBehavior: Clip.hardEdge,
      showDragHandle: false,
    ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: MeskColors.surfaceRaised,
      contentTextStyle: MeskType.body15,
      actionTextColor: MeskColors.accent,
      behavior: SnackBarBehavior.floating,
      elevation: 0,
      shape: PixelBorder(),
    ),
    datePickerTheme: DatePickerThemeData(
      backgroundColor: MeskColors.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: const PixelBorder(),
      headerBackgroundColor: MeskColors.surface,
      headerForegroundColor: MeskColors.text,
      headerHeadlineStyle: MeskType.sectionTitle,
      headerHelpStyle: MeskType.label,
      weekdayStyle: MeskType.caption,
      dayStyle: MeskType.body14,
      yearStyle: MeskType.body14,
      dayShape: const WidgetStatePropertyAll(PixelBorder(thickness: 0)),
      yearShape: const WidgetStatePropertyAll(PixelBorder(thickness: 0)),
      dayBackgroundColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? MeskColors.accent
            : Colors.transparent,
      ),
      dayForegroundColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? MeskColors.onAccent
            : s.contains(WidgetState.disabled)
            ? MeskColors.faint
            : MeskColors.text,
      ),
      yearBackgroundColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? MeskColors.accent
            : Colors.transparent,
      ),
      yearForegroundColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? MeskColors.onAccent
            : MeskColors.text,
      ),
      todayBackgroundColor: const WidgetStatePropertyAll(Colors.transparent),
      todayForegroundColor: const WidgetStatePropertyAll(MeskColors.accent),
      todayBorder: const BorderSide(color: MeskColors.accent, width: 2),
      dividerColor: MeskColors.frameMuted,
      rangePickerBackgroundColor: MeskColors.surface,
      cancelButtonStyle: TextButton.styleFrom(
        foregroundColor: MeskColors.accent,
        textStyle: MeskType.body15,
        minimumSize: const Size(44, 44),
        shape: const PixelBorder(thickness: 0),
      ),
      confirmButtonStyle: TextButton.styleFrom(
        foregroundColor: MeskColors.accent,
        textStyle: MeskType.body15,
        minimumSize: const Size(44, 44),
        shape: const PixelBorder(thickness: 0),
      ),
    ),
    timePickerTheme: const TimePickerThemeData(
      backgroundColor: MeskColors.surface,
      shape: PixelBorder(),
      hourMinuteShape: PixelBorder(color: MeskColors.frameMuted),
      dayPeriodShape: PixelBorder(color: MeskColors.frameMuted),
      dialBackgroundColor: MeskColors.surfaceRaised,
      helpTextStyle: MeskType.label,
    ),
    popupMenuTheme: const PopupMenuThemeData(
      color: MeskColors.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: PixelBorder(),
      textStyle: MeskType.body15,
    ),
    tooltipTheme: const TooltipThemeData(
      decoration: ShapeDecoration(
        color: MeskColors.surfaceRaised,
        shape: PixelBorder(color: MeskColors.frameMuted, thickness: 2),
      ),
      textStyle: MeskType.caption,
      padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    ),
    dividerTheme: const DividerThemeData(
      color: MeskColors.divider,
      thickness: 1,
      space: 1,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: MeskColors.bg,
      foregroundColor: MeskColors.text,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      shape: Border(bottom: BorderSide(color: MeskColors.frameMuted, width: 3)),
      titleTextStyle: MeskType.sectionTitle,
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: MeskColors.accent,
      linearTrackColor: MeskColors.track,
    ),
  );
}

/// The outline of a text field: a square pixel frame in the given color.
class _PixelInputBorder extends InputBorder {
  const _PixelInputBorder(this.color) : super(borderSide: BorderSide.none);

  final Color color;

  @override
  bool get isOutline => true;

  @override
  InputBorder copyWith({BorderSide? borderSide}) => this;

  @override
  EdgeInsetsGeometry get dimensions => const EdgeInsets.all(3);

  @override
  InputBorder scale(double t) => this;

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      PixelBorder(color: color).getInnerPath(rect);

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) =>
      PixelBorder(color: color).getOuterPath(rect);

  @override
  void paint(
    Canvas canvas,
    Rect rect, {
    double? gapStart,
    double gapExtent = 0,
    double gapPercentage = 0,
    TextDirection? textDirection,
  }) {
    final start = gapStart;
    if (start == null || gapPercentage <= 0) {
      PixelBorder(color: color).paint(canvas, rect);
      return;
    }
    // The floating label cuts a gap out of the top bar.
    final gap = Rect.fromLTWH(
      rect.left + start - 4,
      rect.top,
      gapExtent * gapPercentage + 8,
      3,
    );
    canvas
      ..save()
      ..clipPath(
        Path.combine(
          PathOperation.difference,
          Path()..addRect(rect),
          Path()..addRect(gap),
        ),
      );
    PixelBorder(color: color).paint(canvas, rect);
    canvas.restore();
  }

  @override
  bool operator ==(Object other) =>
      other is _PixelInputBorder && other.color == color;

  @override
  int get hashCode => color.hashCode;
}

/// A bottom sheet's square shape with a 3 px [MeskColors.frame] rule on top.
class _SheetTopRule extends ShapeBorder {
  const _SheetTopRule();

  @override
  EdgeInsetsGeometry get dimensions => const EdgeInsets.only(top: 3);

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) => Path()
    ..addRect(Rect.fromLTRB(rect.left, rect.top + 3, rect.right, rect.bottom));

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) =>
      Path()..addRect(rect);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) =>
      canvas.drawRect(
        Rect.fromLTWH(rect.left, rect.top, rect.width, 3),
        Paint()
          ..color = MeskColors.frame
          ..isAntiAlias = false,
      );

  @override
  ShapeBorder scale(double t) => this;
}
