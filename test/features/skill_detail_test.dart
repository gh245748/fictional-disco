import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mesk/app/app.dart';
import 'package:mesk/app/router.dart';
import 'package:mesk/data/db.dart';
import 'package:mesk/data/entries_repo.dart';
import 'package:mesk/data/goals_repo.dart';
import 'package:mesk/data/kv_repo.dart';
import 'package:mesk/data/log_pipeline.dart';
import 'package:mesk/data/skills_repo.dart';
import 'package:mesk/domain/day.dart';
import 'package:mesk/domain/format.dart';
import 'package:mesk/domain/level_curve.dart';
import 'package:mesk/domain/models.dart';
import 'package:mesk/domain/stats.dart';
import 'package:mesk/features/goals/goal_card.dart';
import 'package:mesk/features/goals/goal_plan_providers.dart';
import 'package:mesk/features/skills/activity_heatmap.dart';
import 'package:mesk/features/skills/level_path_screen.dart';
import 'package:mesk/features/skills/progress/progress_card.dart';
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
    expect(find.textContaining('Unvan'), findsNothing);
    expect(find.text('Başlat'), findsOneWidget);
    await t.scrollUntilVisible(
      find.text('Sıradaki: Sv. 48 · ${levelHoursLabel(48)}'),
      300,
    );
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
    await t.scrollUntilVisible(find.text('Seviye yolu'), 300);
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
    expect(find.text('2.500 saat aşıldı'), findsOneWidget);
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

  group('progress cards', () {
    testWidgets('sit below the level card and above the goal area', (t) async {
      final db = await openTestDb(t);
      setPhoneView(t, height: 3000);
      await pumpMeskApp(t, db, '/yetenekler/ingilizce');
      t.view.physicalSize = const Size(780, 6000);
      await t.pumpAndSettle();
      expect(find.byType(ProgressCard), findsOneWidget);
      expect(find.byType(DailyCard), findsOneWidget);
      final level = t.getTopLeft(find.text('Sv. 23')).dy;
      final progress = t.getTopLeft(find.byType(ProgressCard)).dy;
      final daily = t.getTopLeft(find.byType(DailyCard)).dy;
      final goal = t.getTopLeft(find.byType(GoalCard)).dy;
      expect(level, lessThan(progress));
      expect(progress, lessThan(daily));
      expect(daily, lessThan(goal));
    });

    testWidgets('a skill without entries shows neither card', (t) async {
      final db = await openTestDb(
        t,
        seed: (db) async {
          await _neyWith(1)(db);
          await EntriesRepo(db).delete('ney-1');
          await LogPipeline(db, demoClock()).recomputeAll();
        },
      );
      await pumpMeskApp(t, db, '/yetenekler/ney');
      expect(find.byType(ProgressCard), findsNothing);
      expect(find.byType(DailyCard), findsNothing);
      await t.scrollUntilVisible(
        find.text('Henüz kayıt yok. İlk çalışmanı ekle.'),
        300,
      );
      expect(find.text('Henüz kayıt yok. İlk çalışmanı ekle.'), findsOneWidget);
    });

    testWidgets('the chosen range survives leaving and reopening', (t) async {
      final db = await openTestDb(t);
      await pumpMeskApp(t, db, '/yetenekler/ingilizce');
      ChartRange shown() =>
          t.widget<ProgressCard>(find.byType(ProgressCard)).range;
      expect(shown(), ChartRange.all);
      await tapVisible(t, find.text('3 ay'));
      await t.pumpAndSettle();
      expect(shown(), ChartRange.months3);

      final router = ProviderScope.containerOf(t.element(find.byType(MeskApp)))
          .read(routerProvider);
      router.go('/yetenekler');
      await t.pumpAndSettle();
      expect(find.byType(ProgressCard), findsNothing);
      router.go('/yetenekler/ingilizce');
      await t.pumpAndSettle();
      expect(shown(), ChartRange.months3);

      // Another skill keeps its own default.
      router.go('/yetenekler/yazilim');
      await t.pumpAndSettle();
      expect(shown(), ChartRange.all);
    });

    /// English with a goal of [hours] due on [deadline] (demo today: Sat
    /// 21 Nov 2026), on [weekdays] (empty: every day).
    Future<MeskDb> pumpLateGoal(
      WidgetTester t, {
      required int hours,
      required LocalDay deadline,
      Set<int> weekdays = const {},
    }) async {
      final db = await openTestDb(
        t,
        seed: (db) async {
          await seedDemo(db);
          await GoalsRepo(db).put(
            Goal(
              id: 'g-ingilizce',
              skillId: 'ingilizce',
              targetSeconds: hours * 3600,
              deadline: deadline,
              createdAt: DateTime.utc(2026, 11, 1),
              planWeekdays: weekdays,
            ),
          );
        },
      );
      setPhoneView(t, height: 3000);
      await pumpMeskApp(t, db, '/yetenekler/ingilizce');
      t.view.physicalSize = const Size(780, 6000);
      await t.pumpAndSettle();
      return db;
    }

    Finder extendIn(Type card) => find.descendant(
      of: find.byType(card),
      matching: find.text('Tarihi uzat'),
    );

    String? chartLate(WidgetTester t) => t
        .widgetList<Text>(
          find.descendant(
            of: find.byType(ProgressCard),
            matching: find.textContaining('Yetişmek için'),
          ),
        )
        .map((w) => w.data)
        .firstOrNull;

    String? cardToday(WidgetTester t) => t
        .widgetList<Text>(
          find.descendant(
            of: find.byType(GoalCard),
            matching: find.textContaining(' yeter'),
          ),
        )
        .map((w) => w.data)
        .firstOrNull;

    testWidgets('deadline 3 days away: no minutes, one "Tarihi uzat"', (
      t,
    ) async {
      await pumpLateGoal(t, hours: 200, deadline: const LocalDay(2026, 11, 24));
      expect(find.textContaining('gün geç'), findsOneWidget);
      expect(chartLate(t), isNull);
      expect(find.textContaining('yeter'), findsNothing);
      expect(find.textContaining('zor; son tarihi uzatmayı'), findsOneWidget);
      expect(find.text('Tarihi uzat'), findsOneWidget);
      expect(extendIn(GoalCard), findsOneWidget);
      expect(extendIn(ProgressCard), findsNothing);
    });

    testWidgets('deadline 40 days away: chart and card say the same', (
      t,
    ) async {
      await pumpLateGoal(t, hours: 125, deadline: const LocalDay(2026, 12, 31));
      final chart = chartLate(t);
      final card = cardToday(t);
      expect(chart, isNotNull, reason: 'the chart is late');
      expect(card, isNotNull);
      final x = RegExp(r'günde (.*) yeter').firstMatch(chart!)!.group(1);
      expect(card, 'Bugün $x yeter.');
      // The card has no extend action of its own here, so the chart keeps its.
      expect(extendIn(GoalCard), findsNothing);
      expect(extendIn(ProgressCard), findsOneWidget);
      expect(find.text('Tarihi uzat'), findsOneWidget);
    });

    testWidgets('Mon/Wed/Fri plan: the figure is per study day', (t) async {
      await pumpLateGoal(
        t,
        hours: 125,
        deadline: const LocalDay(2026, 12, 31),
        weekdays: {1, 3, 5},
      );
      final chart = chartLate(t)!;
      // Saturday is off the plan: the card gives no figure for today.
      expect(cardToday(t), isNull);
      expect(
        find.text('Bugün plan dışı; çalışırsan öne geçersin.'),
        findsOneWidget,
      );
      final plan = t.container().read(goalPlanProvider('g-ingilizce')).value!;
      expect(
        chart,
        'Yetişmek için günde ${formatDuration(plan.plan.requiredPerPlanDaySeconds)} yeter.',
      );
      // Three study days a week ask for more per day than seven would.
      expect(plan.plan.requiredPerPlanDaySeconds, greaterThan(2 * 3600));
    });

    testWidgets('a late goal offers the extend-deadline flow', (t) async {
      final db = await pumpLateGoal(
        t,
        hours: 200,
        deadline: const LocalDay(2026, 11, 30),
      );
      // The goal card offers it; the chart leaves it to the card.
      expect(extendIn(ProgressCard), findsNothing);
      await tapVisible(t, extendIn(GoalCard));
      await t.pumpAndSettle();
      expect(find.byType(DatePickerDialog), findsOneWidget);
      await t.tap(find.text('Tamam'));
      await t.pumpAndSettle();
      final saved = (await t.runAsync(() => GoalsRepo(db).get('g-ingilizce')))!;
      expect(saved.deadline, const LocalDay(2026, 12, 7));
    });
  });

  testWidgets('skill detail', (t) async {
    final db = await openTestDb(t);
    await pumpPhone(
      t,
      const SkillDetailScreen(skillId: 'ingilizce'),
      overrides: appOverrides(db, demoClock()),
      // Tall enough to show the cards and the 16-week heatmap.
      height: 2300,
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
    await t.scrollUntilVisible(find.text('Son 16 hafta'), -100);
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
