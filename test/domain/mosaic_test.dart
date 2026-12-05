import 'package:flutter_test/flutter_test.dart';
import 'package:mesk/domain/models.dart';
import 'package:mesk/domain/mosaic.dart';
import 'package:mesk/domain/stats.dart';

final _t0 = DateTime.utc(2026, 11, 1, 8);

TimeEntry _e(
  String id,
  int seconds, {
  String skill = 'a',
  int order = 0,
  bool prior = false,
}) {
  final end = _t0.add(Duration(hours: order));
  return TimeEntry(
    id: id,
    skillId: skill,
    startedAt: end.subtract(Duration(seconds: seconds)),
    endedAt: end,
    offsetMinutes: 180,
    seconds: seconds,
    source: prior ? EntrySource.prior : EntrySource.manual,
    pomodoros: 0,
  );
}

List<MosaicTile> _tiles(int n) =>
    List.generate(n, (i) => MosaicTile(stat: Stat.zihin, at: _t0));

void main() {
  const stats = {'a': Stat.beden, 'b': Stat.zihin};

  test('tiles accumulate across entries', () {
    final entries = [
      _e('1', 1000, order: 1),
      _e('2', 1000, order: 2),
      _e('3', 1000, order: 3),
    ];
    final tiles = mosaicTiles(entries, stats);
    expect(tiles, hasLength(2));
    expect(tiles.every((t) => t.stat == Stat.beden), isTrue);
    expect(tiles[1].at, entries[2].endedAt);
  });

  test('one long entry makes several tiles', () {
    expect(mosaicTiles([_e('1', 10800)], stats), hasLength(7));
  });

  test('prior entries make no tiles', () {
    expect(mosaicTiles([_e('1', 36000, prior: true)], stats), isEmpty);
  });

  test('tile takes the stat of the entry that crosses', () {
    final tiles = mosaicTiles([
      _e('1', 1400, skill: 'b', order: 1),
      _e('2', 200, order: 2),
    ], stats);
    expect(tiles, hasLength(1));
    expect(tiles.single.stat, Stat.beden);
  });

  test('unknown skills default to zihin', () {
    final tiles = mosaicTiles([_e('1', 1500, skill: 'x')], stats);
    expect(tiles.single.stat, Stat.zihin);
  });

  test('order is by endedAt then id', () {
    final entries = [
      _e('1', 1400, skill: 'b', order: 1),
      _e('2', 200, order: 2),
      _e('3', 1500, skill: 'b', order: 2),
    ];
    final a = mosaicTiles(entries, stats);
    final b = mosaicTiles(entries.reversed, stats);
    expect(b.map((t) => t.stat), a.map((t) => t.stat));
    expect(b.map((t) => t.at), a.map((t) => t.at));
    expect(a, hasLength(2));
  });

  test('panels split at 120', () {
    expect(mosaicPanels(_tiles(0)).map((p) => p.tiles.length), [0]);
    expect(mosaicPanels(_tiles(120)).map((p) => p.tiles.length), [120, 0]);
    final panels = mosaicPanels(_tiles(250));
    expect(panels.map((p) => p.tiles.length), [120, 120, 10]);
    expect(panels.map((p) => p.complete), [true, true, false]);
    expect(panels.map((p) => p.index), [0, 1, 2]);
  });

  test('tilesGained', () {
    expect(tilesGained(1400, 200), 1);
    expect(tilesGained(0, 1499), 0);
    expect(tilesGained(1500, 3000), 2);
  });

  test('completedPanels', () {
    expect(completedPanels(119), 0);
    expect(completedPanels(250), 2);
  });

  test('every pattern is a permutation', () {
    expect(mosaicPatterns.length, greaterThanOrEqualTo(4));
    expect(
      mosaicPatterns.map((p) => p.name).toSet().length,
      mosaicPatterns.length,
    );
    for (final p in mosaicPatterns) {
      expect(p.fillOrder, hasLength(panelTiles), reason: p.name);
      expect(p.fillOrder.toSet().length, panelTiles, reason: p.name);
      expect(
        p.fillOrder.every((c) => c >= 0 && c < panelTiles),
        isTrue,
        reason: p.name,
      );
    }
  });

  test('patterns start where their names say', () {
    final byName = {for (final p in mosaicPatterns) p.name: p};
    expect(byName['Satır']!.fillOrder.take(3), [0, 1, 2]);
    final ring = byName['Halka']!.fillOrder.take(4).toSet();
    expect(ring, {54, 55, 64, 65}); // the four center cells
  });

  test('patternFor cycles', () {
    expect(patternFor(mosaicPatterns.length), same(patternFor(0)));
  });
}
