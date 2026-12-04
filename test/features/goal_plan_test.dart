import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mesk/data/db.dart';
import 'package:mesk/data/entries_repo.dart';
import 'package:mesk/data/goals_repo.dart';
import 'package:mesk/domain/format.dart';
import 'package:mesk/domain/goal_plan.dart';
import 'package:mesk/domain/models.dart';
import 'package:mesk/features/goals/goal_plan_providers.dart';
import 'package:mesk/features/goals/goal_plan_screen.dart';
import 'package:mesk/features/goals/week_strip.dart';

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

Future<void> _pumpScreen(WidgetTester t, MeskDb db, String goalId) => pumpPhone(
  t,
  GoalPlanScreen(goalId: goalId),
  overrides: appOverrides(db, demoClock()),
);

void main() {
  testWidgets('shows the week of a goal with a deadline', (t) async {
    final db = await openTestDb(t);
    await _pumpScreen(t, db, 'g-ingilizce');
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
    await _pumpScreen(t, db, 'g-gitar');

    expect(find.text('3 haftadır tempodasın'), findsOneWidget);
    expect(find.text('0 dk / 5 sa'), findsOneWidget);
    // Weeks of 19 Oct (target 0, not met) and 26 Oct, 2 Nov, 9 Nov (met).
    expect(find.byIcon(Icons.check), findsNWidgets(3));
    expect(find.byIcon(Icons.close), findsOneWidget);
    expect(find.text('Gelecek haftalar'), findsNothing);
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

  testWidgets('active plans: behind first, then nearest deadline', (t) async {
    final db = await openTestDb(t, seed: _seedStreak);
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
    final ids = [for (final p in plans) p.goal.id];
    expect(ids, containsAll(['g-gitar', 'g-ingilizce']));
    final ranks = [
      for (final p in plans) p.plan.pace == WeekPace.behind ? 0 : 1,
    ];
    expect(ranks, [...ranks]..sort());
    // Among goals in the same pace group, a deadline comes before none.
    for (final rank in [0, 1]) {
      final group = [
        for (final p in plans)
          if ((p.plan.pace == WeekPace.behind ? 0 : 1) == rank) p,
      ];
      final firstNone = group.indexWhere((p) => p.goal.deadline == null);
      if (firstNone >= 0) {
        expect(
          group.skip(firstNone).every((p) => p.goal.deadline == null),
          isTrue,
        );
      }
    }
  });

  testWidgets('the goal card opens the plan', (t) async {
    final db = await openTestDb(t);
    await pumpMeskApp(t, db, '/yetenekler/ingilizce');
    await tapVisible(t, find.text('Haftalık plan'));
    expect(currentLocation(t), '/plan/g-ingilizce');
    expect(find.text('Bu hafta'), findsOneWidget);
  });

  group('goldens', () {
    testWidgets('goal plan', (t) async {
      final db = await openTestDb(t);
      await _pumpScreen(t, db, 'g-ingilizce');
      await expectGolden(t, 'goal_plan');
    }, tags: 'golden');
  });
}
