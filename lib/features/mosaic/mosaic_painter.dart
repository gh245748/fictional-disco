import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../domain/mosaic.dart';
import '../../ui/theme.dart';

/// One mosaic panel: a 10 × 12 grid of glazed tiles in the stat colors,
/// laid in the panel pattern's fill order, with the pattern's thin gold
/// ornament on top. Empty cells show only a faint frame. Always 10:12.
class MosaicPanelView extends StatelessWidget {
  const MosaicPanelView({
    super.key,
    required this.panel,
    this.showOrnament = true,
  });

  final MosaicPanel panel;
  final bool showOrnament;

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: 'Pano ${panel.index + 1}, ${panel.tiles.length}/$panelTiles karo',
    child: AspectRatio(
      aspectRatio: panelColumns / panelRows,
      child: CustomPaint(
        painter: MosaicPainter(panel: panel, showOrnament: showOrnament),
      ),
    ),
  );
}

class MosaicPainter extends CustomPainter {
  MosaicPainter({required this.panel, this.showOrnament = true});

  final MosaicPanel panel;
  final bool showOrnament;

  @override
  void paint(Canvas canvas, Size size) {
    final cell = math.min(size.width / panelColumns, size.height / panelRows);
    final origin = Offset(
      (size.width - cell * panelColumns) / 2,
      (size.height - cell * panelRows) / 2,
    );
    final bounds = origin & Size(cell * panelColumns, cell * panelRows);
    final radius = Radius.circular(cell * 0.14);

    // Grout.
    canvas.drawRRect(
      RRect.fromRectAndRadius(bounds, radius),
      Paint()..color = MeskColors.bg,
    );

    final pattern = patternFor(panel.index);
    final filled = <int, int>{
      for (final (k, _) in panel.tiles.indexed) pattern.fillOrder[k]: k,
    };
    final gap = math.max(0.5, cell * 0.09);
    // Where tiles are laid (whole cells, so the grout between them counts),
    // and, with even-odd filling, the rest of the panel.
    final laid = Path();
    final open = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(bounds);
    final emptyFrame = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.5, cell * 0.035)
      ..color = MeskColors.surfaceBorder;
    for (var i = 0; i < panelTiles; i++) {
      final square = Rect.fromLTWH(
        origin.dx + (i % panelColumns) * cell,
        origin.dy + (i ~/ panelColumns) * cell,
        cell,
        cell,
      );
      final rect = square.deflate(gap / 2);
      final tile = RRect.fromRectAndRadius(rect, radius);
      final k = filled[i];
      if (k == null) {
        canvas.drawRRect(tile.deflate(emptyFrame.strokeWidth / 2), emptyFrame);
        continue;
      }
      laid.addRect(square);
      open.addRect(square);
      canvas.drawRRect(
        tile,
        Paint()
          ..shader = _glaze(rect, MeskColors.statTile(panel.tiles[k].stat), i),
      );
    }

    if (!showOrnament) return;
    final stroke = math.max(0.6, cell * 0.05);
    final ornament = _ornament(pattern.name, origin, cell);
    Paint line(Color color, double width) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeJoin = StrokeJoin.round
      ..color = color;
    // The gilding comes forward where tiles are laid: brighter, over a dark
    // outline that keeps it legible on the glaze. Over the empty grout it
    // stays a faint drawing of what is to come.
    if (filled.isNotEmpty) {
      canvas
        ..save()
        ..clipPath(laid)
        ..drawPath(
          ornament,
          line(MeskColors.bg.withValues(alpha: 0.4), stroke * 2.6),
        )
        ..drawPath(
          ornament,
          line(MeskColors.accent.withValues(alpha: 0.8), stroke),
        )
        ..restore();
    }
    canvas
      ..save()
      ..clipPath(open)
      ..drawPath(
        ornament,
        line(MeskColors.accent.withValues(alpha: 0.4), stroke),
      )
      ..restore();
    canvas.drawRRect(
      RRect.fromRectAndRadius(bounds.deflate(stroke / 2), radius),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = MeskColors.accent.withValues(alpha: 0.7),
    );
  }

  /// A glazed tile: lighter at the top left, a touch darker at the bottom
  /// right, with a small per-cell variation like hand-made çini.
  static Shader _glaze(Rect rect, Color base, int cell) {
    final jitter = ((cell * 2654435761) >> 8 & 0xff) / 255 - 0.5; // ±0.5
    final tone = jitter >= 0
        ? Color.lerp(base, const Color(0xFFFFFFFF), jitter * 0.12)!
        : Color.lerp(base, const Color(0xFF000000), -jitter * 0.16)!;
    return LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        Color.lerp(tone, const Color(0xFFFFFFFF), 0.12)!,
        tone,
        Color.lerp(tone, const Color(0xFF000000), 0.18)!,
      ],
      stops: const [0, 0.45, 1],
    ).createShader(rect);
  }

  /// The pattern's gold geometry, in panel coordinates (cell units, centre
  /// at 5, 6).
  static Path _ornament(String patternName, Offset origin, double cell) {
    Offset p(double u, double v) => origin + Offset(u * cell, v * cell);
    const cx = panelColumns / 2, cy = panelRows / 2;
    final path = Path();

    void polygon(List<Offset> points) => path.addPolygon(points, true);

    /// A star with [n] points, alternating radii [outer] and [inner].
    List<Offset> star(
      double u,
      double v,
      int n,
      double outer,
      double inner, {
      double turn = 0,
    }) => [
      for (var i = 0; i < 2 * n; i++)
        p(
          u + (i.isEven ? outer : inner) * math.cos(turn + i * math.pi / n),
          v + (i.isEven ? outer : inner) * math.sin(turn + i * math.pi / n),
        ),
    ];

    /// Two squares turned 45° apart: the eight-pointed çini star.
    void octagram(double u, double v, double r) {
      for (final turn in [math.pi / 4, 0.0]) {
        polygon([
          for (var i = 0; i < 4; i++)
            p(
              u + r * math.cos(turn + i * math.pi / 2),
              v + r * math.sin(turn + i * math.pi / 2),
            ),
        ]);
      }
    }

    void circle(double u, double v, double r) =>
        path.addOval(Rect.fromCircle(center: p(u, v), radius: r * cell));

    switch (patternName) {
      case 'Halka':
        // Rings around an eight-pointed star; quarter rosettes in the corners.
        octagram(cx, cy, 3.6);
        octagram(cx, cy, 1.6);
        circle(cx, cy, 4.6);
        for (final (u, v) in [
          (0.0, 0.0),
          (10.0, 0.0),
          (0.0, 12.0),
          (10.0, 12.0),
        ]) {
          circle(u, v, 1.6);
          circle(u, v, 0.8);
        }
      case 'Çapraz':
        // A diagonal trellis crossing at the centre, with a rosette in
        // every diamond.
        for (var k = -13.0; k <= 25; k += 4) {
          path
            ..moveTo(p(k, 0).dx, p(k, 0).dy)
            ..lineTo(p(k + 12, 12).dx, p(k + 12, 12).dy)
            ..moveTo(p(k, 0).dx, p(k, 0).dy)
            ..lineTo(p(k - 12, 12).dx, p(k - 12, 12).dy);
        }
        for (var u = 0; u <= panelColumns; u++) {
          for (var v = 0; v <= panelRows; v++) {
            if ((u - v) % 4 == 1 && (u + v) % 4 == 1) {
              circle(u.toDouble(), v.toDouble(), 0.55);
              circle(u.toDouble(), v.toDouble(), 0.2);
            }
          }
        }
      case 'Yıldız':
        // A great eight-pointed star whose rays run to the edges along the
        // arms the tiles fill first.
        polygon(star(cx, cy, 8, 4.2, 2.0, turn: -math.pi / 2));
        octagram(cx, cy, 1.4);
        for (var i = 0; i < 8; i++) {
          final a = -math.pi / 2 + i * math.pi / 4;
          final tip = p(cx + 4.2 * math.cos(a), cy + 4.2 * math.sin(a));
          final edge = p(cx + 9 * math.cos(a), cy + 9 * math.sin(a));
          path
            ..moveTo(tip.dx, tip.dy)
            ..lineTo(edge.dx, edge.dy);
        }
      default:
        // A hexagon lattice, centred on the panel.
        const side = 1.25;
        final w = math.sqrt(3) * side;
        for (var row = -5; row <= 5; row++) {
          final v = cy + row * 1.5 * side;
          for (var col = -4; col <= 4; col++) {
            final u = cx + col * w + (row.isOdd ? w / 2 : 0);
            polygon(star(u, v, 3, side, side, turn: -math.pi / 2));
          }
        }
    }
    return path;
  }

  @override
  bool shouldRepaint(MosaicPainter old) =>
      old.panel != panel || old.showOrnament != showOrnament;
}
