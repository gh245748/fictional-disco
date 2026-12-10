import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// A segmented pixel bar: 6 px blocks with 2 px gaps on the
/// [MeskColors.track] ground.
class MeskProgressBar extends StatelessWidget {
  const MeskProgressBar({
    super.key,
    required this.value,
    this.height = 10,
    this.fill,
    @Deprecated('Use fill.') this.color,
  });

  static const double block = 6;
  static const double gap = 2;

  /// 0..1; values outside are clamped.
  final double value;
  final double height;

  /// Color of the filled blocks; [MeskColors.xp] by default.
  final Color? fill;

  /// Old name of [fill].
  final Color? color;

  /// How many blocks are filled on a bar [width] px wide.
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
      painter: _BarPainter(
        value.clamp(0.0, 1.0),
        fill ?? color ?? MeskColors.xp,
      ),
    ),
  );
}

class _BarPainter extends CustomPainter {
  _BarPainter(this.value, this.fill);

  final double value;
  final Color fill;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..color = MeskColors.track
        ..isAntiAlias = false,
    );
    final n = MeskProgressBar.debugBlockCount(value, size.width);
    final paint = Paint()
      ..color = fill
      ..isAntiAlias = false;
    const step = MeskProgressBar.block + MeskProgressBar.gap;
    for (var i = 0; i < n; i++) {
      canvas.drawRect(
        Rect.fromLTWH(i * step, 0, MeskProgressBar.block, size.height),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_BarPainter old) => old.value != value || old.fill != fill;
}
