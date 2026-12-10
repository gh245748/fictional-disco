import 'day.dart';
import 'models.dart';

/// How the current week compares with an even spread of the week target.
///
/// [startsNextWeek]: a goal with a deadline whose study days this week are
/// all behind it (set on a weekend with weekday study days, say).
enum WeekPace { ahead, onPace, behind, done, noPlan, startsNextWeek }

/// The logical day [goal] was created on, at the device offset of that
/// instant.
LocalDay goalStartDay(Goal goal, Clock clock, int dayStartHour) => dayOfInstant(
  goal.createdAt,
  clock.offsetMinutesAt(goal.createdAt),
  dayStartHour,
);

/// More than this a day is not a realistic catch-up.
const fullWorkDaySeconds = 8 * 3600;

class PlanDay {
  const PlanDay({
    required this.day,
    required this.doneSeconds,
    required this.plannedSeconds,
    required this.isPlanDay,
    required this.isToday,
    required this.isFuture,
  });

  final LocalDay day;
  final int doneSeconds;
  final int plannedSeconds;
  final bool isPlanDay;
  final bool isToday;
  final bool isFuture;
}

class WeekResult {
  const WeekResult({
    required this.weekStart,
    required this.targetSeconds,
    required this.doneSeconds,
  });

  final LocalDay weekStart;
  final int targetSeconds;
  final int doneSeconds;

  bool get met => targetSeconds > 0 && doneSeconds >= targetSeconds;
}

class GoalWeekPlan {
  const GoalWeekPlan({
    required this.days,
    required this.weekTargetSeconds,
    required this.weekDoneSeconds,
    required this.requiredPerPlanDaySeconds,
    required this.plannedPerDaySeconds,
    required this.todaySuggestionSeconds,
    required this.todayIsPlanDay,
    required this.pace,
    required this.behindSeconds,
    required this.catchUpHard,
    required this.hasDeadline,
    required this.streakWeeks,
    required this.pastWeeks,
    required this.upcomingWeeks,
  });

  /// The 7 days of the current week, Monday first.
  final List<PlanDay> days;
  final int weekTargetSeconds;
  final int weekDoneSeconds;

  /// Seconds per plan day; 0 without a deadline.
  final int requiredPerPlanDaySeconds;

  /// One plan day's share of this week's target (with or without deadline).
  final int plannedPerDaySeconds;

  /// What is left of this week's target spread over the plan days left,
  /// never more than the goal still needs. Null when today is not a plan
  /// day, the week target is met, or there is no plan.
  final int? todaySuggestionSeconds;
  final bool todayIsPlanDay;
  final WeekPace pace;

  /// How far this week's work trails the shares of the plan days before
  /// today; 0 unless [pace] is behind.
  final int behindSeconds;

  /// Each study day left this week (today included when it is one) would
  /// need more than a full working day ([fullWorkDaySeconds]): catching up
  /// this week is not realistic. Also set on an off day.
  final bool catchUpHard;
  final bool hasDeadline;
  final int streakWeeks;

  /// Complete weeks since creation, oldest first.
  final List<WeekResult> pastWeeks;

  /// Weeks after this one up to the deadline week (done is 0).
  final List<WeekResult> upcomingWeeks;
}

int _ceilDiv(int a, int b) => (a + b - 1) ~/ b;

int _ceilToMinute(int seconds) => seconds <= 0 ? 0 : _ceilDiv(seconds, 60) * 60;

LocalDay _later(LocalDay a, LocalDay b) => a.compareTo(b) >= 0 ? a : b;

/// How a week's plan is laid out: which days count and how much each gets.
class _WeekLayout {
  const _WeekLayout({
    required this.weekStart,
    required this.start,
    required this.deadline,
    required this.weekdays,
    required this.useAllDays,
  });

  final LocalDay weekStart;

  /// First plan day of the range: the week start, or the creation day if later.
  final LocalDay start;
  final LocalDay? deadline;
  final Set<int> weekdays;

  /// The weekday filter would leave no plan day, so every day counts.
  final bool useAllDays;

  bool isPlanDay(LocalDay d) =>
      d.compareTo(start) >= 0 &&
      (deadline == null || d.compareTo(deadline!) <= 0) &&
      (useAllDays || weekdays.isEmpty || weekdays.contains(d.weekday));

  List<LocalDay> get weekDays => [
    for (var i = 0; i < 7; i++) weekStart.addDays(i),
  ];

  int planDaysInWeek({LocalDay? from}) => weekDays
      .where((d) => (from == null || d.compareTo(from) >= 0) && isPlanDay(d))
      .length;
}

_WeekLayout _layout(
  LocalDay weekStart,
  LocalDay createdDay,
  LocalDay? deadline,
  Set<int> weekdays,
) {
  final start = _later(weekStart, createdDay);
  final end = deadline ?? weekStart.addDays(6);
  var useAll = false;
  if (weekdays.isNotEmpty) {
    final n = start.daysUntil(end) + 1;
    useAll = true;
    for (var i = 0; i < n; i++) {
      if (weekdays.contains(start.addDays(i).weekday)) {
        useAll = false;
        break;
      }
    }
  }
  return _WeekLayout(
    weekStart: weekStart,
    start: start,
    deadline: deadline,
    weekdays: weekdays,
    useAllDays: useAll,
  );
}

/// Seconds per plan day for a week laid out by [layout], given the seconds
/// still missing at the start of its range. Requires a deadline.
int _perDay(_WeekLayout layout, int remainingAtStart) {
  final deadline = layout.deadline!;
  if (remainingAtStart <= 0 || layout.start.compareTo(deadline) > 0) return 0;
  var n = 0;
  final span = layout.start.daysUntil(deadline) + 1;
  for (var i = 0; i < span; i++) {
    if (layout.isPlanDay(layout.start.addDays(i))) n++;
  }
  if (n == 0) return 0;
  return _ceilToMinute(_ceilDiv(remainingAtStart, n));
}

GoalWeekPlan goalWeekPlan(
  Goal goal, {
  required int realSeconds,
  required Map<LocalDay, int> trackedByDay,
  required LocalDay today,
  required LocalDay createdDay,
  Set<int> planWeekdays = const {},
}) {
  final deadline = goal.deadline;
  final thisWeek = today.weekStart;

  // Only work from the creation day through today counts toward the goal's
  // plan; earlier work is already part of [realSeconds].
  int tracked(LocalDay d) =>
      d.compareTo(createdDay) < 0 || d.compareTo(today) > 0
      ? 0
      : (trackedByDay[d] ?? 0);
  int weekDone(LocalDay weekStart) {
    var sum = 0;
    for (var i = 0; i < 7; i++) {
      sum += tracked(weekStart.addDays(i));
    }
    return sum;
  }

  // Goal seconds counted before [d] (work on [d] and later is excluded).
  int realBefore(LocalDay d) {
    // Callers pass the range start, which is never after today for a goal
    // created today or earlier; a later [d] simply leaves realSeconds as is.
    var sum = 0;
    final span = d.daysUntil(today) + 1;
    for (var i = 0; i < span; i++) {
      sum += tracked(d.addDays(i));
    }
    return realSeconds - sum;
  }

  int deadlineWeekTarget(_WeekLayout l, int perDay) =>
      perDay * l.planDaysInWeek();

  // Average done of the (up to) 4 latest weeks in [weeks]; 0 without any.
  int recentPace(List<WeekResult> weeks) {
    final last = weeks.length > 4 ? weeks.sublist(weeks.length - 4) : weeks;
    if (last.isEmpty) return 0;
    return last.fold<int>(0, (a, r) => a + r.doneSeconds) ~/ last.length;
  }

  // Complete weeks since creation, oldest first.
  final firstWeek = createdDay.weekStart;
  final pastWeeks = <WeekResult>[];
  for (var w = firstWeek; w.compareTo(thisWeek) < 0; w = w.addDays(7)) {
    final done = weekDone(w);
    final int target;
    if (deadline != null) {
      final l = _layout(w, createdDay, deadline, planWeekdays);
      target = deadlineWeekTarget(
        l,
        _perDay(l, goal.targetSeconds - realBefore(l.start)),
      );
    } else {
      target = recentPace(pastWeeks);
    }
    pastWeeks.add(
      WeekResult(weekStart: w, targetSeconds: target, doneSeconds: done),
    );
  }

  final layout = _layout(thisWeek, createdDay, deadline, planWeekdays);
  final int perDay;
  final int weekTarget;
  if (deadline != null) {
    perDay = _perDay(layout, goal.targetSeconds - realBefore(layout.start));
    weekTarget = deadlineWeekTarget(layout, perDay);
  } else {
    perDay = 0;
    weekTarget = recentPace(pastWeeks);
  }

  final planDaysThisWeek = layout.planDaysInWeek();
  final plannedPerDay = deadline != null
      ? perDay
      : (planDaysThisWeek == 0
            ? 0
            : _ceilToMinute(_ceilDiv(weekTarget, planDaysThisWeek)));

  final days = [
    for (final d in layout.weekDays)
      PlanDay(
        day: d,
        doneSeconds: tracked(d),
        plannedSeconds: layout.isPlanDay(d) ? plannedPerDay : 0,
        isPlanDay: layout.isPlanDay(d),
        isToday: d == today,
        isFuture: d.compareTo(today) > 0,
      ),
  ];

  final done = weekDone(thisWeek);
  final todayIsPlanDay = layout.isPlanDay(today);

  // What the goal still needs overall caps today's share: the minute
  // rounding of the week target can ask for more than is left.
  final goalLeft = goal.targetSeconds - realSeconds;
  // The share each study day left this week (today included when it is
  // one) still needs; it decides a hard catch-up even on an off day.
  int? catchUpShare;
  if (weekTarget > 0 && done < weekTarget && goalLeft > 0) {
    final left = layout.planDaysInWeek(from: today);
    if (left > 0) {
      final share = _ceilToMinute(_ceilDiv(weekTarget - done, left));
      catchUpShare = share < goalLeft ? share : goalLeft;
    }
  }
  final suggestion = todayIsPlanDay ? catchUpShare : null;

  var behind = 0;
  final WeekPace pace;
  if (weekTarget <= 0) {
    // A deadline goal can still need time while this week has no study day
    // left for it; its plan starts next week.
    pace = deadline != null && perDay > 0
        ? WeekPace.startsNextWeek
        : WeekPace.noPlan;
  } else if (done >= weekTarget) {
    pace = WeekPace.done;
  } else {
    var expected = 0;
    for (final d in days) {
      if (d.isPlanDay && d.day.compareTo(today) < 0) {
        expected += d.plannedSeconds;
      }
    }
    final diff = done - expected;
    if (diff * 10 > weekTarget) {
      pace = WeekPace.ahead;
    } else if (diff * 10 < -weekTarget) {
      pace = WeekPace.behind;
      behind = -diff;
    } else {
      pace = WeekPace.onPace;
    }
  }

  var streak = 0;
  for (var i = pastWeeks.length - 1; i >= 0 && pastWeeks[i].met; i--) {
    streak++;
  }
  if (pace == WeekPace.done) streak++;

  final upcoming = <WeekResult>[];
  if (deadline != null) {
    for (
      var w = thisWeek.addDays(7);
      w.compareTo(deadline) <= 0;
      w = w.addDays(7)
    ) {
      final l = _WeekLayout(
        weekStart: w,
        start: w,
        deadline: deadline,
        weekdays: planWeekdays,
        useAllDays: layout.useAllDays,
      );
      upcoming.add(
        WeekResult(
          weekStart: w,
          targetSeconds: deadlineWeekTarget(l, perDay),
          doneSeconds: 0,
        ),
      );
    }
  }

  return GoalWeekPlan(
    days: days,
    weekTargetSeconds: weekTarget,
    weekDoneSeconds: done,
    requiredPerPlanDaySeconds: perDay,
    plannedPerDaySeconds: plannedPerDay,
    todaySuggestionSeconds: suggestion,
    todayIsPlanDay: todayIsPlanDay,
    pace: pace,
    behindSeconds: behind,
    catchUpHard: catchUpShare != null && catchUpShare > fullWorkDaySeconds,
    hasDeadline: deadline != null,
    streakWeeks: streak,
    pastWeeks: pastWeeks,
    upcomingWeeks: upcoming,
  );
}

/// Tracked seconds this week so far versus the same span of last week.
({int thisWeek, int lastWeekSoFar}) weekComparison(
  Map<LocalDay, int> trackedByDay,
  LocalDay today,
) {
  final start = today.weekStart;
  final n = start.daysUntil(today) + 1;
  var thisWeek = 0;
  var last = 0;
  for (var i = 0; i < n; i++) {
    thisWeek += trackedByDay[start.addDays(i)] ?? 0;
    last += trackedByDay[start.addDays(i - 7)] ?? 0;
  }
  return (thisWeek: thisWeek, lastWeekSoFar: last);
}
