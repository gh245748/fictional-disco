import 'package:flutter_test/flutter_test.dart';
import 'package:mesk/domain/certificates.dart';
import 'package:mesk/domain/day.dart';
import 'package:mesk/domain/goal_plan.dart';
import 'package:mesk/domain/goals.dart';
import 'package:mesk/domain/level_curve.dart';
import 'package:mesk/domain/models.dart';
import 'package:mesk/domain/progress_chart.dart';

const _today = LocalDay(2026, 12, 10);
const _startHour = 0;
var _seq = 0;

/// An entry at 10:00 local (UTC+3) on [day].
TimeEntry _entry(LocalDay day, int seconds, {bool prior = false, String? id}) {
  final started = DateTime.utc(day.year, day.month, day.day, 7);
  return TimeEntry(
    id: id ?? 'e${_seq++}',
    skillId: 's',
    startedAt: started,
    endedAt: started.add(Duration(seconds: seconds)),
    offsetMinutes: 180,
    seconds: seconds,
    source: prior ? EntrySource.prior : EntrySource.manual,
    pomodoros: 0,
  );
}

/// [minutes] a day on every day from [from] to [to], inclusive.
List<TimeEntry> _run(LocalDay from, LocalDay to, int minutes) => [
  for (var d = from; d.compareTo(to) <= 0; d = d.addDays(1))
    _entry(d, minutes * 60),
];

Goal _goal(int target, {LocalDay? deadline, LocalDay? created}) {
  final c = created ?? _today.addDays(-200);
  return Goal(
    id: 'g',
    skillId: 's',
    targetSeconds: target,
    deadline: deadline,
    createdAt: DateTime.utc(c.year, c.month, c.day, 12),
  );
}

ProgressChartData? _chart(
  List<TimeEntry> entries, {
  Goal? goal,
  List<XpAward> awards = const [],
  LocalDay today = _today,
  int dayStartHour = _startHour,
  Clock? clock,
}) => progressChart(
  entries: entries,
  awards: awards,
  entriesById: {for (final e in entries) e.id: e},
  activeGoal: goal,
  clock: clock ?? FixedClock(DateTime.utc(2026, 12, 10, 12)),
  today: today,
  dayStartHour: dayStartHour,
);

int _sum(List<TimeEntry> es) => es.fold(0, (a, e) => a + e.seconds);

/// Four weeks (oldest first) of [minutes] a day, ending today.
List<TimeEntry> _weeks(List<int> minutes) => [
  for (var w = 0; w < 4; w++)
    ..._run(
      _today.addDays(-27 + 7 * w),
      _today.addDays(-21 + 7 * w),
      minutes[w],
    ),
];

void main() {
  test('matches the goal card', () {
    const deadline = LocalDay(2027, 6, 1);
    final entries = [
      for (var i = 100; i >= 28; i--)
        if (_today.addDays(-i).weekday <= 5)
          _entry(_today.addDays(-i), 36 * 60),
      ..._run(_today.addDays(-27), _today, 52),
    ];
    final goal = _goal(
      200 * 3600,
      deadline: deadline,
      created: const LocalDay(2026, 9, 1),
    );
    final d = _chart(entries, goal: goal)!;
    final s = goalStatus(
      goal,
      realSeconds: _sum(entries),
      paceSecondsPerDay: d.paceSecondsPerDay,
      today: _today,
    );
    expect(d.paceSecondsPerDay, 52 * 60);
    expect(d.projectedDay, s.projectedDay);
    expect(d.requiredDailySeconds, s.requiredDailySeconds);
    expect(d.daysEarly, d.projectedDay!.daysUntil(deadline));
    expect(d.target!.kind, ChartTargetKind.goal);
    expect(d.target!.seconds, 200 * 3600);
    expect(d.target!.deadline, deadline);
    expect(d.target!.planStartDay, const LocalDay(2026, 9, 1));
    expect(
      d.target!.planStartSeconds,
      _sum([
        for (final e in entries)
          if (e.startedAt.isBefore(DateTime.utc(2026, 9, 1))) e,
      ]),
    );
    expect(d.cumulative.length, d.firstDay.daysUntil(_today) + 1);
    expect(d.cumulative.last, _sum(entries));
    expect(d.daily.length, d.cumulative.length);
    expect(d.average7.length, d.cumulative.length);
    expect(d.tooLittleData, isFalse);
    expect(d.noRecentWork, isFalse);
  });

  test('fan from the slowest and fastest of four weeks', () {
    final entries = _weeks([30, 40, 50, 60]);
    final goal = _goal(_sum(entries) + 100 * 3600);
    final d = _chart(entries, goal: goal)!;
    expect(d.hasFan, isTrue);
    expect(d.slowOpen, isFalse);
    expect(d.slowDay, _today.addDays((100 * 3600 / (30 * 60)).ceil()));
    expect(d.fastDay, _today.addDays((100 * 3600 / (60 * 60)).ceil()));
    expect(d.projectedDay, _today.addDays((100 * 3600 / (45 * 60)).ceil()));
    expect(d.average7.last, 60 * 60);
  });

  test('one full week → no fan', () {
    final entries = _run(_today.addDays(-6), _today, 30);
    final d = _chart(entries, goal: _goal(_sum(entries) + 100 * 3600))!;
    expect(d.tooLittleData, isFalse);
    expect(d.projectedDay, isNotNull);
    expect(d.hasFan, isFalse);
    expect(d.slowDay, isNull);
    expect(d.fastDay, isNull);
  });

  test('a zero week → slowOpen', () {
    final entries = _weeks([40, 0, 40, 40]);
    final d = _chart(entries, goal: _goal(_sum(entries) + 100 * 3600))!;
    expect(d.hasFan, isTrue);
    expect(d.slowOpen, isTrue);
    expect(d.slowDay, isNull);
    expect(d.fastDay, _today.addDays((100 * 3600 / (40 * 60)).ceil()));
  });

  test('under 7 days → tooLittleData, no projection', () {
    final entries = _run(_today.addDays(-5), _today, 30);
    final d = _chart(entries, goal: _goal(_sum(entries) + 100 * 3600))!;
    expect(d.tooLittleData, isTrue);
    expect(d.noRecentWork, isFalse);
    expect(d.projectedDay, isNull);
    expect(d.hasFan, isFalse);
    expect(d.tooFar, isFalse);
  });

  test('prior experience only → tooLittleData, no crash', () {
    final entries = [_entry(_today.addDays(-400), 3600 * 500, prior: true)];
    final d = _chart(entries)!;
    expect(d.firstDay, _today.addDays(-400));
    expect(d.cumulative.length, 401);
    expect(d.cumulative.last, 3600 * 500);
    expect(d.daily.every((x) => x == 0), isTrue);
    expect(d.paceSecondsPerDay, 0);
    expect(d.tooLittleData, isTrue);
    expect(d.noRecentWork, isFalse);
    expect(d.projectedDay, isNull);
  });

  test('prior entries add to cumulative but not to daily or pace', () {
    final entries = [
      _entry(_today.addDays(-100), 3600 * 10, prior: true),
      ..._run(_today.addDays(-27), _today, 30),
    ];
    final d = _chart(entries, goal: _goal(3600 * 1000))!;
    expect(d.firstDay, _today.addDays(-100));
    expect(d.cumulative.first, 3600 * 10);
    expect(d.daily.first, 0);
    expect(d.paceSecondsPerDay, 30 * 60);
    expect(d.tooLittleData, isFalse);
  });

  test('entries after today are ignored', () {
    final entries = [
      ..._run(_today.addDays(-6), _today, 30),
      _entry(_today.addDays(3), 3600),
    ];
    final d = _chart(entries)!;
    expect(d.cumulative.length, 7);
    expect(d.cumulative.last, 7 * 30 * 60);
    final onlyFuture = [_entry(_today.addDays(1), 3600)];
    expect(_chart(onlyFuture), isNull);
  });

  test('nothing in 28 days → noRecentWork, history kept', () {
    final entries = _run(_today.addDays(-60), _today.addDays(-40), 30);
    final d = _chart(entries, goal: _goal(_sum(entries) + 3600))!;
    expect(d.tooLittleData, isFalse);
    expect(d.noRecentWork, isTrue);
    expect(d.paceSecondsPerDay, 0);
    expect(d.projectedDay, isNull);
    expect(d.cumulative.length, 61);
    expect(d.cumulative.last, _sum(entries));
  });

  test('deadline passed → negative daysEarly, requiredDailySeconds null', () {
    final entries = _run(_today.addDays(-27), _today, 60);
    final goal = _goal(
      _sum(entries) + 100 * 3600,
      deadline: _today.addDays(-1),
    );
    final d = _chart(entries, goal: goal)!;
    expect(d.requiredDailySeconds, isNull);
    expect(d.projectedDay, isNotNull);
    expect(d.daysEarly, isNegative);
  });

  test('arrival on the deadline → daysEarly 0', () {
    final entries = _run(_today.addDays(-27), _today, 60);
    final goal = _goal(_sum(entries) + 10 * 3600, deadline: _today.addDays(10));
    final d = _chart(entries, goal: goal)!;
    expect(d.projectedDay, _today.addDays(10));
    expect(d.daysEarly, 0);
    expect(d.requiredDailySeconds, 3600 * 10 ~/ 11 + 1);
  });

  test('no goal → next certificate on XP basis, award on its entry day', () {
    final entries = _run(_today.addDays(-27), _today, 60);
    final awards = [
      XpAward(
        id: 'a1',
        entryId: entries[7].id,
        skillId: 's',
        seconds: 20000,
        rateBp: 10000,
      ),
      const XpAward(
        id: 'a2',
        entryId: 'missing',
        skillId: 's',
        seconds: 99999,
        rateBp: 10000,
      ),
    ];
    final d = _chart(entries, awards: awards)!;
    expect(d.cumulative.last, _sum(entries) + 20000);
    expect(d.cumulative[6], 7 * 3600);
    expect(d.cumulative[7], 8 * 3600 + 20000);
    expect(d.daily[7], 3600);
    expect(d.target!.kind, ChartTargetKind.certificate);
    expect(d.target!.certificate, CertificateKind.cirak);
    expect(d.target!.seconds, thresholdSeconds(25));
    expect(d.target!.deadline, isNull);
    expect(d.target!.planStartDay, isNull);
    final remaining = thresholdSeconds(25) - d.cumulative.last;
    expect(d.projectedDay, _today.addDays((remaining / 3600).ceil()));
  });

  test('at 99 → next hidden tier; past 10,000 h → target null', () {
    final base = _run(_today.addDays(-27), _today, 30);
    final at99 = _chart([
      _entry(_today.addDays(-400), thresholdSeconds(99), prior: true),
      ...base,
    ])!;
    expect(at99.target!.kind, ChartTargetKind.hiddenTier);
    expect(at99.target!.tier, HiddenTier.cinar);
    expect(at99.target!.seconds, hiddenTierThresholdSeconds(HiddenTier.cinar));
    final done = _chart([
      _entry(_today.addDays(-400), 10000 * 3600, prior: true),
      ...base,
    ])!;
    expect(done.target, isNull);
    expect(done.projectedDay, isNull);
    expect(done.hasFan, isFalse);
  });

  test('beyond 50 years → tooFar, projectedDay null', () {
    final entries = _run(_today.addDays(-27), _today, 1);
    final d = _chart(entries, goal: _goal(100000 * 3600))!;
    expect(d.tooFar, isTrue);
    expect(d.projectedDay, isNull);
    expect(d.hasFan, isFalse);
    expect(d.slowDay, isNull);
    expect(d.fastDay, isNull);
  });

  test('plan start follows the given clock, not the host', () {
    // 22:30 UTC is 01:30 the next day at +180.
    final goal = Goal(
      id: 'g',
      skillId: 's',
      targetSeconds: 3600 * 100,
      deadline: _today.addDays(30),
      createdAt: DateTime.utc(2026, 9, 1, 22, 30),
    );
    final entries = _run(_today.addDays(-27), _today, 30);
    final plus3 = FixedClock(DateTime.utc(2026, 12, 10), offsetMinutes: 180);
    final d = _chart(entries, goal: goal, clock: plus3)!;
    expect(d.target!.planStartDay, const LocalDay(2026, 9, 2));
    expect(d.target!.planStartDay, goalStartDay(goal, plus3, _startHour));
    final utc = FixedClock(DateTime.utc(2026, 12, 10), offsetMinutes: 0);
    expect(
      _chart(entries, goal: goal, clock: utc)!.target!.planStartDay,
      const LocalDay(2026, 9, 1),
    );
  });

  test('an award before the first entry extends the chart back', () {
    final entries = _run(_today.addDays(-27), _today, 30);
    final other = _entry(_today.addDays(-40), 3600, id: 'linked');
    final awards = [
      const XpAward(
        id: 'a',
        entryId: 'linked',
        skillId: 's',
        seconds: 900,
        rateBp: 2500,
      ),
    ];
    final d = progressChart(
      entries: entries,
      awards: awards,
      entriesById: {
        for (final e in [...entries, other]) e.id: e,
      },
      activeGoal: null,
      clock: FixedClock(DateTime.utc(2026, 12, 10)),
      today: _today,
      dayStartHour: _startHour,
    )!;
    expect(d.firstDay, _today.addDays(-40));
    expect(d.cumulative.length, 41);
    expect(d.cumulative.first, 900);
    expect(d.daily.first, 0);
    expect(d.cumulative.last, _sum(entries) + 900);
    expect(d.tooLittleData, isFalse);
  });

  test('slow arrival beyond 50 years → slowOpen, fan still shown', () {
    final entries = _weeks([1, 60, 60, 60]);
    final d = _chart(entries, goal: _goal(_sum(entries) + 1000 * 3600))!;
    expect(d.projectedDay, isNotNull);
    expect(d.hasFan, isTrue);
    expect(d.slowOpen, isTrue);
    expect(d.slowDay, isNull);
    expect(d.fastDay, isNotNull);
  });

  test('blocks all 0 but pace > 0 → fan from the pace, slow open', () {
    // 18 days of data, all work in the oldest 4 days: no block has any.
    final entries = _run(_today.addDays(-17), _today.addDays(-14), 60);
    final d = _chart(entries, goal: _goal(_sum(entries) + 100 * 3600))!;
    expect(d.paceSecondsPerDay, greaterThan(0));
    expect(d.hasFan, isTrue);
    expect(d.slowOpen, isTrue);
    expect(d.slowDay, isNull);
    expect(d.fastDay, d.projectedDay);
  });

  test('completed goal → no projection, no tooFar', () {
    final entries = _run(_today.addDays(-27), _today, 30);
    final d = _chart(entries, goal: _goal(_sum(entries) - 1))!;
    expect(d.projectedDay, isNull);
    expect(d.tooFar, isFalse);
    expect(d.hasFan, isFalse);
    expect(d.noRecentWork, isFalse);
  });

  test(
    'two blocks, first tracked day mid-block: projection inside the fan',
    () {
      // 300 min on days 17..14 ago, 10 min since: pace ~74 min, blocks 10 min.
      final entries = [
        ..._run(_today.addDays(-17), _today.addDays(-14), 300),
        ..._run(_today.addDays(-13), _today, 10),
      ];
      final d = _chart(entries, goal: _goal(_sum(entries) + 100 * 3600))!;
      expect(d.hasFan, isTrue);
      expect(d.fastDay!.compareTo(d.projectedDay!), lessThanOrEqualTo(0));
      expect(d.projectedDay!.compareTo(d.slowDay!), lessThanOrEqualTo(0));
      expect(d.slowDay, _today.addDays((100 * 3600 / (10 * 60)).ceil()));
    },
  );

  test('three blocks, first tracked day mid-block', () {
    // Days 23..21 ago: 120 min (outside every block); blocks 20/30/40 min.
    final entries = [
      ..._run(_today.addDays(-23), _today.addDays(-21), 120),
      ..._run(_today.addDays(-20), _today.addDays(-14), 20),
      ..._run(_today.addDays(-13), _today.addDays(-7), 30),
      ..._run(_today.addDays(-6), _today, 40),
    ];
    final d = _chart(entries, goal: _goal(_sum(entries) + 100 * 3600))!;
    expect(d.paceSecondsPerDay, 2475); // 990 min over 24 days
    expect(d.hasFan, isTrue);
    expect(d.slowDay, _today.addDays(300)); // 20 min blocks
    expect(d.fastDay, _today.addDays((360000 / 2475).ceil())); // the pace
    expect(d.projectedDay, d.fastDay);
  });

  test('dayStartHour 4: an entry at 02:00 counts on the previous day', () {
    // 02:00 at +180 is 23:00 UTC the evening before.
    final started = DateTime.utc(2026, 12, 9, 23);
    final e = TimeEntry(
      id: 'late',
      skillId: 's',
      startedAt: started,
      endedAt: started.add(const Duration(minutes: 30)),
      offsetMinutes: 180,
      seconds: 1800,
      source: EntrySource.manual,
      pomodoros: 0,
    );
    final d = _chart([e], dayStartHour: 4)!;
    expect(d.firstDay, _today.addDays(-1));
    expect(d.daily, [1800, 0]);
    expect(_chart([e])!.firstDay, _today);
  });

  group('chartAxisEnd', () {
    ProgressChartData data({
      LocalDay? projected,
      LocalDay? slow,
      LocalDay? deadline,
    }) => ProgressChartData(
      firstDay: _today.addDays(-30),
      today: _today,
      cumulative: const [],
      daily: const [],
      average7: const [],
      target: ChartTarget(
        kind: ChartTargetKind.goal,
        seconds: 1,
        deadline: deadline,
        planStartSeconds: 0,
      ),
      paceSecondsPerDay: 1,
      projectedDay: projected,
      slowDay: slow,
      fastDay: null,
      hasFan: false,
      slowOpen: false,
      tooLittleData: false,
      noRecentWork: false,
      tooFar: false,
      requiredDailySeconds: null,
      daysEarly: null,
    );

    test('later of projection and deadline, plus 18 days', () {
      final d = data(
        projected: _today.addDays(10),
        deadline: _today.addDays(30),
      );
      expect(chartAxisEnd(d), _today.addDays(48));
    });

    test('a later slow end of the fan wins', () {
      final d = data(
        projected: _today.addDays(10),
        slow: _today.addDays(200),
        deadline: _today.addDays(30),
      );
      expect(chartAxisEnd(d), _today.addDays(218));
    });

    test('caps at today + 730', () {
      final d = data(projected: _today.addDays(1000));
      expect(chartAxisEnd(d), _today.addDays(730));
    });
  });

  test('3 years of daily data stays under 50 ms', () {
    final entries = _run(_today.addDays(-1095), _today, 45);
    final goal = _goal(5000 * 3600);
    var best = 1 << 30;
    for (var i = 0; i < 5; i++) {
      final sw = Stopwatch()..start();
      _chart(entries, goal: goal);
      best = best < sw.elapsedMilliseconds ? best : sw.elapsedMilliseconds;
    }
    expect(best, lessThan(50));
  });

  test('no entries → null', () {
    expect(_chart(const []), isNull);
  });
}
