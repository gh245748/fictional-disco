import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mesk/ui/pixel/pixel_glyphs.dart';
import 'package:mesk/data/db.dart';
import 'package:mesk/data/entries_repo.dart';
import 'package:mesk/data/goals_repo.dart';
import 'package:mesk/domain/day.dart';
import 'package:mesk/domain/format.dart';
import 'package:mesk/domain/goal_plan.dart';
import 'package:mesk/domain/models.dart';
import 'package:mesk/features/goals/goal_plan_providers.dart';
import 'package:mesk/features/goals/goal_plan_screen.dart';
import 'package:mesk/features/goals/week_strip.dart';
import 'package:mesk/ui/widgets/progress_bar.dart';

import '../support/pixel_finders.dart';
import '../support/app_harness.dart';
import '../support/demo_data.dart';
import '../support/golden.dart';

/// The demo data plus a goal without deadline on Gitar, created on Monday
/// 19 October with 5 h in each of the four weeks that follow, so three weeks
/// in a row met the pace of the week before.
Future<void> _seedStreak(MeskDb db) async {
  await seedDemo(db);
  await GoalsRepo(db).put(
    Goal(
      id: 'g-gitar',
      skillId: 'gitar',
      targetSeconds: 200 * 3600,
      createdAt: DateTime.utc(2026, 10, 19, 6),
    ),
  );
  final entries = EntriesRepo(db);
  var i = 0;
  for (final day in [
    DateTime.utc(2026, 10, 19, 6),
    DateTime.utc(2026, 10, 26, 6),
    DateTime.utc(2026, 11, 2, 6),
    DateTime.utc(2026, 11, 9, 6),
  ]) {
    await entries.put(
      TimeEntry(
        id: 'gitar-plan-${i++}',
        skillId: 'gitar',
        startedAt: day,
        endedAt: day.add(const Duration(hours: 5)),
        offsetMinutes: 180,
        seconds: 5 * 3600,
        source: EntrySource.manual,
        pomodoros: 0,
      ),
    );
  }
}

Future<void> _pumpScreen(
  WidgetTester t,
  MeskDb db,
  String goalId, {
  double height = 844,
}) => pumpPhone(
  t,
  GoalPlanScreen(goalId: goalId),
  overrides: appOverrides(db, demoClock()),
  height: height,
);

void main() {
  testWidgets('shows the week of a goal with a deadline', (t) async {
    final db = await openTestDb(t);
    await _pumpScreen(t, db, 'g-ingilizce', height: 1400);
    final view = t.container().read(goalPlanProvider('g-ingilizce')).value!;
    final plan = view.plan;

    expect(find.text('İngilizce'), findsWidgets);
    expect(find.text('Bu hafta'), findsOneWidget);
    expect(
      find.text(
        '${formatDuration(plan.weekDoneSeconds)} / '
        '${formatDuration(plan.weekTargetSeconds)}',
      ),
      findsOneWidget,
    );
    for (final d in ['Pzt', 'Sal', 'Çar', 'Per', 'Cum', 'Cmt', 'Paz']) {
      expect(
        find.descendant(of: find.byType(WeekStrip), matching: find.text(d)),
        findsOneWidget,
      );
    }
    expect(find.text('Gelecek haftalar'), findsOneWidget);
    expect(find.text('${plan.upcomingWeeks.length} hafta'), findsOneWidget);
    expect(plan.upcomingWeeks, isNotEmpty);
  });

  testWidgets('streak and past weeks of a goal without deadline', (t) async {
    final db = await openTestDb(t, seed: _seedStreak);
    await _pumpScreen(t, db, 'g-gitar', height: 1400);

    expect(find.text('Üst üste 3 hafta hedef tamam'), findsOneWidget);
    expect(find.text('0 dk / 5 sa'), findsOneWidget);
    // Weeks of 26 Oct, 2 Nov, 9 Nov met; 19 Oct had no target yet, so it is
    // shown neutrally, not as missed.
    expect(findGlyph(PixelGlyph.check), findsNWidgets(3));
    expect(findGlyph(PixelGlyph.close), findsNothing);
    expect(find.text('5 sa — hedef yoktu'), findsOneWidget);
    expect(find.text('Gelecek haftalar'), findsNothing);
  });

  testWidgets('a hard catch-up offers a later deadline', (t) async {
    final db = await openTestDb(
      t,
      seed: (db) async {
        await seedDemo(db);
        await GoalsRepo(db).put(
          Goal(
            id: 'g-yoga',
            skillId: 'yoga',
            targetSeconds: 52 * 3600,
            deadline: const LocalDay(2026, 11, 22),
            createdAt: DateTime.utc(2026, 11, 16, 6),
          ),
        );
      },
    );
    await _pumpScreen(t, db, 'g-yoga');
    expect(
      find.text(
        'Bu hafta hedefe yetişmek zor; son tarihi uzatmayı düşünebilirsin.',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('yeter'), findsNothing);
    await tapVisible(t, find.byKey(const ValueKey('plan-extend')));
    expect(find.byType(DatePickerDialog), findsOneWidget);
    await t.tap(find.text('Tamam'));
    await t.pumpAndSettle();
    final extended = (await t.runAsync(() => GoalsRepo(db).get('g-yoga')))!;
    // A week after the old deadline.
    expect(extended.deadline, const LocalDay(2026, 11, 29));
  });

  testWidgets('a goal without a past week invites to start', (t) async {
    final db = await openTestDb(
      t,
      seed: (db) async {
        await seedDemo(db);
        await GoalsRepo(db).put(
          Goal(
            id: 'g-yoga',
            skillId: 'yoga',
            targetSeconds: 50 * 3600,
            createdAt: DateTime.utc(2026, 11, 21, 6),
          ),
        );
      },
    );
    await _pumpScreen(t, db, 'g-yoga');
    expect(
      find.text('İlk haftanı başlat; tempon buradan çıkacak.'),
      findsOneWidget,
    );
  });

  testWidgets('changing a study day stores it and recomputes the plan', (
    t,
  ) async {
    final db = await openTestDb(t);
    await _pumpScreen(t, db, 'g-ingilizce');
    final before = t
        .container()
        .read(goalPlanProvider('g-ingilizce'))
        .value!
        .plan
        .weekTargetSeconds;

    await tapVisible(t, find.byKey(const ValueKey('plan-day-6')));

    final stored = (await t.runAsync(() => GoalsRepo(db).get('g-ingilizce')))!;
    expect(stored.planWeekdays, {6});
    final after = t
        .container()
        .read(goalPlanProvider('g-ingilizce'))
        .value!
        .plan
        .weekTargetSeconds;
    expect(after, isNot(before));
    expect(
      find.textContaining(formatDuration(after), findRichText: true),
      findsWidgets,
    );
  });

  testWidgets('active plans: behind first, nearest deadline, none last', (
    t,
  ) async {
    final created = DateTime.utc(2026, 11, 21, 6);
    Goal g(String id, String skill, {LocalDay? deadline}) => Goal(
      id: id,
      skillId: skill,
      targetSeconds: 50 * 3600,
      deadline: deadline,
      createdAt: created,
    );
    final db = await openTestDb(
      t,
      seed: (db) async {
        await seedDemo(db);
        final repo = GoalsRepo(db);
        await repo.put(
          g('g-late', 'kosu', deadline: const LocalDay(2027, 3, 1)),
        );
        await repo.put(g('g-none', 'fitness'));
        await repo.put(
          g('g-b', 'yoga', deadline: const LocalDay(2026, 12, 20)),
        );
        await repo.put(
          g('g-a', 'meditasyon', deadline: const LocalDay(2026, 12, 20)),
        );
        await repo.put(
          g('g-expired', 'cizim', deadline: const LocalDay(2026, 11, 20)),
        );
      },
    );
    await pumpPhone(
      t,
      Consumer(
        builder: (_, ref, _) {
          ref.watch(activeGoalPlansProvider);
          return const SizedBox();
        },
      ),
      overrides: appOverrides(db, demoClock()),
    );
    final plans = t.container().read(activeGoalPlansProvider).value!;
    // Goals created today have nothing due before today: all on pace; the
    // demo goal (created 1 Nov, nothing this week yet) is behind.
    expect(plans.first.goal.id, 'g-ingilizce');
    expect(plans.first.plan.pace, WeekPace.behind);
    expect(
      [for (final p in plans) p.goal.id],
      ['g-ingilizce', 'g-a', 'g-b', 'g-late', 'g-none'],
    );
  });

  testWidgets('the goal card opens the plan', (t) async {
    final db = await openTestDb(t);
    await pumpMeskApp(t, db, '/yetenekler/ingilizce');
    await tapVisible(t, find.text('Haftalık plan'));
    expect(currentLocation(t), '/plan/g-ingilizce');
    expect(find.text('Bu hafta'), findsOneWidget);
  });

  testWidgets('week progress bar and today number', (t) async {
    final db = await openTestDb(t);
    await _pumpScreen(t, db, 'g-ingilizce');
    final plan = t
        .container()
        .read(goalPlanProvider('g-ingilizce'))
        .value!
        .plan;
    final bar = t.widget<MeskProgressBar>(find.byType(MeskProgressBar));
    expect(
      bar.value,
      closeTo(plan.weekDoneSeconds / plan.weekTargetSeconds, 1e-9),
    );
    expect(
      find.descendant(of: find.byType(WeekStrip), matching: find.text('20 dk')),
      findsOneWidget,
    );
  });

  testWidgets('fits at text scale 1.3', (t) async {
    final db = await openTestDb(t, seed: _seedStreak);
    t.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await _pumpScreen(t, db, 'g-ingilizce');
    expect(t.takeException(), isNull);
    await _pumpScreen(t, db, 'g-gitar');
    expect(t.takeException(), isNull);
  });

  group('goldens', () {
    testWidgets('goal plan', (t) async {
      final db = await openTestDb(t);
      await _pumpScreen(t, db, 'g-ingilizce');
      await expectGolden(t, 'goal_plan');
    }, tags: 'golden');
  });
}
