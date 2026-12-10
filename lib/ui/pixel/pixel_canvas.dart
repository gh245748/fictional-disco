import 'dart:math';
import 'dart:ui';

/// Draws on a grid of square cells. Every painter of the 8-bit look is built
/// on it, so nothing is anti-aliased and nothing is round.
///
/// Cells are batched into one [Path] per colour and drawn on [flush]. With
/// `record: true` every painted cell is also appended to [recorded], which is
/// how tests inspect a painter.
class PixelCanvas {
  PixelCanvas(
    this.canvas, {
    double cell = 3,
    this.origin = Offset.zero,
    this.record = false,
  }) : cellSize = cell;

  /// The largest whole-pixel cell (at least 1) at which a [cols] x [rows]
  /// grid fits in [size], and the whole-pixel origin that centres it, so all
  /// cells come out the same size.
  static ({double cell, Offset origin}) fit(Size size, int cols, int rows) {
    final cell = max(
      1,
      min(size.width / cols, size.height / rows).floor(),
    ).toDouble();
    return (
      cell: cell,
      origin: Offset(
        ((size.width - cell * cols) / 2).floorToDouble(),
        ((size.height - cell * rows) / 2).floorToDouble(),
      ),
    );
  }

  final Canvas canvas;

  /// The side of one cell in logical pixels.
  final double cellSize;

  /// Where cell (0, 0) starts.
  final Offset origin;

  final bool record;

  /// The painted cells in paint order; only filled when [record] is true.
  final List<({int x, int y, Color color})> recorded = [];

  final Map<int, Path> _paths = {};
  final Map<int, Color> _colors = {};

  /// Paints one cell.
  void cell(int x, int y, Color c) {
    final key = c.toARGB32();
    final path = _paths.putIfAbsent(key, Path.new);
    _colors[key] = c;
    path.addRect(
      Rect.fromLTWH(
        origin.dx + x * cellSize,
        origin.dy + y * cellSize,
        cellSize,
        cellSize,
      ),
    );
    if (record) recorded.add((x: x, y: y, color: c));
  }

  /// A Bresenham line, both ends included.
  void line(int x0, int y0, int x1, int y1, Color c) {
    for (final (x, y) in _linePoints(x0, y0, x1, y1)) {
      cell(x, y, c);
    }
  }

  /// A line of which only every [every]-th cell is painted, starting with the
  /// first.
  void dotted(int x0, int y0, int x1, int y1, Color c, {int every = 2}) {
    var i = 0;
    for (final (x, y) in _linePoints(x0, y0, x1, y1)) {
      if (i % every == 0) cell(x, y, c);
      i++;
    }
  }

  /// Fills the polygon whose corners are [pts] (in cell corners): a cell is
  /// painted when its centre is inside. With [dither] only cells with an even
  /// x + y are painted.
  void fillPolygon(List<Point<int>> pts, Color c, {bool dither = false}) {
    if (pts.length < 3) return;
    final minY = pts.map((p) => p.y).reduce(min);
    final maxY = pts.map((p) => p.y).reduce(max);
    for (var y = minY; y < maxY; y++) {
      final cy = y + 0.5;
      final xs = <double>[];
      for (var i = 0; i < pts.length; i++) {
        final a = pts[i];
        final b = pts[(i + 1) % pts.length];
        if (a.y == b.y) continue;
        if (cy >= min(a.y, b.y) && cy < max(a.y, b.y)) {
          xs.add(a.x + (cy - a.y) * (b.x - a.x) / (b.y - a.y));
        }
      }
      xs.sort();
      for (var i = 0; i + 1 < xs.length; i += 2) {
        final from = (xs[i] - 0.5).ceil();
        final to = (xs[i + 1] - 0.5).ceil();
        for (var x = from; x < to; x++) {
          if (!dither || (x + y).isEven) cell(x, y, c);
        }
      }
    }
  }

  /// A filled rectangle of w x h cells; with [dither] only cells with an even
  /// x + y are painted.
  void rect(int x, int y, int w, int h, Color c, {bool dither = false}) {
    for (var j = y; j < y + h; j++) {
      for (var i = x; i < x + w; i++) {
        if (!dither || (i + j).isEven) cell(i, j, c);
      }
    }
  }

  /// Paints the '#' cells of [rows] with its top left cell at (x, y).
  void bitmap(List<String> rows, int x, int y, Color c) {
    for (var j = 0; j < rows.length; j++) {
      final row = rows[j];
      for (var i = 0; i < row.length; i++) {
        if (row[i] == '#') cell(x + i, y + j, c);
      }
    }
  }

  /// Draws the batched cells, one path per colour, without anti-aliasing.
  void flush() {
    _paths.forEach((key, path) {
      canvas.drawPath(
        path,
        Paint()
          ..isAntiAlias = false
          ..style = PaintingStyle.fill
          ..color = _colors[key]!,
      );
    });
    _paths.clear();
    _colors.clear();
  }

  static Iterable<(int, int)> _linePoints(
    int x0,
    int y0,
    int x1,
    int y1,
  ) sync* {
    final dx = (x1 - x0).abs();
    final dy = (y1 - y0).abs();
    final sx = x1 >= x0 ? 1 : -1;
    final sy = y1 >= y0 ? 1 : -1;
    var x = x0;
    var y = y0;
    if (dx >= dy) {
      var d = 2 * dy - dx;
      for (var i = 0; i <= dx; i++) {
        yield (x, y);
        if (d > 0) {
          y += sy;
          d -= 2 * dx;
        }
        d += 2 * dy;
        x += sx;
      }
    } else {
      var d = 2 * dx - dy;
      for (var i = 0; i <= dy; i++) {
        yield (x, y);
        if (d > 0) {
          x += sx;
          d -= 2 * dy;
        }
        d += 2 * dx;
        y += sy;
      }
    }
  }
}
