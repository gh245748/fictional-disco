import 'certificates.dart';
import 'day.dart';
import 'format.dart';
import 'goals.dart';
import 'heatmap.dart';
import 'level_curve.dart';
import 'models.dart';
import 'rust.dart';
import 'titles.dart';

/// Milestones further away than this many days (50 years) have no date.
const int maxProjectionDays = 18262;

/// A daily need above this many seconds (8 h) counts as hard.
const int hardDailySeconds = 8 * 3600;

const int _sentinelDays = 1 << 30;

int _ceilDiv(int a, int b) => (a + b - 1) ~/ b;

/// A chosen rhythm: [minutesPerDay] on [daysPerWeek] days a week.
class Pace {
  const Pace({required this.minutesPerDay, required this.daysPerWeek});

  final int minutesPerDay;
  final int daysPerWeek;

  int get weeklySeconds => minutesPerDay * 60 * daysPerWeek;
}

int _roundTo5(num x) => (x / 5).round() * 5;

/// The pace Hesapla starts from; [fromHistory] is false when it is the
/// 30 min x 5 days default because nothing was tracked lately.
class StartingPace extends Pace {
  const StartingPace({
    required super.minutesPerDay,
    required super.daysPerWeek,
    required this.fromHistory,
  });

  final bool fromHistory;
}

/// The pace the skill actually keeps over its last 28 days, or since its
/// first tracked day when that is more recent (as [paceSecondsPerDay] does);
/// prior entries do not count. Days a week are the working days per week of
/// that window; minutes spread its total over them, rounded to 5. Over
/// 240 min a day adds days first (up to 7) so the weekly total survives.
/// The 30 min x 5 days default, not [StartingPace.fromHistory], when nothing
/// was tracked in the window.
StartingPace startingPace(
  String skillId,
  Iterable<TimeEntry> entries,
  LocalDay today,
  int dayStartHour,
) {
  const fallback = StartingPace(
    minutesPerDay: 30,
    daysPerWeek: 5,
    fromHistory: false,
  );
  final mine = entries.where((e) => e.skillId == skillId).toList();
  final tracked = trackedByDay(mine, dayStartHour);
  LocalDay? firstTracked;
  for (final day in tracked.keys) {
    if (firstTracked == null || day.compareTo(firstTracked) < 0) {
      firstTracked = day;
    }
  }
  if (firstTracked == null) return fallback;
  final sinceFirst = firstTracked.daysUntil(today) + 1;
  final window = sinceFirst < paceWindowDays ? sinceFirst : paceWindowDays;
  if (window <= 0) return fallback;
  final first = today.addDays(1 - window);
  var total = 0;
  var working = 0;
  tracked.forEach((day, seconds) {
    if (day.compareTo(first) < 0 || day.compareTo(today) > 0) return;
    total += seconds;
    if (seconds >= workingDaySeconds) working++;
  });
  if (total == 0) return fallback;
  final weeks = window / 7;
  int minutesOn(int days) => _roundTo5(total / 60 / (days * weeks));
  var days = (working / weeks).round().clamp(1, 7);
  while (days < 7 && minutesOn(days) > 240) {
    days++;
  }
  return StartingPace(
    minutesPerDay: minutesOn(days).clamp(5, 240),
    daysPerWeek: days,
    fromHistory: true,
  );
}

/// Whole days (rounded up) to collect [neededSeconds] at [pace]; weekdays are
/// not simulated. A pace of 0 never arrives.
int daysToReach(int neededSeconds, Pace pace) {
  if (neededSeconds <= 0) return 0;
  final weekly = pace.weeklySeconds;
  if (weekly <= 0) return _sentinelDays;
  return _ceilDiv(neededSeconds * 7, weekly);
}

enum MilestoneKind { level, certificate, hiddenTier }

class Milestone {
  const Milestone({
    required this.kind,
    required this.xpSeconds,
    required this.label,
    required this.date,
    required this.daysAway,
    this.level,
    this.certificate,
    this.tier,
  });

  final MilestoneKind kind;
  final int? level;
  final CertificateKind? certificate;
  final HiddenTier? tier;
  final int xpSeconds;
  final String label;

  /// Null when more than 50 years away.
  final LocalDay? date;
  final int daysAway;

  bool get tooFar => date == null;
}

/// The next level, each certificate not yet earned and, from Sv. 99, the next
/// hidden tier, in the order they are reached.
List<Milestone> forwardMilestones({
  required int currentXp,
  required Pace pace,
  required LocalDay today,
}) {
  Milestone make({
    required MilestoneKind kind,
    required int xp,
    required String label,
    int? level,
    CertificateKind? certificate,
    HiddenTier? tier,
  }) {
    final days = daysToReach(xp - currentXp, pace);
    return Milestone(
      kind: kind,
      xpSeconds: xp,
      label: label,
      level: level,
      certificate: certificate,
      tier: tier,
      daysAway: days,
      date: days > maxProjectionDays ? null : today.addDays(days),
    );
  }

  final unearned = [
    for (final c in CertificateKind.values)
      if (currentXp < thresholdSeconds(c.level)) c,
  ];
  final out = <Milestone>[];
  final current = levelForXp(currentXp);
  if (current < maxLevel) {
    final next = current + 1;
    // A certificate level is shown as the certificate, not twice.
    if (!unearned.any((c) => c.level == next)) {
      out.add(
        make(
          kind: MilestoneKind.level,
          xp: thresholdSeconds(next),
          level: next,
          label: 'Sv. $next · ${titleForLevel(next)}',
        ),
      );
    }
  }
  for (final c in unearned) {
    final xp = thresholdSeconds(c.level);
    out.add(
      make(
        kind: MilestoneKind.certificate,
        xp: xp,
        certificate: c,
        label: c == CertificateKind.usta
            ? '${c.title} · ${xp ~/ 3600} saat'
            : c.title,
      ),
    );
  }
  final tier = nextHiddenTier(currentXp);
  if (tier != null) {
    final xp = hiddenTierThresholdSeconds(tier);
    out.add(
      make(
        kind: MilestoneKind.hiddenTier,
        xp: xp,
        tier: tier,
        label: '${hiddenTierName(tier)} · ${xp ~/ 3600} saat',
      ),
    );
  }
  return out;
}

/// "Şu anki tempona göre {N ay/gün} erken|geç", or "Bu, şu anki tempon." when
/// the paces differ by 5 % or less. The yardstick is the next unearned
/// certificate (Sv. 99 once all are earned). Null when a pace is 0, or when
/// the yardstick is already reached.
String? paceComparison({
  required int currentXp,
  required Pace chosen,
  required Pace current,
  required LocalDay today,
}) {
  if (chosen.weeklySeconds <= 0 || current.weeklySeconds <= 0) return null;
  const same = 'Bu, şu anki tempon.';
  final diffRatio =
      (chosen.weeklySeconds - current.weeklySeconds).abs() /
      current.weeklySeconds;
  if (diffRatio <= 0.05) return same;

  var target = thresholdSeconds(maxLevel);
  for (final c in CertificateKind.values) {
    if (currentXp < thresholdSeconds(c.level)) {
      target = thresholdSeconds(c.level);
      break;
    }
  }
  final needed = target - currentXp;
  if (needed <= 0) return null;
  final delta = daysToReach(needed, current) - daysToReach(needed, chosen);
  if (delta == 0) return same;
  final n = delta.abs();
  final span = n >= 60 ? '${(n / 30).round()} ay' : '$n gün';
  return 'Şu anki tempona göre $span ${delta > 0 ? 'erken' : 'geç'}';
}

/// Panels earned a year at [pace]: floor(min x days x 52 / 3000).
int panelsPerYear(Pace pace) =>
    pace.minutesPerDay * pace.daysPerWeek * 52 ~/ 3000;

class Need {
  const Need({
    required this.dailySeconds,
    required this.daysPerWeek,
    required this.weeklySeconds,
    required this.hard,
    required this.alreadyReached,
  });

  final int dailySeconds;
  final int daysPerWeek;
  final int weeklySeconds;
  final bool hard;
  final bool alreadyReached;
}

/// What it takes, on [daysPerWeek] days a week, to get from [currentXp] to
/// [targetXp] by [date] (calendar days from [today], inclusive). Daily time is
/// rounded up to a whole minute; over 8 h is hard.
Need backwardNeed({
  required int currentXp,
  required int targetXp,
  required LocalDay today,
  required LocalDay date,
  required int daysPerWeek,
}) {
  final needed = targetXp - currentXp;
  if (needed <= 0) {
    return Need(
      dailySeconds: 0,
      daysPerWeek: daysPerWeek,
      weeklySeconds: 0,
      hard: false,
      alreadyReached: true,
    );
  }
  final calendarDays = (today.daysUntil(date) + 1).clamp(1, _sentinelDays);
  final daily = _ceilDiv(needed * 7, calendarDays * daysPerWeek);
  final rounded = _ceilDiv(daily, 60) * 60;
  return Need(
    dailySeconds: rounded,
    daysPerWeek: daysPerWeek,
    weeklySeconds: rounded * daysPerWeek,
    hard: rounded > hardDailySeconds,
    alreadyReached: false,
  );
}

/// The study days (DateTime.weekday, 1 = Monday) a goal saved for
/// [daysPerWeek] days a week gets: 1 Mon; 2 Tue, Thu; 3 Mon, Wed, Fri;
/// 4 Mon, Tue, Thu, Fri; 5 Mon–Fri; 6 Mon–Sat; 7 every day (empty).
Set<int> planWeekdaysFor(int daysPerWeek) => switch (daysPerWeek) {
  1 => {1},
  2 => {2, 4},
  3 => {1, 3, 5},
  4 => {1, 2, 4, 5},
  5 => {1, 2, 3, 4, 5},
  6 => {1, 2, 3, 4, 5, 6},
  _ => <int>{},
};

class TrialRow {
  const TrialRow({
    required this.horizon,
    required this.totalSeconds,
    required this.level,
    required this.title,
  });

  final String horizon;
  final int totalSeconds;
  final int level;
  final String title;
}

const _trialHorizons = <(String, int)>[
  ('1 ay', 30),
  ('6 ay', 182),
  ('1 yıl', 365),
  ('5 yıl', 1826),
];

/// Where a new skill starting at [priorSeconds] stands after each horizon.
List<TrialRow> trialRows({required int priorSeconds, required Pace pace}) => [
  for (final (label, days) in _trialHorizons)
    () {
      final total = priorSeconds + days * pace.weeklySeconds ~/ 7;
      final level = levelForXp(total);
      return TrialRow(
        horizon: label,
        totalSeconds: total,
        level: level,
        title: titleForLevel(level),
      );
    }(),
];

/// The day a new skill starting at [priorSeconds] earns its first certificate
/// not yet covered by that start; null when none is left or it is over 50
/// years away.
LocalDay? trialFirstCertificateDate({
  required int priorSeconds,
  required Pace pace,
  required LocalDay today,
}) {
  for (final c in CertificateKind.values) {
    final xp = thresholdSeconds(c.level);
    if (priorSeconds >= xp) continue;
    final days = daysToReach(xp - priorSeconds, pace);
    return days > maxProjectionDays ? null : today.addDays(days);
  }
  return null;
}

/// "14 Haziran", or "Mart 2029" when [date] is more than 730 days from
/// [today]. Requires `initializeDateFormatting('tr')`.
String formatMilestoneDate(LocalDay date, LocalDay today) =>
    today.daysUntil(date) > 730
    ? formatMonthYear(date.toDateTime())
    : formatDayMonth(date.toDateTime());

/// "3 gün", "7 ay", "12 yıl": roughly how long [days] is.
String formatTimeAway(int days) {
  if (days < 60) return '$days gün';
  if (days < 730) return '${(days / 30).round()} ay';
  return '${(days / 365).round()} yıl';
}
