import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../domain/stat_calc.dart';
import '../../domain/stats.dart';
import '../pixel/pixel_canvas.dart';
import '../theme.dart';

/// Hexagonal stat radar (spec §5.6): axes clockwise from Zihin at the top,
/// each value drawn at `√(value / scale)` of the radius.
class RadarChart extends StatelessWidget {
  const RadarChart({super.key, required this.values, required this.size});

  /// Raw stat values; missing stats count as 0.
  final Map<Stat, double> values;
  final double size;

  /// The highest stat, or null when every value is 0. Ties go to the stat
  /// that comes first in [radarOrder].
  Stat? get highest {
    Stat? best;
    var max = 0.0;
    for (final s in radarOrder) {
      final v = values[s] ?? 0;
      if (v > max) {
        max = v;
        best = s;
      }
    }
    return best;
  }

  @override
  Widget build(BuildContext context) {
    final top = highest;
    return Semantics(
      image: true,
      label: top == null
          ? 'Stat dağılımı'
          : 'Stat dağılımı, en yüksek stat ${top.label}',
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(painter: _RadarPainter(values, top)),
      ),
    );
  }
}

class _RadarPainter extends CustomPainter {
  _RadarPainter(this.values, this.highest);

  final Map<Stat, double> values;
  final Stat? highest;

  /// Geometry of the mockup's 110-unit viewBox.
  static const double _box = 110;
  static const double _radius = 46;
  static const double _cell = 2;

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.shortestSide / _box;
    final r = _radius * k / _cell;
    final c = size.shortestSide / 2 / _cell;
    final pc = PixelCanvas(canvas, cell: _cell);

    math.Point<int> vertex(int i, double fraction) {
      final angle = -math.pi / 2 + i * math.pi / 3;
      return math.Point(
        (c + math.cos(angle) * r * fraction).round(),
        (c + math.sin(angle) * r * fraction).round(),
      );
    }

    void outline(double Function(int i) fraction, Color color) {
      for (var i = 0; i < radarOrder.length; i++) {
        final a = vertex(i, fraction(i));
        final b = vertex((i + 1) % radarOrder.length, fraction(i + 1));
        pc.line(a.x, a.y, b.x, b.y, color);
      }
    }

    final centre = math.Point(c.round(), c.round());
    outline((_) => 1, MeskColors.frameMuted);
    outline((_) => 0.5, MeskColors.frameMuted);
    for (var i = 0; i < radarOrder.length; i++) {
      final v = vertex(i, 1);
      pc.dotted(centre.x, centre.y, v.x, v.y, MeskColors.frameMuted);
    }

    final scale = radarScale([for (final s in radarOrder) values[s] ?? 0]);
    double fraction(int i) =>
        radarRadius(values[radarOrder[i % radarOrder.length]] ?? 0, scale);
    pc.fillPolygon(
      [for (var i = 0; i < radarOrder.length; i++) vertex(i, fraction(i))],
      MeskColors.xp,
      dither: true,
    );
    outline(fraction, MeskColors.xp);

    final top = highest;
    if (top != null) {
      final p = vertex(
        radarOrder.indexOf(top),
        fraction(radarOrder.indexOf(top)),
      );
      pc.rect(p.x - 1, p.y - 1, 2, 2, MeskColors.accent);
    }
    pc.flush();
  }

  @override
  bool shouldRepaint(_RadarPainter old) =>
      old.highest != highest || !_sameValues(old.values, values);

  static bool _sameValues(Map<Stat, double> a, Map<Stat, double> b) =>
      radarOrder.every((s) => (a[s] ?? 0) == (b[s] ?? 0));
}
