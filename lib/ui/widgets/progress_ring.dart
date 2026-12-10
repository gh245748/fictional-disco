import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../pixel/pixel_canvas.dart';
import '../theme.dart';

/// A circular progress ring that starts at 12 o'clock and runs clockwise.
class ProgressRing extends StatelessWidget {
  const ProgressRing({
    super.key,
    required this.value,
    required this.size,
    required this.color,
    this.strokeWidth = 2.5,
    this.trackColor = MeskColors.track,
    this.child,
  });

  /// 0..1; values outside are clamped.
  final double value;
  final double size;
  final Color color;

  /// No longer sets the thickness (rings of 120 px and more are 2 cells
  /// thick, smaller ones 1); kept for API compatibility.
  final double strokeWidth;
  final Color trackColor;
  final Widget? child;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(
      painter: RingPainter(
        size: size,
        value: value.clamp(0.0, 1.0),
        color: color,
        trackColor: trackColor,
        strokeWidth: strokeWidth,
      ),
      child: child == null ? null : Center(child: child),
    ),
  );
}

/// Draws the ring as square blocks on a cell grid: the first `value` share of
/// the blocks, clockwise from 12 o'clock, in the colour, the rest in the
/// track colour.
@visibleForTesting
class RingPainter extends CustomPainter {
  const RingPainter({
    required this.value,
    required this.color,
    required this.trackColor,
    required this.strokeWidth,
    required this.size,
  });

  final double value;
  final Color color;
  final Color trackColor;
  final double strokeWidth;

  /// The side of the ring in logical pixels.
  final double size;

  double get _cell => size < 40 ? 2 : 3;

  /// The ring's block cells ordered clockwise from 12 o'clock.
  List<math.Point<int>> get _blocks {
    final n = (size / _cell).floor();
    final thick = size >= 120 ? 2 : 1;
    final outer = n / 2;
    final inner = outer - thick;
    final out = <(double, math.Point<int>)>[];
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        final dx = x + 0.5 - outer;
        final dy = y + 0.5 - outer;
        final d = math.sqrt(dx * dx + dy * dy);
        if (d > outer || d <= inner) continue;
        var a = math.atan2(dx, -dy);
        if (a < 0) a += 2 * math.pi;
        out.add((a, math.Point(x, y)));
      }
    }
    out.sort((a, b) => a.$1.compareTo(b.$1));
    return [for (final e in out) e.$2];
  }

  /// How many blocks the ring has.
  int get debugBlocks => _blocks.length;

  /// How many blocks are filled.
  int get debugFilled => _filled(_blocks.length);

  int _filled(int total) {
    if (value <= 0) return 0;
    return math.max(1, (value * total + 1e-9).floor());
  }

  @override
  void paint(Canvas canvas, Size size) {
    final cell = _cell;
    final n = (this.size / cell).floor();
    final pc = PixelCanvas(
      canvas,
      cell: cell,
      origin: Offset(
        ((size.width - n * cell) / 2).floorToDouble(),
        ((size.height - n * cell) / 2).floorToDouble(),
      ),
    );
    final blocks = _blocks;
    final filled = _filled(blocks.length);
    for (var i = 0; i < blocks.length; i++) {
      pc.cell(blocks[i].x, blocks[i].y, i < filled ? color : trackColor);
    }
    pc.flush();
  }

  @override
  bool shouldRepaint(RingPainter old) =>
      old.value != value ||
      old.color != color ||
      old.trackColor != trackColor ||
      old.strokeWidth != strokeWidth ||
      old.size != size;
}
