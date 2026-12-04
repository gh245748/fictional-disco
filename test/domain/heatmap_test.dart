import 'package:flutter_test/flutter_test.dart';
import 'package:mesk/domain/day.dart';
import 'package:mesk/domain/heatmap.dart';
import 'package:mesk/domain/models.dart';

TimeEntry _e(DateTime startedAt, int seconds, {bool prior = false}) =>
    TimeEntry(
      id: '${startedAt.microsecondsSinceEpoch}',
      skillId: 's',
      startedAt: startedAt,
      endedAt: startedAt.add(Duration(seconds: seconds)),
      offsetMinutes: 180,
      seconds: seconds,
      source: prior ? EntrySource.prior : EntrySource.manual,
      pomodoros: 0,
    );

void main() {
  const today = LocalDay(2026, 11, 21); // Saturday

  test('thresholds at the level boundaries', () {
    final expected = {
      0: 0,
      1: 1,
      899: 1,
      900: 2,
      2699: 2,
      2700: 3,
      5399: 3,
      5400: 4,
      99999: 4,
    };
    expected.forEach((seconds, level) {
      final levels = heatLevels({today: seconds}, today);
      expect(levels.last[5], level, reason: '$seconds s');
    });
  });

  test('16 columns of 7, oldest first, future days -1', () {
    final levels = heatLevels({}, today);
    expect(levels, hasLength(16));
    expect(levels.every((c) => c.length == 7), isTrue);
    expect(levels.last, [0, 0, 0, 0, 0, 0, -1]); // Sunday 22nd is future
    expect(levels.first, everyElement(0));
  });

  test('a day maps to its Monday-based cell', () {
    final levels = heatLevels({const LocalDay(2026, 11, 9): 1000}, today);
    expect(levels[14][0], 2); // Monday of previous week
    expect(levels[15][0], 0);
  });

  test('activeDays counts days with time inside the window', () {
    final tracked = {
      today: 60,
      const LocalDay(2026, 11, 20): 0,
      const LocalDay(2026, 11, 1): 5,
      const LocalDay(2026, 1, 1): 500, // before the window
      const LocalDay(2026, 11, 22): 500, // after today
    };
    expect(activeDays(tracked, today), 2);
  });

  test('trackedByDay sums per logical day and skips prior', () {
    final byDay = trackedByDay([
      _e(DateTime.utc(2026, 11, 20, 21, 30), 600), // 00:30 local on the 21st
      _e(DateTime.utc(2026, 11, 21, 6), 300),
      _e(DateTime.utc(2026, 11, 21, 7), 999, prior: true),
    ], 0);
    expect(byDay, {today: 900});
    // With the day starting at 03:00 the 00:30 entry belongs to the 20th.
    final shifted = trackedByDay([
      _e(DateTime.utc(2026, 11, 20, 21, 30), 600),
    ], 3);
    expect(shifted, {const LocalDay(2026, 11, 20): 600});
  });

  test('weeklyAverageSeconds averages the 15 complete weeks', () {
    final tracked = {
      today: 1000, // this week, not in the average
      const LocalDay(2026, 11, 10): 1500, // previous week
      const LocalDay(2026, 8, 4): 1500, // oldest complete week (Aug 3)
      const LocalDay(2026, 8, 2): 9999, // before the window
    };
    expect(weeklyAverageSeconds(tracked, today), 3000 ~/ 15);
  });

  test('a newer skill averages over its weeks since the first day', () {
    // First tracked day last week: one complete week.
    expect(
      weeklyAverageSeconds({
        const LocalDay(2026, 11, 10): 36000,
        today: 1000,
      }, today),
      36000,
    );
    // First tracked day on a Wednesday two weeks back: two weeks.
    expect(
      weeklyAverageSeconds({
        const LocalDay(2026, 11, 4): 3600,
        const LocalDay(2026, 11, 10): 3600,
      }, today),
      3600,
    );
    // Only this week so far: no complete week yet.
    expect(weeklyAverageSeconds({today: 1000}, today), 0);
    expect(weeklyAverageSeconds({}, today), 0);
  });
}
