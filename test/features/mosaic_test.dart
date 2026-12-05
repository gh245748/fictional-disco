import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mesk/data/kv_repo.dart';
import 'package:mesk/domain/mosaic.dart';
import 'package:mesk/domain/stats.dart';
import 'package:mesk/domain/timer_machine.dart';
import 'package:mesk/features/focus/focus_screen.dart';
import 'package:mesk/features/mosaic/mosaic_card.dart';
import 'package:mesk/features/mosaic/mosaic_painter.dart';
import 'package:mesk/features/mosaic/mosaic_screen.dart';

import '../support/app_harness.dart';
import '../support/demo_data.dart';
import '../support/golden.dart';
import '../support/mosaic_data.dart';

MosaicPanel _panel(Map<Stat, int> counts) => MosaicPanel(
  index: 0,
  tiles: [
    for (final MapEntry(key: stat, value: n) in counts.entries)
      for (var i = 0; i < n; i++)
        MosaicTile(stat: stat, at: DateTime.utc(2026, 11, 1)),
  ],
);

Finder _galleryPanels() => find.descendant(
  of: find.byKey(const ValueKey('mosaic-gallery')),
  matching: find.byType(MosaicPanelView),
);

void main() {
  group('topStats', () {
    test('the three biggest shares, largest first', () {
      final panel = _panel({Stat.beden: 5, Stat.zihin: 8, Stat.yaraticilik: 7});
      expect(topStatsLine(panel), 'Zihin %40 · Yaratıcılık %35 · Beden %25');
    });

    test('at most three, ties in stat order', () {
      final panel = _panel({
        Stat.denge: 1,
        Stat.beden: 2,
        Stat.yaraticilik: 1,
        Stat.zihin: 1,
      });
      expect(topStatsLine(panel), 'Beden %40 · Zihin %20 · Yaratıcılık %20');
    });

    test('an empty panel has no line', () {
      expect(topStats(_panel({})), isEmpty);
    });
  });

  test('panel date range', () {
    expect(
      panelDateRange(DateTime(2026, 2, 1), DateTime(2026, 4, 8)),
      '1 Şubat – 8 Nisan 2026',
    );
    expect(
      panelDateRange(DateTime(2025, 12, 30), DateTime(2026, 1, 2)),
      '30 Aralık 2025 – 2 Ocak 2026',
    );
    expect(
      panelDateRange(DateTime(2026, 2, 1), DateTime(2026, 2, 1, 23)),
      '1 Şubat 2026',
    );
  });

  testWidgets('Today shows the mosaic card with Pano 1 · 2/120 karo', (
    t,
  ) async {
    final db = await openTestDb(t, seed: seedMosaic(2));
    await pumpMeskApp(t, db, '/bugun');
    expect(find.byType(MosaicCard), findsOneWidget);
    expect(find.text('Pano 1 · 2/120 karo'), findsOneWidget);
  });

  testWidgets('tapping the card opens /mozaik', (t) async {
    final db = await openTestDb(t, seed: seedMosaic(2));
    await pumpMeskApp(t, db, '/bugun');
    await tapVisible(t, find.byType(MosaicCard));
    expect(currentLocation(t), '/mozaik');
    expect(find.byType(MosaicScreen), findsOneWidget);
  });

  testWidgets('mosaic screen lists finished panels', (t) async {
    final db = await openTestDb(t, seed: seedMosaic(250));
    await pumpMeskApp(t, db, '/bugun');
    await pushRoute(t, '/mozaik');

    expect(find.text('Pano 3'), findsOneWidget);
    expect(find.text('10/120 karo · Çapraz deseni'), findsWidgets);
    expect(find.text('Beden %40'), findsOneWidget);
    expect(find.text('Zihin %20'), findsOneWidget);
    expect(find.text('Yaratıcılık %20'), findsOneWidget);
    expect(find.text('Tamamlanan panolar'), findsOneWidget);
    expect(_galleryPanels(), findsNWidgets(2));
    // Newest first.
    final panels = t.widgetList<MosaicPanelView>(_galleryPanels()).toList();
    expect([for (final p in panels) p.panel.index], [1, 0]);

    await tapVisible(t, find.byKey(const ValueKey('mosaic-panel-0')));
    expect(find.text('1 Şubat – 8 Nisan 2026'), findsOneWidget);
    expect(find.text('50 saat'), findsOneWidget);
  });

  testWidgets('a first empty panel guides to the first tile', (t) async {
    final db = await openTestDb(t, seed: seedMosaic(0));
    await pumpMeskApp(t, db, '/bugun');
    expect(find.text('Pano 1 · 0/120 karo'), findsOneWidget);
    await pushRoute(t, '/mozaik');
    expect(find.textContaining('25 dakikalık'), findsOneWidget);
    await tapVisible(t, find.text('Odaklan'));
    expect(currentLocation(t), '/odak');
  });

  testWidgets('session sheet shows +1 karo', (t) async {
    final db = await openTestDb(
      t,
      seed: (db) async {
        await seedMosaic(0)(db);
        await KvRepo(db).saveTimer(
          TimerMachine.start(
            mode: TimerMode.free,
            skillId: 'gitar',
            now: demoClock().utc.subtract(const Duration(minutes: 25)),
          ),
        );
      },
    );
    await pumpPhone(
      t,
      const FocusScreen(),
      overrides: appOverrides(db, demoClock()),
    );
    await t.tap(find.text('Bitir'));
    await t.pumpAndSettle();
    expect(find.text('25 dk'), findsOneWidget);
    expect(find.text('+1 karo'), findsOneWidget);

    // Trimmed below 25 minutes, no tile.
    await t.drag(
      find.byKey(const ValueKey('summary-trim')),
      const Offset(-2000, 0),
    );
    await t.pumpAndSettle();
    expect(find.text('1 dk'), findsOneWidget);
    expect(find.textContaining('karo'), findsNothing);
  });

  testWidgets('no overflow at text scale 1.3', (t) async {
    t.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    final db = await openTestDb(t, seed: seedMosaic(250));
    await pumpMeskApp(t, db, '/bugun');
    await tapVisible(t, find.byType(MosaicCard));
    expect(t.takeException(), isNull);
    expect(currentLocation(t), '/mozaik');
    await tapVisible(t, find.byKey(const ValueKey('mosaic-panel-1')));
    expect(t.takeException(), isNull);
    expect(find.text('9 Nisan – 13 Haziran 2026'), findsOneWidget);
  });

  testWidgets('mosaic screen', (t) async {
    final db = await openTestDb(t, seed: seedMosaic(250));
    await pumpPhone(
      t,
      const MosaicScreen(),
      overrides: appOverrides(db, demoClock()),
    );
    await expectGolden(t, 'mosaic_screen');
  }, tags: 'golden');
}
