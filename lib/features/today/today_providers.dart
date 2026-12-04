import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../domain/day.dart';
import '../../domain/goal_plan.dart';

/// Tracked time of this week so far, of last week up to the same weekday,
/// and the character's total level.
typedef WeekSummary = ({int thisWeek, int lastWeekSoFar, int totalLevel});

/// The week summary over every skill's tracked time (prior experience
/// excluded), archived skills included.
final weekSummaryProvider = FutureProvider<WeekSummary>((ref) async {
  final dayData = await ref.watch(habitDayDataProvider.future);
  final today = await ref.watch(todayProvider.future);
  final character = await ref.watch(characterViewProvider.future);
  final byDay = <LocalDay, int>{};
  for (final perSkill in dayData.trackedSecondsBySkillDay.values) {
    for (final e in perSkill.entries) {
      byDay[e.key] = (byDay[e.key] ?? 0) + e.value;
    }
  }
  final c = weekComparison(byDay, today);
  return (
    thisWeek: c.thisWeek,
    lastWeekSoFar: c.lastWeekSoFar,
    totalLevel: character.totalLevel,
  );
});
