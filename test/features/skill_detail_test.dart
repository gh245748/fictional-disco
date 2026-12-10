import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mesk/data/db.dart';
import 'package:mesk/data/entries_repo.dart';
import 'package:mesk/data/kv_repo.dart';
import 'package:mesk/data/log_pipeline.dart';
import 'package:mesk/data/skills_repo.dart';
import 'package:mesk/domain/level_curve.dart';
import 'package:mesk/domain/models.dart';
import 'package:mesk/domain/stats.dart';
import 'package:mesk/features/skills/activity_heatmap.dart';
import 'package:mesk/features/skills/level_path_screen.dart';
import 'package:mesk/features/skills/skill_detail_screen.dart';
import 'package:mesk/ui/theme.dart';

import '../support/app_harness.dart';
import '../support/demo_data.dart';
import '../support/golden.dart';

TimeEntry _entry(
  String id,
  DateTime startedAt,
  int seconds, {
  String skillId = 'ney',
  EntrySource source = EntrySource.manual,
  int offsetMinutes = 180,
}) => TimeEntry(
  id: id,
  skillId: skillId,
  startedAt: startedAt,
  endedAt: startedAt.add(Duration(seconds: seconds)),
  offsetMinutes: offsetMinutes,
  seconds: seconds,
  source: source,
  pomodoros: 0,
);

/// One skill, "Ney", with [hours] of prior experience.
Future<void> Function(MeskDb) _neyWith(int hours) => (db) async {
  await SkillsRepo(db).put(
    Skill(
      id: 'ney',
      name: 'Ney',
      primary: Stat.yaraticilik,
      createdAt: DateTime.utc(2026),
    ),
  );
  await EntriesRepo(db).put(
    _entry(
      'ney-1',
      DateTime.utc(2026, 1, 2, 6),
      hours * 3600,
      source: EntrySource.prior,
    ),
  );
  await KvRepo(db).saveSettings(const AppSettings(onboarded: true));
  await LogPipeline(db, demoClock()).recomputeAll();
};

Color? _color(WidgetTester t, String text) =>
    t.widget<Text>(find.text(text)).style?.color;

void main() {
  testWidgets('detail shows level, no level name, remaining', (t) async {
    final db = await openTestDb(t);
    await pumpMeskApp(t, db, '/yetenekler/yazilim');
    expect(find.text('Yazılım'), findsOneWidget);
    expect(find.text('Sv. 47'), findsOneWidget);
    expect(find.text('Rehber'), findsNothing);
    expect(find.text('KALFALIK'), findsNothing);
    expect(find.text('4 sa 41 dk kaldı'), findsOneWidget);
    expect(find.text('161 sa tecrübe · 161 sa gerçek'), findsOneWidget);
    expect(
      find.text('Sıradaki: Sv. 48 · ${thresholdSeconds(48) ~/ 3600} saat'),
      findsOneWidget,
    );
    expect(find.textContaining('Unvan'), findsNothing);
    expect(find.text('Başlat'), findsOneWidget);
    // Linked skills as chips.
    for (final name in ['İngilizce', 'Okuma', 'Satranç']) {
      expect(
        find.descendant(of: find.byType(ActionChip), matching: find.text(name)),
        findsOneWidget,
      );
    }
  });

  testWidgets('experience and real time differ with bonus', (t) async {
    final db = await openTestDb(t);
    await pumpMeskApp(t, db, '/yetenekler/ingilizce');
    expect(find.text('Sv. 23'), findsOneWidget);
    expect(find.text('Marifetli'), findsNothing);
    expect(find.text('29,4 sa tecrübe · 27,1 sa gerçek'), findsOneWidget);
  });

  testWidgets('next level is shown as level and hours', (t) async {
    // 62 h is level 32 (Sv. 33 starts at 66 h).
    final db = await openTestDb(t, seed: _neyWith(62));
    await pumpMeskApp(t, db, '/yetenekler/ney');
    expect(find.text('Sv. 32'), findsOneWidget);
    expect(find.text('Sıradaki: Sv. 33 · 66 saat'), findsOneWidget);
    expect(find.text('Seviye yolu'), findsOneWidget);
    expect(find.textContaining('Unvan'), findsNothing);
  });

  testWidgets('next hidden tier is shown by its hours', (t) async {
    final db = await openTestDb(t, seed: _neyWith(1500));
    await pumpMeskApp(t, db, '/yetenekler/ney');
    expect(find.text('Sv. 99'), findsOneWidget);
    expect(find.text('Pir'), findsNothing);
    expect(find.text('Sıradaki: 2.500 saat'), findsOneWidget);
    // 500 of the 1500 h between level 99 and 2500 h.
    expect(find.text('%33 · 1.000 sa kaldı'), findsOneWidget);

    await tapVisible(t, find.text('Seviye yolu'));
    expect(currentLocation(t), '/yetenekler/ney/unvanlar');
    await t.scrollUntilVisible(find.text('10.000 saat'), 400);
    await t.pumpAndSettle();
    for (final label in ['2.500 saat', '5.000 saat', '10.000 saat']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    expect(_color(t, '2.500 saat'), MeskColors.faint);
  });

  testWidgets('reached hidden tier shows as a label and a gold mark', (
    t,
  ) async {
    final db = await openTestDb(t, seed: _neyWith(2600));
    await pumpMeskApp(t, db, '/yetenekler/ney');
    expect(find.text('2.500 SAAT'), findsOneWidget); // level card label
    expect(find.text('Sıradaki: 5.000 saat'), findsOneWidget);
    await t.scrollUntilVisible(find.text('2,5'), 300);
    await t.pumpAndSettle();
    expect(find.text('2,5'), findsOneWidget);
  });

  testWidgets('reached hidden tier is a bright row on the level path', (
    t,
  ) async {
    final db = await openTestDb(t, seed: _neyWith(2600));
    await pumpMeskApp(t, db, '/yetenekler/ney');
    await tapVisible(t, find.text('Seviye yolu'));
    await t.scrollUntilVisible(find.text('2.500 saat'), 400);
    await t.pumpAndSettle();
    expect(_color(t, '2.500 saat'), MeskColors.accent);
  });

  testWidgets('level path hides hidden tiers before level 99', (t) async {
    final db = await openTestDb(t);
    await pumpMeskApp(t, db, '/yetenekler/ingilizce/unvanlar');
    await t.drag(find.byType(Scrollable).first, const Offset(0, -20000));
    await t.pumpAndSettle();
    expect(find.text('Sv. 99'), findsOneWidget);
    expect(find.textContaining('2.500 saat'), findsNothing);
  });

  testWidgets('level path lists Sv. 1-99 with hours, reached bright', (
    t,
  ) async {
    final db = await openTestDb(t);
    await pumpMeskApp(t, db, '/yetenekler/ingilizce/unvanlar');
    expect(find.text('Seviye yolu'), findsOneWidget);
    expect(find.text('Sv. 1'), findsOneWidget);
    expect(_color(t, 'Sv. 1'), MeskColors.text);
    // Level rows were written by the demo seed at the demo clock's time.
    expect(find.text('21 Kasım 2026'), findsWidgets);
    await t.scrollUntilVisible(find.text('Sv. 23'), 300);
    await t.pumpAndSettle();
    expect(_color(t, 'Sv. 23'), MeskColors.text); // current level
    await t.scrollUntilVisible(find.text('Sv. 25'), 100);
    await t.pumpAndSettle();
    expect(_color(t, 'Sv. 25'), MeskColors.faint);
    await t.scrollUntilVisible(find.text('Sv. 50'), 300);
    await t.pumpAndSettle();
    expect(thresholdSeconds(50) ~/ 3600, 183);
    expect(find.text('183 saat'), findsOneWidget);
  });

  testWidgets('Başlat opens focus with the skill', (t) async {
    final db = await openTestDb(t);
    await pumpMeskApp(t, db, '/yetenekler/yazilim');
    await tapVisible(t, find.text('Başlat'));
    expect(currentLocation(t), '/odak?skill=yazilim');
  });

  testWidgets('Hedef koy opens the goal page', (t) async {
    final db = await openTestDb(t);
    await pumpMeskApp(t, db, '/yetenekler/yazilim');
    await tapVisible(t, find.text('Hedef koy'));
    expect(currentLocation(t), '/hedef/yazilim');
  });

  testWidgets('entry list shows rows and opens the editor', (t) async {
    final db = await openTestDb(t);
    await pumpMeskApp(t, db, '/yetenekler/hitabet');
    final row = find.byKey(const ValueKey('entry-hitabet-1'));
    await t.scrollUntilVisible(row, 300);
    await t.pumpAndSettle();
    expect(
      find.descendant(of: row, matching: find.text('2 Nisan 2026')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: row, matching: find.text('Elle')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: row, matching: find.text('1 sa 24 dk')),
      findsOneWidget,
    );
    await tapVisible(t, row);
    expect(currentLocation(t), '/kayit/hitabet-1');
  });

  testWidgets('swiping an entry deletes it after confirmation', (t) async {
    final db = await openTestDb(t);
    await pumpMeskApp(t, db, '/yetenekler/hitabet');
    final row = find.byKey(const ValueKey('entry-hitabet-1'));
    await t.scrollUntilVisible(row, 300);
    await t.pumpAndSettle();

    await t.drag(row, const Offset(-500, 0));
    await t.pumpAndSettle();
    expect(find.text('Kayıt silinsin mi?'), findsOneWidget);
    await t.tap(find.text('Vazgeç'));
    await t.pumpAndSettle();
    expect(row, findsOneWidget);

    await t.drag(row, const Offset(-500, 0));
    await t.pumpAndSettle();
    await t.tap(find.text('Sil'));
    await t.pumpAndSettle();
    expect(await t.runAsync(() => EntriesRepo(db).get('hitabet-1')), isNull);
    expect(row, findsNothing);
    expect(find.text('Henüz kayıt yok. İlk çalışmanı ekle.'), findsOneWidget);
  });

  testWidgets('skill detail', (t) async {
    final db = await openTestDb(t);
    await pumpPhone(
      t,
      const SkillDetailScreen(skillId: 'ingilizce'),
      overrides: appOverrides(db, demoClock()),
      // Tall enough to show the 16-week heatmap under the goal card.
      height: 1500,
    );
    await expectGolden(t, 'skill_detail');
  }, tags: 'golden');

  testWidgets('level path', (t) async {
    final db = await openTestDb(t);
    await pumpPhone(
      t,
      const LevelPathScreen(skillId: 'ingilizce'),
      overrides: appOverrides(db, demoClock()),
    );
    await expectGolden(t, 'level_path');
  }, tags: 'golden');

  testWidgets('heatmap section: summary lines and tap snack', (t) async {
    final db = await openTestDb(
      t,
      seed: (db) async {
        await _neyWith(1)(db);
        final repo = EntriesRepo(db);
        // 12 Nov 10:00 local, 1 sa 20 dk.
        await repo.put(_entry('h1', DateTime.utc(2026, 11, 12, 7), 4800));
        await repo.put(_entry('h2', DateTime.utc(2026, 11, 20, 7), 900));
        await repo.put(_entry('h3', DateTime.utc(2026, 11, 21, 7), 600));
        await LogPipeline(db, demoClock()).recomputeAll();
      },
    );
    await pumpMeskApp(t, db, '/yetenekler/ney');
    await t.scrollUntilVisible(find.text('Son 16 haftada 3 gün çalıştın'), 300);
    await t.pumpAndSettle();

    expect(find.text('Son 16 hafta'), findsOneWidget);
    expect(find.text('Son 12 hafta'), findsNothing);
    // Week of 16 Nov: 15 + 10 min. The first tracked day (12 Nov, prior
    // experience aside) leaves one complete week: an 80 min average.
    expect(
      find.text('Bu hafta 25 dk · haftalık ortalama 1 sa 20 dk'),
      findsOneWidget,
    );
    for (final l in ['Pzt', 'Çar', 'Cum', 'Kas', 'Eki']) {
      expect(find.text(l), findsOneWidget, reason: l);
    }

    await t.tap(find.bySemanticsLabel('12 Kasım, 1 sa 20 dk'));
    await t.pump();
    expect(find.text('12 Kasım · 1 sa 20 dk'), findsOneWidget);

    await t.tap(find.bySemanticsLabel('13 Kasım, çalışma yok'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    expect(find.text('13 Kasım · çalışma yok'), findsOneWidget);
    expect(find.byType(ActivityHeatmap), findsOneWidget);
  });
}
