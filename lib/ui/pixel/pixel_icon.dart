import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'pixel_canvas.dart';
import 'pixel_glyphs.dart';

/// A pixel glyph in the place of a Material `Icon`. The 9x9 bitmap is drawn at
/// the whole cell size `floor(size / 9)` and centred in a [size] square, so
/// its edges stay crisp.
class PixelIcon extends StatelessWidget {
  const PixelIcon(
    this.glyph, {
    super.key,
    this.size = 24,
    this.color,
    this.semanticLabel,
  });

  final PixelGlyph glyph;
  final double size;
  final Color? color;
  final String? semanticLabel;

  /// The cell side used for an icon of [size].
  static int cellFor(double size) => max(1, (size / 9).floor());

  @override
  Widget build(BuildContext context) {
    final box = SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: PixelIconPainter(
          glyph,
          color ?? IconTheme.of(context).color ?? MeskColors.text,
        ),
      ),
    );
    return semanticLabel == null
        ? ExcludeSemantics(child: box)
        : Semantics(
            label: semanticLabel,
            child: ExcludeSemantics(child: box),
          );
  }
}

class PixelIconPainter extends CustomPainter {
  const PixelIconPainter(this.glyph, this.color);

  final PixelGlyph glyph;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final cell = PixelIcon.cellFor(size.shortestSide);
    final side = 9 * cell;
    final origin = Offset(
      ((size.width - side) / 2).floorToDouble(),
      ((size.height - side) / 2).floorToDouble(),
    );
    PixelCanvas(canvas, cell: cell.toDouble(), origin: origin)
      ..bitmap(glyph.bitmap, 0, 0, color)
      ..flush();
  }

  @override
  bool shouldRepaint(PixelIconPainter old) =>
      old.glyph != glyph || old.color != color;
}
