import 'day.dart';
import 'models.dart';

/// Tracked seconds per logical day. Prior experience is left out (it is not
/// time spent on those days); every other entry counts on the day it started,
/// honouring [dayStartHour].
Map<LocalDay, int> trackedByDay(Iterable<TimeEntry> entries, int dayStartHour) {
  final out = <LocalDay, int>{};
  for (final e in entries) {
    if (e.isPrior) continue;
    final day = dayOfInstant(e.startedAt, e.offsetMinutes, dayStartHour);
    out[day] = (out[day] ?? 0) + e.seconds;
  }
  return out;
}

/// Heat level of a day with [seconds] tracked: 0 none, 1 < 15 min,
/// 2 < 45 min, 3 < 90 min, 4 from 90 min.
int heatLevel(int seconds) {
  if (seconds <= 0) return 0;
  if (seconds < 900) return 1;
  if (seconds < 2700) return 2;
  if (seconds < 5400) return 3;
  return 4;
}

LocalDay _firstDay(LocalDay today, int weeks) =>
    today.weekStart.addDays(-7 * (weeks - 1));

/// [weeks] columns (oldest first, ending with the week of [today]) of 7 rows
/// (Monday to Sunday). Days after [today] are -1.
List<List<int>> heatLevels(
  Map<LocalDay, int> trackedByDay,
  LocalDay today, {
  int weeks = 16,
}) {
  final first = _firstDay(today, weeks);
  return [
    for (var w = 0; w < weeks; w++)
      [
        for (var d = 0; d < 7; d++)
          () {
            final day = first.addDays(7 * w + d);
            return day.compareTo(today) > 0
                ? -1
                : heatLevel(trackedByDay[day] ?? 0);
          }(),
      ],
  ];
}

/// Days with any tracked time in the window, today included.
int activeDays(
  Map<LocalDay, int> trackedByDay,
  LocalDay today, {
  int weeks = 16,
}) {
  final first = _firstDay(today, weeks);
  var n = 0;
  trackedByDay.forEach((day, seconds) {
    if (seconds > 0 && day.compareTo(first) >= 0 && day.compareTo(today) <= 0) {
      n++;
    }
  });
  return n;
}

/// Tracked seconds in the week of [today] so far.
int thisWeekSeconds(Map<LocalDay, int> trackedByDay, LocalDay today) {
  final start = today.weekStart;
  var sum = 0;
  trackedByDay.forEach((day, seconds) {
    if (day.compareTo(start) >= 0 && day.compareTo(today) <= 0) sum += seconds;
  });
  return sum;
}

/// Average tracked seconds per week over the complete weeks of the window
/// (the [weeks] - 1 weeks before the current one).
int weeklyAverageSeconds(
  Map<LocalDay, int> trackedByDay,
  LocalDay today, {
  int weeks = 16,
}) {
  final first = _firstDay(today, weeks);
  final end = today.weekStart; // exclusive
  var sum = 0;
  trackedByDay.forEach((day, seconds) {
    if (day.compareTo(first) >= 0 && day.compareTo(end) < 0) sum += seconds;
  });
  return sum ~/ (weeks - 1);
}
