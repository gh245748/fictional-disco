import 'package:material_ui/material_ui.dart';

import '../pixel/pixel_border.dart';
import '../theme.dart';

/// A segmented pixel bar: 6 px blocks with 2 px gaps on the
/// [MeskColors.track] ground, inside a 2 px [MeskColors.frameMuted] frame
/// whose corner cells stay empty (the [PixelBorder] rule).
class MeskProgressBar extends StatelessWidget {
  const MeskProgressBar({
    super.key,
    required this.value,
    this.height = 10,
    this.fill,
  }) : assert(
         height >= block + 2 * frame,
         'A bar is at least one block ($block px) inside its frame tall.',
       );

  static const double block = 6;
  static const double gap = 2;
  static const double frame = 2;

  /// 0..1; values outside are clamped.
  final double value;
  final double height;

  /// Color of the filled blocks; [MeskColors.xp] by default.
  final Color? fill;

  /// How many blocks are filled on a bar whose inside (within the frame) is
  /// [width] px wide.
  static int debugBlockCount(double value, double width) {
    final filled = value.clamp(0.0, 1.0) * width;
    final count = ((filled + gap) / (block + gap)).floor();
    final max = ((width + gap) / (block + gap)).floor();
    return count.clamp(0, max);
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    width: double.infinity,
    child: CustomPaint(
      painter: _BarPainter(value.clamp(0.0, 1.0), fill ?? MeskColors.xp),
    ),
  );
}

class _BarPainter extends CustomPainter {
  _BarPainter(this.value, this.fill);

  final double value;
  final Color fill;

  @override
  void paint(Canvas canvas, Size size) {
    const t = MeskProgressBar.frame;
    final outer = Offset.zero & size;
    const PixelBorder(
      color: MeskColors.frameMuted,
      thickness: t,
    ).paint(canvas, outer);
    final inner = outer.deflate(t);
    canvas.drawRect(
      inner,
      Paint()
        ..color = MeskColors.track
        ..isAntiAlias = false,
    );
    final n = MeskProgressBar.debugBlockCount(value, inner.width);
    final paint = Paint()
      ..color = fill
      ..isAntiAlias = false;
    const step = MeskProgressBar.block + MeskProgressBar.gap;
    for (var i = 0; i < n; i++) {
      canvas.drawRect(
        Rect.fromLTWH(
          inner.left + i * step,
          inner.top,
          MeskProgressBar.block,
          inner.height,
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_BarPainter old) => old.value != value || old.fill != fill;
}
