import 'package:flutter_test/flutter_test.dart';
import 'package:mesk/domain/day.dart';
import 'package:mesk/domain/models.dart';
import 'package:mesk/domain/rust.dart';
import 'package:mesk/domain/stats.dart';

const _today = LocalDay(2026, 12, 5);

Skill _skill({DateTime? archivedAt}) => Skill(
  id: 's',
  name: 'Gitar',
  primary: Stat.yaraticilik,
  createdAt: DateTime.utc(2026, 1, 1),
  archivedAt: archivedAt,
);

/// An entry starting at 12:00 UTC (15:00 local at +180) on the day that is
/// [daysAgo] days before [_today].
TimeEntry _e(int daysAgo, {int seconds = 1800, bool prior = false}) {
  final d = _today.addDays(-daysAgo);
  final start = DateTime.utc(d.year, d.month, d.day, 12);
  return TimeEntry(
    id: 'e$daysAgo-$seconds',
    skillId: 's',
    startedAt: start,
    endedAt: start.add(Duration(seconds: seconds)),
    offsetMinutes: 180,
    seconds: seconds,
    source: prior ? EntrySource.prior : EntrySource.manual,
    pomodoros: 0,
  );
}

List<LocalDay> _days(List<int> ago) => [
  for (final a in ago.reversed) _today.addDays(-a),
];

SkillRust _rust(String id, int d, int t) => SkillRust(
  skillId: id,
  daysResting: d,
  thresholdDays: t,
  shade: RustShade.light,
);

void main() {
  test('no working day means no rust', () {
    expect(workingDaysOf('s', const [], 0), isEmpty);
    expect(rustFor(_skill(), const [], _today, 0), isNull);
  });

  test('under 10 minutes is not a working day', () {
    expect(workingDaysOf('s', [_e(3, seconds: 599)], 0), isEmpty);
    expect(workingDaysOf('s', [_e(3, seconds: 600)], 0), [_today.addDays(-3)]);
  });

  test('several short entries on one day add up to a working day', () {
    final es = [_e(3, seconds: 300), _e(3, seconds: 300).copyForTest('x')];
    expect(workingDaysOf('s', es, 0), [_today.addDays(-3)]);
  });

  test('working days are sorted ascending and per skill', () {
    final other = _e(1).copyForTest('o', skillId: 'other');
    expect(workingDaysOf('s', [_e(2), _e(9), other], 0), [
      _today.addDays(-9),
      _today.addDays(-2),
    ]);
  });

  test('default threshold is 14', () {
    expect(rustThresholdDays(_days([10, 20])), 14);
    expect(rustThresholdDays(const []), 14);
  });

  test('threshold is twice the median gap, clamped', () {
    // Every 7 days: 0, 7, 14, 21.
    expect(rustThresholdDays(_days([0, 7, 14, 21])), 14);
    // Every 2 days: 0, 2, 4, 6 -> 4 clamped up to 7.
    expect(rustThresholdDays(_days([0, 2, 4, 6])), 7);
    // Only 2 working days in total -> default 14.
    expect(rustThresholdDays(_days([30, 50])), 14);
    // The window ends on the last working day: -30 is the last, -100 lies
    // 70 days before it -> only 1 inside -> default 14.
    expect(rustThresholdDays(_days([30, 100])), 14);
    // Resting does not erode the rhythm: every 21 days, last 40 days ago.
    expect(rustThresholdDays(_days([40, 61, 82])), 30);
    // Every 18 days, 4 inside: 0, 18, 36, 54 -> 36 clamped down to 30.
    expect(rustThresholdDays(_days([0, 18, 36, 54])), 30);
  });

  test('slow rhythms keep their own threshold while resting', () {
    // Steady working days every [g] days, the last one [rest] days ago.
    SkillRust? every(int g, int rest) => rustFor(
      _skill(),
      [for (var i = 0; i < 5; i++) _e(rest + i * g)],
      _today,
      0,
    );
    // Every 15 days -> T = 30: nothing at 29, light at 30.
    expect(every(15, 29), isNull);
    expect(every(15, 30)!.thresholdDays, 30);
    expect(every(15, 30)!.shade, RustShade.light);
    // Every 14 days -> T = 28: light at 28, not noticeable.
    expect(every(14, 27), isNull);
    expect(every(14, 28)!.thresholdDays, 28);
    expect(every(14, 28)!.shade, RustShade.light);
    // Every 21 days (3 inside the window) -> T = 30.
    expect(every(21, 30)!.thresholdDays, 30);
    // Every 18 days, last one 20 days ago -> not rusty yet.
    expect(every(18, 20), isNull);
  });

  test('threshold uses the median, not the mean', () {
    // Gaps 3, 3, 20 -> median 3 -> 6 -> clamped to 7. (Mean would be 8.67.)
    expect(rustThresholdDays(_days([0, 3, 6, 26])), 7);
    // Gaps 4, 10 -> even count, median 7 -> 14.
    expect(rustThresholdDays(_days([0, 4, 14])), 14);
  });

  test('shades', () {
    // Every 7 days: T = 14. Last working day d days ago.
    SkillRust? at(int d) =>
        rustFor(_skill(), [_e(d), _e(d + 7), _e(d + 14)], _today, 0);
    expect(at(13), isNull);
    expect(at(14)!.shade, RustShade.light);
    expect(at(14)!.thresholdDays, 14);
    expect(at(14)!.daysResting, 14);
    expect(at(27)!.shade, RustShade.light);
    expect(at(28)!.shade, RustShade.noticeable);
    expect(at(41)!.shade, RustShade.noticeable);
    expect(at(42)!.shade, RustShade.deep);
    expect(at(28)!.ratio, 2.0);
  });

  test('archived skill has no rust', () {
    expect(
      rustFor(
        _skill(archivedAt: DateTime.utc(2026, 12, 1)),
        [_e(30)],
        _today,
        0,
      ),
      isNull,
    );
  });

  test('logical day boundary', () {
    // 01:00-01:30 local (+180) on 4 Dec is 22:00 UTC on 3 Dec; with the day
    // starting at 04:00 it belongs to 3 Dec.
    final start = DateTime.utc(2026, 12, 3, 22);
    final e = TimeEntry(
      id: 'n',
      skillId: 's',
      startedAt: start,
      endedAt: start.add(const Duration(minutes: 30)),
      offsetMinutes: 180,
      seconds: 1800,
      source: EntrySource.manual,
      pomodoros: 0,
    );
    expect(workingDaysOf('s', [e], 4), [const LocalDay(2026, 12, 3)]);
    expect(workingDaysOf('s', [e], 0), [const LocalDay(2026, 12, 4)]);
  });

  test('a session clears rust', () {
    expect(rustFor(_skill(), [_e(30)], _today, 0), isNotNull);
    expect(rustFor(_skill(), [_e(30), _e(0, seconds: 600)], _today, 0), isNull);
  });

  test('prior entries do not count', () {
    expect(workingDaysOf('s', [_e(3, prior: true)], 0), isEmpty);
    expect(rustFor(_skill(), [_e(30, prior: true)], _today, 0), isNull);
  });

  test('nudge picks highest ratio and skips snoozed', () {
    final a = _rust('a', 14, 14); // 1.0
    final b = _rust('b', 30, 14); // 2.14
    final c = _rust('c', 20, 14); // 1.43
    expect(rustNudge([a, b, c], const {}, _today)!.skillId, 'b');
    expect(rustNudge(const [], const {}, _today), isNull);
    // Snoozed until tomorrow: skipped.
    expect(
      rustNudge([a, b, c], {'b': _today.addDays(1)}, _today)!.skillId,
      'c',
    );
    // Snooze ended yesterday: counts again. Snooze until today: also over.
    expect(
      rustNudge([a, b, c], {'b': _today.addDays(-1)}, _today)!.skillId,
      'b',
    );
    expect(rustNudge([a, b, c], {'b': _today}, _today)!.skillId, 'b');
    // Everything snoozed.
    expect(rustNudge([a], {'a': _today.addDays(7)}, _today), isNull);
  });
}

extension on TimeEntry {
  TimeEntry copyForTest(String id, {String? skillId}) => TimeEntry(
    id: id,
    skillId: skillId ?? this.skillId,
    startedAt: startedAt,
    endedAt: endedAt,
    offsetMinutes: offsetMinutes,
    seconds: seconds,
    source: source,
    pomodoros: pomodoros,
  );
}
