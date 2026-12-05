import 'day.dart';
import 'heatmap.dart';
import 'models.dart';

/// Tracked seconds a logical day needs to count as a working day.
const int workingDaySeconds = 600;

/// The window, in days ending on the last working day, that sets a skill's own rhythm.
const int _windowDays = 56;
const int _defaultThresholdDays = 14;
const int _minThresholdDays = 7;
const int _maxThresholdDays = 30;

enum RustShade { light, noticeable, deep }

class SkillRust {
  const SkillRust({
    required this.skillId,
    required this.daysResting,
    required this.thresholdDays,
    required this.shade,
  });

  final String skillId;
  final int daysResting;
  final int thresholdDays;
  final RustShade shade;

  double get ratio => daysResting / thresholdDays;
}

/// Logical days on which [skillId] got at least 10 minutes of tracked time
/// (prior experience excluded), ascending.
List<LocalDay> workingDaysOf(
  String skillId,
  Iterable<TimeEntry> entries,
  int dayStartHour,
) {
  final tracked = trackedByDay(
    entries.where((e) => e.skillId == skillId),
    dayStartHour,
  );
  return [
    for (final e in tracked.entries)
      if (e.value >= workingDaySeconds) e.key,
  ]..sort();
}

/// Days of rest after which [workingDays] (ascending) start to rust: twice
/// the median gap between the working days of the 56 days ending on the last
/// one (inclusive), clamped to 7..30. 14 when fewer than 3 fall in that
/// window. Resting does not move the window, so it cannot erode the rhythm.
int rustThresholdDays(List<LocalDay> workingDays) {
  if (workingDays.isEmpty) return _defaultThresholdDays;
  final last = workingDays.last;
  final window = [
    for (final d in workingDays)
      if (d.daysUntil(last) < _windowDays) d,
  ];
  if (window.length < 3) return _defaultThresholdDays;
  final gaps = [
    for (var i = 1; i < window.length; i++) window[i - 1].daysUntil(window[i]),
  ]..sort();
  final mid = gaps.length ~/ 2;
  // Twice the median: for an even count the two middle gaps simply add up.
  final doubled = gaps.length.isOdd ? 2 * gaps[mid] : gaps[mid - 1] + gaps[mid];
  return doubled.clamp(_minThresholdDays, _maxThresholdDays);
}

/// The rust on [skill], or null when it has none: no working day yet,
/// archived, or rested for less than the threshold.
SkillRust? rustFor(
  Skill skill,
  Iterable<TimeEntry> entries,
  LocalDay today,
  int dayStartHour,
) {
  if (skill.archivedAt != null) return null;
  final days = workingDaysOf(skill.id, entries, dayStartHour);
  if (days.isEmpty) return null;
  final resting = days.last.daysUntil(today);
  final threshold = rustThresholdDays(days);
  if (resting < threshold) return null;
  final shade = resting >= 3 * threshold
      ? RustShade.deep
      : resting >= 2 * threshold
      ? RustShade.noticeable
      : RustShade.light;
  return SkillRust(
    skillId: skill.id,
    daysResting: resting,
    thresholdDays: threshold,
    shade: shade,
  );
}

/// The rust to nudge about on Today: the highest ratio among skills not
/// snoozed (a snooze lasts while its day is after [today]).
SkillRust? rustNudge(
  List<SkillRust> rusts,
  Map<String, LocalDay> snoozedUntil,
  LocalDay today,
) {
  SkillRust? best;
  for (final r in rusts) {
    final until = snoozedUntil[r.skillId];
    if (until != null && until.compareTo(today) > 0) continue;
    if (best == null || r.ratio > best.ratio) best = r;
  }
  return best;
}
