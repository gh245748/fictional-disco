import 'package:flutter_test/flutter_test.dart';
import 'package:mesk/domain/day.dart';
import 'package:mesk/domain/goal_plan.dart';
import 'package:mesk/domain/models.dart';

Goal goal({required int target, LocalDay? deadline}) => Goal(
  id: 'g1',
  skillId: 's1',
  targetSeconds: target,
  deadline: deadline,
  createdAt: DateTime.utc(2026, 11, 1),
);

void main() {
  // 2026-11-30 is a Monday.
  const mon = LocalDay(2026, 11, 30);
  const h = 3600;
  final fourWeeksEnd = mon.addDays(27); // Sunday of the 4th week

  GoalWeekPlan plan(
    Goal g, {
    int real = 0,
    Map<LocalDay, int> tracked = const {},
    LocalDay today = mon,
    LocalDay created = mon,
    Set<int> weekdays = const {},
  }) => goalWeekPlan(
    g,
    realSeconds: real,
    trackedByDay: tracked,
    today: today,
    createdDay: created,
    planWeekdays: weekdays,
  );

  test('even plan over 7-day weeks', () {
    final p = plan(goal(target: 100 * h, deadline: fourWeeksEnd));
    expect(p.days, hasLength(7));
    expect(p.days.every((d) => d.plannedSeconds == 12900), isTrue);
    expect(p.requiredPerPlanDaySeconds, 12900);
    expect(p.weekTargetSeconds, 90300);
    expect(p.pace, WeekPace.onPace);
    expect(p.pastWeeks, isEmpty);
    expect(p.upcomingWeeks, hasLength(3));
    expect(p.upcomingWeeks.every((w) => w.targetSeconds == 90300), isTrue);
    expect(p.upcomingWeeks.first.weekStart, mon.addDays(7));
    expect(p.days.first.isToday, isTrue);
    expect(p.days[1].isFuture, isTrue);
  });

  test('target fixed during the week', () {
    final g = goal(target: 100 * h, deadline: fourWeeksEnd);
    final tue = mon.addDays(1);
    final p = plan(g, real: 3 * h, tracked: {mon: 3 * h}, today: tue);
    expect(p.weekTargetSeconds, 90300);
    expect(p.weekDoneSeconds, 3 * h);
    // (90300 - 10800) / 6 = 13250 s -> 221 min
    expect(p.todaySuggestionSeconds, 13260);
    expect(p.todayIsPlanDay, isTrue);
  });

  test('behind and ahead use a 10 % tolerance', () {
    final g = goal(target: 100 * h, deadline: fourWeeksEnd);
    final thu = mon.addDays(3);
    // Expected by Thursday: 3 x 12900 = 38700; tolerance 9030.
    WeekPace paceFor(int done) =>
        plan(g, real: done, tracked: {mon: done}, today: thu).pace;
    expect(paceFor(38700 + 9031), WeekPace.ahead);
    expect(paceFor(38700 + 9030), WeekPace.onPace);
    expect(paceFor(38700 - 9030), WeekPace.onPace);
    expect(paceFor(38700 - 9031), WeekPace.behind);
  });

  test('done once the week target is met', () {
    final g = goal(target: 100 * h, deadline: fourWeeksEnd);
    final p = plan(
      g,
      real: 90300,
      tracked: {mon: 90300},
      today: mon.addDays(2),
    );
    expect(p.pace, WeekPace.done);
    expect(p.todaySuggestionSeconds, isNull);
    expect(p.streakWeeks, 1);
  });

  test('created mid-week plans from the creation day', () {
    final wed = mon.addDays(2);
    final p = plan(
      goal(target: 100 * h, deadline: fourWeeksEnd),
      today: wed.addDays(1),
      created: wed,
    );
    expect(p.days[0].isPlanDay, isFalse);
    expect(p.days[0].plannedSeconds, 0);
    expect(p.days[1].isPlanDay, isFalse);
    expect(p.days[2].isPlanDay, isTrue);
    // 360000 s over 26 days = 13846 s -> 231 min
    expect(p.requiredPerPlanDaySeconds, 13860);
    expect(p.days[2].plannedSeconds, 13860);
    expect(p.weekTargetSeconds, 13860 * 5);
    expect(p.pastWeeks, isEmpty);
  });

  test('planWeekdays {1,3,5} plans only Mon/Wed/Fri', () {
    final p = plan(
      goal(target: 100 * h, deadline: fourWeeksEnd),
      weekdays: {1, 3, 5},
    );
    // 12 plan days in 28 days: 360000 / 12 = 30000 s.
    expect(p.requiredPerPlanDaySeconds, 30000);
    expect(
      [for (final d in p.days) d.plannedSeconds],
      [30000, 0, 30000, 0, 30000, 0, 0],
    );
    expect(p.weekTargetSeconds, 90000);
  });

  test('planWeekdays excluding every remaining day falls back to all days', () {
    final tue = mon.addDays(1);
    final p = plan(
      goal(target: 10 * h, deadline: mon.addDays(5)), // Saturday
      today: tue,
      created: tue,
      weekdays: {1},
    );
    expect(p.days.map((d) => d.isPlanDay), [
      false,
      true,
      true,
      true,
      true,
      true,
      false,
    ]);
    expect(p.requiredPerPlanDaySeconds, 7200);
    expect(p.weekTargetSeconds, 10 * h);
    expect(p.todaySuggestionSeconds, 7200);
  });

  test('deadline inside this week zeroes later days and upcoming weeks', () {
    final p = plan(
      goal(target: 5 * h, deadline: mon.addDays(4)), // Friday
      today: mon.addDays(1),
    );
    expect(p.requiredPerPlanDaySeconds, h);
    expect(p.days[4].plannedSeconds, h);
    expect(p.days[5].plannedSeconds, 0);
    expect(p.days[6].isPlanDay, isFalse);
    expect(p.weekTargetSeconds, 5 * h);
    expect(p.upcomingWeeks, isEmpty);
  });

  test('today not a plan day gives no suggestion but counts work', () {
    final tue = mon.addDays(1);
    final p = plan(
      goal(target: 100 * h, deadline: fourWeeksEnd),
      real: 1800,
      tracked: {tue: 1800},
      today: tue,
      weekdays: {1, 3, 5},
    );
    expect(p.todayIsPlanDay, isFalse);
    expect(p.todaySuggestionSeconds, isNull);
    expect(p.weekDoneSeconds, 1800);
    expect(p.weekTargetSeconds, 90000);
  });

  test('no deadline: noPlan without history, average of past weeks after', () {
    final g = goal(target: 100 * h);
    final fresh = plan(g);
    expect(fresh.pace, WeekPace.noPlan);
    expect(fresh.weekTargetSeconds, 0);
    expect(fresh.todaySuggestionSeconds, isNull);
    expect(fresh.requiredPerPlanDaySeconds, 0);

    final p = plan(
      g,
      created: mon.addDays(-14),
      tracked: {mon.addDays(-14): 2 * h, mon.addDays(-7): 4 * h},
    );
    expect(p.pastWeeks, hasLength(2));
    expect(p.weekTargetSeconds, 3 * h);
    expect(p.pace, WeekPace.onPace);
    expect(p.upcomingWeeks, isEmpty);
    expect(p.todaySuggestionSeconds, isNotNull);
  });

  test('no deadline averages only the last 4 complete weeks', () {
    final tracked = {
      mon.addDays(-35): 100 * h, // 5th week back, ignored
      mon.addDays(-28): 1 * h,
      mon.addDays(-21): 2 * h,
      mon.addDays(-14): 3 * h,
      mon.addDays(-7): 6 * h,
    };
    final p = plan(
      goal(target: 500 * h),
      created: mon.addDays(-35),
      tracked: tracked,
    );
    expect(p.weekTargetSeconds, 3 * h);
  });

  group('streak', () {
    // 56 h over 8 weeks: 1 h a day at the start.
    final g = goal(target: 56 * h, deadline: mon.addDays(55));
    final tracked = {
      mon: 7 * h,
      mon.addDays(7): 7 * h,
      mon.addDays(14): 3 * h, // missed
      mon.addDays(21): 8 * h,
    };
    final today = mon.addDays(29); // Tuesday of week 5

    test('counts consecutive met weeks backwards', () {
      final p = plan(g, real: 25 * h, tracked: tracked, today: today);
      expect(p.pastWeeks.map((w) => w.met), [true, true, false, true]);
      expect(p.pastWeeks.map((w) => w.weekStart), [
        for (var i = 0; i < 4; i++) mon.addDays(7 * i),
      ]);
      expect(p.weekTargetSeconds, 28140);
      expect(p.streakWeeks, 1);
    });

    test('a finished current week adds one', () {
      final p = plan(
        g,
        real: 25 * h + 28140,
        tracked: {...tracked, mon.addDays(28): 28140},
        today: today,
      );
      expect(p.pace, WeekPace.done);
      expect(p.streakWeeks, 2);
    });
  });

  test('work before the creation day is not counted as week done', () {
    final wed = mon.addDays(2);
    final p = plan(
      goal(target: 100 * h, deadline: fourWeeksEnd),
      real: 2 * h,
      tracked: {mon: 2 * h},
      today: wed,
      created: wed,
    );
    // 98 h over 26 plan days = 13569 s -> 227 min.
    expect(p.requiredPerPlanDaySeconds, 13620);
    expect(p.weekDoneSeconds, 0);
    expect(p.days[0].doneSeconds, 0);
    expect(p.todaySuggestionSeconds, 13620);
    expect(p.pace, WeekPace.onPace);
  });

  test('creation week result ignores work before the creation day', () {
    final wed = mon.addDays(2);
    final p = plan(
      goal(target: 100 * h, deadline: mon.addDays(34)),
      real: 2 * h,
      tracked: {mon: 2 * h},
      today: mon.addDays(7),
      created: wed,
    );
    expect(p.pastWeeks.single.doneSeconds, 0);
  });

  test('prior experience in realSeconds lowers the target, not week done', () {
    final p = plan(
      goal(target: 100 * h, deadline: fourWeeksEnd),
      real: 10 * h + 3 * h,
      tracked: {mon: 3 * h},
      today: mon.addDays(1),
    );
    // Remaining at Monday start: 100 h - 10 h = 90 h over 28 days.
    expect(p.requiredPerPlanDaySeconds, 11580);
    expect(p.weekTargetSeconds, 11580 * 7);
    expect(p.weekDoneSeconds, 3 * h);
  });

  group('catch-up near the deadline', () {
    // 60 of 100 h done before this week, deadline Thursday, today Wednesday
    // and nothing done this week: 40 h over Mon-Thu, 20 h a day left.
    final g = Goal(
      id: 'g1',
      skillId: 's1',
      targetSeconds: 100 * h,
      deadline: mon.addDays(3),
      createdAt: DateTime.utc(2026, 11, 1),
    );

    test('more than a working day a day is flagged as hard', () {
      final p = plan(
        g,
        real: 60 * h,
        tracked: {mon.addDays(-7): 60 * h},
        today: mon.addDays(2),
        created: mon.addDays(-7),
      );
      expect(p.weekTargetSeconds, 40 * h);
      expect(p.todaySuggestionSeconds, 20 * h);
      expect(p.pace, WeekPace.behind);
      expect(p.catchUpHard, isTrue);
      expect(p.hasDeadline, isTrue);
    });

    test('an off day still sees a hard catch-up on the study days left', () {
      // Study days Mon/Wed/Fri, deadline Friday, today Tuesday, nothing
      // done this week: 40 h over Wed and Fri is 20 h a day.
      final gFri = Goal(
        id: 'g1',
        skillId: 's1',
        targetSeconds: 100 * h,
        deadline: mon.addDays(4),
        createdAt: DateTime.utc(2026, 11, 1),
      );
      for (final day in [mon.addDays(1), mon.addDays(3)]) {
        final p = plan(
          gFri,
          real: 60 * h,
          tracked: {mon.addDays(-7): 60 * h},
          today: day,
          created: mon.addDays(-7),
          weekdays: const {1, 3, 5},
        );
        expect(p.todayIsPlanDay, isFalse);
        expect(p.todaySuggestionSeconds, isNull);
        expect(p.pace, WeekPace.behind);
        expect(p.catchUpHard, isTrue, reason: '$day');
      }
    });

    test('a working day or less is not hard', () {
      final p = plan(
        g,
        real: 92 * h,
        tracked: {mon.addDays(-7): 92 * h},
        today: mon.addDays(2),
        created: mon.addDays(-7),
      );
      expect(p.todaySuggestionSeconds, 4 * h);
      expect(p.catchUpHard, isFalse);
    });

    test('the suggestion never exceeds what the goal still needs', () {
      // 10 min over seven days rounds up to 2 min a day, 14 min a week; on
      // Sunday with nothing done only the 10 min are still missing.
      final p = plan(
        goal(target: 600, deadline: mon.addDays(6)),
        today: mon.addDays(6),
      );
      expect(p.weekTargetSeconds, 840);
      expect(p.todaySuggestionSeconds, 600);
    });
  });

  test('how far behind is measured against the days before today', () {
    final g = goal(target: 100 * h, deadline: fourWeeksEnd);
    final thu = mon.addDays(3);
    // Expected by Thursday: 3 x 12900 = 38700.
    final p = plan(g, real: 20000, tracked: {mon: 20000}, today: thu);
    expect(p.pace, WeekPace.behind);
    expect(p.behindSeconds, 18700);
    expect(plan(g, today: mon).behindSeconds, 0);
  });

  test('a deadline goal with no study day left this week starts later', () {
    final sat = mon.addDays(5);
    final p = plan(
      goal(target: 50 * h, deadline: mon.addDays(40)),
      today: sat,
      created: sat,
      weekdays: {1, 2, 3, 4, 5},
    );
    expect(p.weekTargetSeconds, 0);
    expect(p.todayIsPlanDay, isFalse);
    expect(p.pace, WeekPace.startsNextWeek);
    expect(p.requiredPerPlanDaySeconds, greaterThan(0));
  });

  test('weekComparison sums this week and the same span last week', () {
    final wed = mon.addDays(2);
    final r = weekComparison({
      mon: 100,
      mon.addDays(1): 20,
      wed: 3,
      wed.addDays(1): 9999, // after today
      mon.addDays(-7): 5,
      mon.addDays(-5): 7, // last Wed
      mon.addDays(-4): 9999, // last Thu, beyond the span
    }, wed);
    expect(r.thisWeek, 123);
    expect(r.lastWeekSoFar, 12);
  });
}
