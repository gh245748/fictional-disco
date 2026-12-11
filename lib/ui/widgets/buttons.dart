import 'package:material_ui/material_ui.dart';

import '../pixel/pixel_border.dart';
import '../theme.dart';
import '../../ui/pixel/pixel_glyphs.dart';
import '../../ui/pixel/pixel_icon.dart';

/// The yellow pixel button (min height 44). Pressed it inverts: a white fill
/// with black text.
class MeskPrimaryButton extends StatelessWidget {
  const MeskPrimaryButton({
    super.key,
    required this.label,
    this.icon,
    required this.onPressed,
  });

  final String label;
  final PixelGlyph? icon;
  final VoidCallback? onPressed;

  static const TextStyle textStyle = TextStyle(
    fontFamily: MeskType.pixel,
    fontFamilyFallback: [MeskType.mono],
    fontWeight: FontWeight.w600,
    fontSize: 18,
    letterSpacing: 0.7,
  );

  @override
  Widget build(BuildContext context) {
    final style =
        FilledButton.styleFrom(
          foregroundColor: MeskColors.onAccent,
          disabledForegroundColor: MeskColors.faint,
          minimumSize: const Size(44, 44),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
          textStyle: textStyle,
          elevation: 0,
          animationDuration: Duration.zero,
        ).copyWith(
          overlayColor: const WidgetStatePropertyAll(Colors.transparent),
          shape: WidgetStateProperty.resolveWith(
            (states) => PixelBorder(
              color: states.contains(WidgetState.disabled)
                  ? MeskColors.frameMuted
                  : MeskColors.frame,
            ),
          ),
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.disabled)
                ? MeskColors.track
                : states.contains(WidgetState.pressed)
                ? MeskColors.frame
                : MeskColors.accent,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.disabled)
                ? MeskColors.faint
                : states.contains(WidgetState.pressed)
                ? MeskColors.bg
                : MeskColors.onAccent,
          ),
        );
    return FilledButton(
      style: style,
      onPressed: onPressed,
      child: _content(label, icon),
    );
  }
}

Widget _content(String label, PixelGlyph? icon) {
  final text = Text(label);
  return icon == null
      ? text
      : Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 8,
          children: [PixelIcon(icon, size: 18), text],
        );
}

/// The outlined pixel button for secondary actions (min height 44). Pressed it
/// inverts like [MeskPrimaryButton].
class MeskSecondaryButton extends StatelessWidget {
  const MeskSecondaryButton({
    super.key,
    required this.label,
    this.icon,
    required this.onPressed,
  });

  final String label;
  final PixelGlyph? icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final style =
        OutlinedButton.styleFrom(
          foregroundColor: MeskColors.accent,
          disabledForegroundColor: MeskColors.faint,
          minimumSize: const Size(44, 44),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
          shape: const PixelBorder(),
          textStyle: MeskPrimaryButton.textStyle,
          animationDuration: Duration.zero,
        ).copyWith(
          overlayColor: const WidgetStatePropertyAll(Colors.transparent),
          side: WidgetStateProperty.resolveWith(
            (states) => BorderSide(
              color: states.contains(WidgetState.disabled)
                  ? MeskColors.frameMuted
                  : MeskColors.frame,
              width: 3,
            ),
          ),
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.pressed)
                ? MeskColors.frame
                : MeskColors.bg,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.disabled)
                ? MeskColors.faint
                : states.contains(WidgetState.pressed)
                ? MeskColors.bg
                : MeskColors.accent,
          ),
        );
    return OutlinedButton(
      style: style,
      onPressed: onPressed,
      child: _content(label, icon),
    );
  }
}

/// The pixel text-button style: no frame, square, at least 44 px, Pixelify
/// text in [color] (accent by default). Pressed it inverts at once (a white
/// fill, black text) instead of Material's pill-shaped overlay. It is also the
/// theme's [TextButtonThemeData], so a plain [TextButton] looks the same.
ButtonStyle meskTextButtonStyle({Color? color}) =>
    TextButton.styleFrom(
      minimumSize: const Size(44, 44),
      textStyle: MeskPrimaryButton.textStyle,
      shape: const PixelBorder(thickness: 0),
      animationDuration: Duration.zero,
    ).copyWith(
      overlayColor: const WidgetStatePropertyAll(Colors.transparent),
      backgroundColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.pressed)
            ? MeskColors.frame
            : Colors.transparent,
      ),
      foregroundColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.pressed)
            ? MeskColors.bg
            : (s.contains(WidgetState.disabled)
                  ? MeskColors.faint
                  : color ?? MeskColors.accent),
      ),
    );

/// A text button at least 44 px tall, for dialogs and sheets.
class MeskTextButton extends StatelessWidget {
  const MeskTextButton(
    this.label, {
    super.key,
    required this.onPressed,
    this.color,
  });

  final String label;
  final VoidCallback? onPressed;
  final Color? color;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onPressed,
    style: meskTextButtonStyle(color: color),
    child: Text(label),
  );
}
