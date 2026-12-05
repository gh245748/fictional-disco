import 'dart:math' as math;

import 'models.dart';
import 'stats.dart';

const int tileSeconds = 1500;
const int panelTiles = 120;
const int panelColumns = 10;
const int panelRows = 12;

class MosaicTile {
  const MosaicTile({required this.stat, required this.at});

  final Stat stat;

  /// `endedAt` of the entry that made this tile.
  final DateTime at;
}

class MosaicPanel {
  const MosaicPanel({required this.index, required this.tiles});

  final int index;
  final List<MosaicTile> tiles;

  bool get complete => tiles.length == panelTiles;
}

/// One tile per full [tileSeconds] of tracked (non-prior) time. A tile takes
/// the stat of the entry whose time crosses the boundary. Skills missing from
/// [statBySkill] count as [Stat.zihin].
List<MosaicTile> mosaicTiles(
  Iterable<TimeEntry> entries,
  Map<String, Stat> statBySkill,
) {
  final sorted = entries.where((e) => !e.isPrior).toList()
    ..sort((a, b) {
      final byEnd = a.endedAt.compareTo(b.endedAt);
      return byEnd != 0 ? byEnd : a.id.compareTo(b.id);
    });
  final tiles = <MosaicTile>[];
  var total = 0;
  for (final e in sorted) {
    final gained = tilesGained(total, e.seconds);
    final stat = statBySkill[e.skillId] ?? Stat.zihin;
    for (var i = 0; i < gained; i++) {
      tiles.add(MosaicTile(stat: stat, at: e.endedAt));
    }
    total += e.seconds;
  }
  return tiles;
}

/// Splits tiles into panels of [panelTiles]. Always returns at least one
/// panel; the last is the one being filled (empty after a full panel).
List<MosaicPanel> mosaicPanels(List<MosaicTile> tiles) {
  final count = tiles.length ~/ panelTiles + 1;
  return [
    for (var i = 0; i < count; i++)
      MosaicPanel(
        index: i,
        tiles: tiles.sublist(
          i * panelTiles,
          math.min((i + 1) * panelTiles, tiles.length),
        ),
      ),
  ];
}

int tilesGained(int trackedSecondsBefore, int addSeconds) =>
    (trackedSecondsBefore + addSeconds) ~/ tileSeconds -
    trackedSecondsBefore ~/ tileSeconds;

int completedPanels(int tileCount) => tileCount ~/ panelTiles;

class MosaicPattern {
  const MosaicPattern(this.name, this.fillOrder);

  final String name;

  /// `fillOrder[k]` is the grid cell (`row * panelColumns + col`) of tile k.
  final List<int> fillOrder;
}

List<int> _order(int Function(int a, int b) compare) =>
    (List<int>.generate(panelTiles, (i) => i)..sort(compare));

// Doubled offsets from the grid centre keep the maths integral.
int _dx(int cell) => 2 * (cell % panelColumns) - (panelColumns - 1);
int _dy(int cell) => 2 * (cell ~/ panelColumns) - (panelRows - 1);
int _ring(int cell) => math.max(_dx(cell).abs(), _dy(cell).abs());
double _angle(int cell) => math.atan2(_dy(cell), _dx(cell));

int _centreOut(int a, int b) {
  final byRing = _ring(a).compareTo(_ring(b));
  if (byRing != 0) return byRing;
  final byAngle = _angle(a).compareTo(_angle(b));
  return byAngle != 0 ? byAngle : a.compareTo(b);
}

List<int> _halka() => _order(_centreOut);

List<int> _satir() => List<int>.generate(panelTiles, (i) => i);

List<int> _capraz() => _order((a, b) {
  final byDiagonal = (a ~/ panelColumns + a % panelColumns).compareTo(
    b ~/ panelColumns + b % panelColumns,
  );
  return byDiagonal != 0 ? byDiagonal : a.compareTo(b);
});

List<int> _yildiz() {
  // The two diagonals through the grid centre plus the middle row and column.
  bool onStar(int cell) {
    final r = cell ~/ panelColumns, c = cell % panelColumns;
    return r - c == 1 ||
        r + c == 10 ||
        (r == 5 || r == 6) ||
        (c == 4 || c == 5);
  }

  return _order((a, b) {
    final byStar = (onStar(a) ? 0 : 1).compareTo(onStar(b) ? 0 : 1);
    return byStar != 0 ? byStar : _centreOut(a, b);
  });
}

final List<MosaicPattern> mosaicPatterns = List.unmodifiable([
  MosaicPattern('Halka', _halka()),
  MosaicPattern('Satır', _satir()),
  MosaicPattern('Çapraz', _capraz()),
  MosaicPattern('Yıldız', _yildiz()),
]);

MosaicPattern patternFor(int panelIndex) =>
    mosaicPatterns[panelIndex % mosaicPatterns.length];
