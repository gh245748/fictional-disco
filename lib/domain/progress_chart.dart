import 'certificates.dart';
import 'day.dart';
import 'goals.dart';
import 'level_curve.dart';
import 'models.dart';
import 'projection.dart';

enum ChartTargetKind { goal, certificate, hiddenTier }

class ChartTarget {
  const ChartTarget({
    required this.kind,
    required this.seconds,
    this.deadline,
    this.planStartDay,
    this.planStartSeconds = 0,
    this.certificate,
    this.tier,
  });

  final ChartTargetKind kind;

  /// Amount to reach on the chart's basis.
  final int seconds;

  /// Goal only.
  final LocalDay? deadline;

  /// Goal with a deadline only.
  final LocalDay? planStartDay;

  /// Cumulative at the end of the day before [planStartDay].
  final int planStartSeconds;
  final CertificateKind? certificate;
  final HiddenTier? tier;
}

class ProgressChartData {
  const ProgressChartData({
    required this.firstDay,
    required this.today,
    required this.cumulative,
    required this.daily,
    required this.average7,
    required this.target,
    required this.paceSecondsPerDay,
    required this.projectedDay,
    required this.slowDay,
    required this.fastDay,
    required this.hasFan,
    required this.slowOpen,
    required this.tooLittleData,
    required this.noRecentWork,
    required this.tooFar,
    required this.requiredDailySeconds,
    required this.daysEarly,
  });

  /// Earliest day of any entry of the skill (prior included).
  final LocalDay firstDay;
  final LocalDay today;

  /// Seconds at the end of each day; index 0 is [firstDay], the last is today.
  final List<int> cumulative;

  /// Tracked seconds per day (prior excluded), same indexing.
  final List<int> daily;

  /// Trailing mean of [daily] over up to 7 days, same indexing.
  final List<double> average7;

  /// Null after the 10,000-hour tier.
  final ChartTarget? target;
  final int paceSecondsPerDay;
  final LocalDay? projectedDay;

  /// Null when there is no fan or [slowOpen].
  final LocalDay? slowDay;

  /// Null when there is no fan.
  final LocalDay? fastDay;
  final bool hasFan;

  /// The fan is shown and its slowest block is 0 (or lands beyond
  /// [maxProjectionDays]).
  final bool slowOpen;

  /// Fewer than 7 days from the first tracked day to today.
  final bool tooLittleData;

  /// The pace is 0 (and there is enough data).
  final bool noRecentWork;

  /// Arrival beyond [maxProjectionDays].
  final bool tooFar;

  /// Goal with a deadline that is neither completed nor expired.
  final int? requiredDailySeconds;

  /// Days the projection lands before the deadline; negative when late.
  final int? daysEarly;
}

int _ceilDiv(int a, int b) => (a + b - 1) ~/ b;

LocalDay _earlier(LocalDay a, LocalDay b) => a.compareTo(b) <= 0 ? a : b;

LocalDay _later(LocalDay a, LocalDay b) => a.compareTo(b) >= 0 ? a : b;

/// Everything the skill-page progress chart draws. Null without entries on or
/// before [today]. Entries dated after [today] are ignored. [entries] and
/// [awards] belong to one skill; [entriesById] dates the awards.
ProgressChartData? progressChart({
  required List<TimeEntry> entries,
  required List<XpAward> awards,
  required Map<String, TimeEntry> entriesById,
  required Goal? activeGoal,
  required LocalDay today,
  required int dayStartHour,
}) {
  final days = <LocalDay>[
    for (final e in entries)
      dayOfInstant(e.startedAt, e.offsetMinutes, dayStartHour),
  ];
  LocalDay? firstDay;
  LocalDay? firstTracked;
  for (var i = 0; i < entries.length; i++) {
    final day = days[i];
    if (day.compareTo(today) > 0) continue;
    firstDay = firstDay == null ? day : _earlier(firstDay, day);
    if (!entries[i].isPrior) {
      firstTracked = firstTracked == null ? day : _earlier(firstTracked, day);
    }
  }
  if (firstDay == null) return null;

  final length = firstDay.daysUntil(today) + 1;
  final daily = List<int>.filled(length, 0);
  final added = List<int>.filled(length, 0);
  for (var i = 0; i < entries.length; i++) {
    if (days[i].compareTo(today) > 0) continue;
    final index = firstDay.daysUntil(days[i]);
    added[index] += entries[i].seconds;
    if (!entries[i].isPrior) daily[index] += entries[i].seconds;
  }
  if (activeGoal == null) {
    for (final a in awards) {
      final source = entriesById[a.entryId];
      if (source == null) continue;
      final day = dayOfInstant(
        source.startedAt,
        source.offsetMinutes,
        dayStartHour,
      );
      if (day.compareTo(today) > 0) continue;
      final index = firstDay.daysUntil(day);
      added[index < 0 ? 0 : index] += a.seconds;
    }
  }
  final cumulative = List<int>.filled(length, 0);
  final average7 = List<double>.filled(length, 0);
  var running = 0;
  var window = 0;
  for (var i = 0; i < length; i++) {
    running += added[i];
    cumulative[i] = running;
    window += daily[i];
    if (i >= 7) window -= daily[i - 7];
    average7[i] = window / (i + 1 < 7 ? i + 1 : 7);
  }
  final total = cumulative.last;

  // Pace.
  final tracked = <LocalDay, int>{};
  for (var i = 0; i < length; i++) {
    if (daily[i] > 0) tracked[firstDay.addDays(i)] = daily[i];
  }
  final pace = paceSecondsPerDay(tracked, today, firstTracked);
  final tooLittleData =
      firstTracked == null || firstTracked.daysUntil(today) + 1 < 7;
  final noRecentWork = !tooLittleData && pace == 0;

  // Target.
  ChartTarget? target;
  if (activeGoal != null) {
    final deadline = activeGoal.deadline;
    LocalDay? planStart;
    var planStartSeconds = 0;
    if (deadline != null) {
      // Same rule as goalPlanProvider: the day of createdAt, at the device's
      // offset then.
      planStart = dayOfInstant(
        activeGoal.createdAt,
        activeGoal.createdAt.toLocal().timeZoneOffset.inMinutes,
        dayStartHour,
      );
      final before = firstDay.daysUntil(planStart) - 1;
      planStartSeconds = before < 0
          ? 0
          : cumulative[before < length ? before : length - 1];
    }
    target = ChartTarget(
      kind: ChartTargetKind.goal,
      seconds: activeGoal.targetSeconds,
      deadline: deadline,
      planStartDay: planStart,
      planStartSeconds: planStartSeconds,
    );
  } else {
    for (final c in CertificateKind.values) {
      if (total < thresholdSeconds(c.level)) {
        target = ChartTarget(
          kind: ChartTargetKind.certificate,
          seconds: thresholdSeconds(c.level),
          certificate: c,
        );
        break;
      }
    }
    if (target == null) {
      final tier = nextHiddenTier(total);
      if (tier != null) {
        target = ChartTarget(
          kind: ChartTargetKind.hiddenTier,
          seconds: hiddenTierThresholdSeconds(tier),
          tier: tier,
        );
      }
    }
  }

  // Projection.
  final remaining = target == null ? 0 : target.seconds - total;
  GoalStatus? status;
  if (activeGoal != null) {
    status = goalStatus(
      activeGoal,
      realSeconds: total,
      paceSecondsPerDay: pace,
      today: today,
    );
  }
  LocalDay? projectedDay;
  var tooFar = false;
  if (!tooLittleData && pace > 0 && target != null && remaining > 0) {
    projectedDay = status != null
        ? status.projectedDay
        : today.addDays(_ceilDiv(remaining, pace));
    if (projectedDay != null &&
        today.daysUntil(projectedDay) > maxProjectionDays) {
      projectedDay = null;
      tooFar = true;
    }
  }

  // Fan: the last four weeks, each by its own average.
  var hasFan = false;
  var slowOpen = false;
  LocalDay? slowDay;
  LocalDay? fastDay;
  if (projectedDay != null && firstTracked != null) {
    final averages = <int>[];
    for (var k = 0; k < 4; k++) {
      final start = today.addDays(-7 * k - 6);
      if (start.compareTo(firstTracked) < 0) break;
      final from = firstDay.daysUntil(start);
      var sum = 0;
      for (var i = from; i < from + 7; i++) {
        sum += daily[i];
      }
      averages.add(sum ~/ 7);
    }
    if (averages.length >= 2) {
      final slow = averages.reduce((a, b) => a < b ? a : b);
      final fast = averages.reduce((a, b) => a > b ? a : b);
      LocalDay? arrival(int avg) {
        final day = today.addDays(_ceilDiv(remaining, avg));
        return today.daysUntil(day) > maxProjectionDays ? null : day;
      }

      fastDay = fast > 0 ? arrival(fast) : null;
      if (fastDay != null) {
        hasFan = true;
        slowDay = slow > 0 ? arrival(slow) : null;
        slowOpen = slowDay == null;
      }
    }
  }

  final deadline = activeGoal?.deadline;
  return ProgressChartData(
    firstDay: firstDay,
    today: today,
    cumulative: cumulative,
    daily: daily,
    average7: average7,
    target: target,
    paceSecondsPerDay: pace,
    projectedDay: projectedDay,
    slowDay: slowDay,
    fastDay: fastDay,
    hasFan: hasFan,
    slowOpen: slowOpen,
    tooLittleData: tooLittleData,
    noRecentWork: noRecentWork,
    tooFar: tooFar,
    requiredDailySeconds: status?.requiredDailySeconds,
    daysEarly: projectedDay != null && deadline != null
        ? projectedDay.daysUntil(deadline)
        : null,
  );
}

/// Last day the chart's time axis shows: the latest of today, the projection,
/// the slow end of the fan and the deadline, plus 18 days, but never more
/// than 730 days after today.
LocalDay chartAxisEnd(ProgressChartData d) {
  var end = d.today;
  for (final day in [d.projectedDay, d.slowDay, d.target?.deadline]) {
    if (day != null) end = _later(end, day);
  }
  final cap = d.today.addDays(730);
  return _earlier(end.addDays(18), cap);
}
