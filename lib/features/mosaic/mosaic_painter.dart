import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../domain/mosaic.dart';
import '../../ui/pixel/pixel_canvas.dart';
import '../../ui/theme.dart';

/// One mosaic panel: a 10 × 12 grid of square tiles, each a two-tone pixel
/// pattern in its stat's colours, laid in the panel pattern's fill order with
/// one cell of black grout between them. The pattern's ornament runs over
/// the tiles: gold where tiles are laid, a dithered rust ghost over what is
/// still to come. Always 10:12.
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

  /// Cells from one tile to the next: a tile is `pitch - 1` cells wide and
  /// the last cell is grout.
  static const int pitch = 6;

  static const int _gridW = panelColumns * pitch;
  static const int _gridH = panelRows * pitch;

  /// The tile's two-tone patterns (# = the light tone), alternating like a
  /// chessboard.
  static const _diamond = ['..#..', '.###.', '#####', '.###.', '..#..'];
  static const _cross = ['#...#', '.#.#.', '..#..', '.#.#.', '#...#'];

  @override
  void paint(Canvas canvas, Size size) {
    final cell = math.min(size.width / _gridW, size.height / _gridH);
    final origin = Offset(
      (size.width - cell * _gridW) / 2,
      (size.height - cell * _gridH) / 2,
    );
    // Black grout under everything.
    canvas.drawRect(
      origin & Size(cell * _gridW, cell * _gridH),
      Paint()
        ..isAntiAlias = false
        ..color = MeskColors.bg,
    );
    final px = PixelCanvas(canvas, cell: cell, origin: origin);
    draw(px);
    px.flush();
  }

  /// Draws the panel into [px]: a grid of 60 × 72 cells.
  void draw(PixelCanvas px) {
    final pattern = patternFor(panel.index);
    final filled = <int, int>{
      for (final (k, _) in panel.tiles.indexed) pattern.fillOrder[k]: k,
    };
    for (var i = 0; i < panelTiles; i++) {
      final col = i % panelColumns;
      final row = i ~/ panelColumns;
      final x0 = col * pitch;
      final y0 = row * pitch;
      final k = filled[i];
      if (k == null) {
        // Not laid yet: a dithered frame.
        for (var j = 0; j < pitch - 1; j++) {
          for (final (dx, dy) in [
            (j, 0),
            (j, pitch - 2),
            (0, j),
            (pitch - 2, j),
          ]) {
            if ((dx + dy).isEven) {
              px.cell(x0 + dx, y0 + dy, MeskColors.frameMuted);
            }
          }
        }
        continue;
      }
      final stat = panel.tiles[k].stat;
      px
        ..rect(x0, y0, pitch - 1, pitch - 1, MeskColors.statTile(stat))
        ..bitmap(
          (col + row).isEven ? _diamond : _cross,
          x0,
          y0,
          statColor(stat),
        );
    }
    if (showOrnament) _paintOrnament(px, filled.keys.toSet());
  }

  void _paintOrnament(PixelCanvas px, Set<int> laid) {
    final seen = <int>{};
    for (final path in _ornament(patternFor(panel.index).name)) {
      for (var n = 0; n + 1 < path.length; n++) {
        final a = path[n];
        final b = path[n + 1];
        for (final (x, y) in _bresenham(a.x, a.y, b.x, b.y)) {
          if (x < 0 || y < 0 || x >= _gridW || y >= _gridH) continue;
          // Grout stays black.
          if (x % pitch == pitch - 1 || y % pitch == pitch - 1) continue;
          if (!seen.add(y * _gridW + x)) continue;
          final tile = (y ~/ pitch) * panelColumns + x ~/ pitch;
          if (laid.contains(tile)) {
            px.cell(x, y, MeskColors.accent);
          } else if ((x + y).isEven) {
            px.cell(x, y, MeskColors.rust);
          }
        }
      }
    }
  }

  static Iterable<(int, int)> _bresenham(int x0, int y0, int x1, int y1) {
    final out = <(int, int)>[];
    final dx = (x1 - x0).abs();
    final dy = (y1 - y0).abs();
    final sx = x1 >= x0 ? 1 : -1;
    final sy = y1 >= y0 ? 1 : -1;
    var err = dx - dy;
    var x = x0;
    var y = y0;
    while (true) {
      out.add((x, y));
      if (x == x1 && y == y1) break;
      final e2 = 2 * err;
      if (e2 > -dy) {
        err -= dy;
        x += sx;
      }
      if (e2 < dx) {
        err += dx;
        y += sy;
      }
    }
    return out;
  }

  /// The pattern's geometry as polylines in cell coordinates.
  static List<List<math.Point<int>>> _ornament(String patternName) {
    math.Point<int> p(double u, double v) =>
        math.Point((u * pitch).round(), (v * pitch).round());
    const cx = panelColumns / 2, cy = panelRows / 2;
    final paths = <List<math.Point<int>>>[];

    void polygon(List<math.Point<int>> points) =>
        paths.add([...points, points.first]);

    void line(math.Point<int> a, math.Point<int> b) => paths.add([a, b]);

    /// A star with [n] points, alternating radii [outer] and [inner].
    List<math.Point<int>> star(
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

    void circle(double u, double v, double r) => polygon([
      for (var i = 0; i < 32; i++)
        p(
          u + r * math.cos(i * math.pi / 16),
          v + r * math.sin(i * math.pi / 16),
        ),
    ]);

    switch (patternName) {
      case 'Halka':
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
        for (var k = -13.0; k <= 25; k += 4) {
          line(p(k, 0), p(k + 12, 12));
          line(p(k, 0), p(k - 12, 12));
        }
        for (var u = 0; u <= panelColumns; u++) {
          for (var v = 0; v <= panelRows; v++) {
            if ((u - v) % 4 == 1 && (u + v) % 4 == 1) {
              circle(u.toDouble(), v.toDouble(), 0.55);
            }
          }
        }
      case 'Yıldız':
        polygon(star(cx, cy, 8, 4.2, 2.0, turn: -math.pi / 2));
        octagram(cx, cy, 1.4);
        for (var i = 0; i < 8; i++) {
          final a = -math.pi / 2 + i * math.pi / 4;
          line(
            p(cx + 4.2 * math.cos(a), cy + 4.2 * math.sin(a)),
            p(cx + 9 * math.cos(a), cy + 9 * math.sin(a)),
          );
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
    return paths;
  }

  @override
  bool shouldRepaint(MosaicPainter old) =>
      old.panel != panel || old.showOrnament != showOrnament;
}
