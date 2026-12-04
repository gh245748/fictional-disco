import '../../domain/format.dart';
import '../../domain/goal_plan.dart';

/// How this week compares with the plan; never blaming.
String paceLine(GoalWeekPlan plan) => switch (plan.pace) {
  WeekPace.onPace => 'Tempodasın.',
  WeekPace.ahead => 'Plandan öndesin.',
  WeekPace.behind => 'Biraz geridesin — toparlamak kolay.',
  WeekPace.done => 'Bu haftanın hedefi tamam.',
  WeekPace.noPlan => 'İlk haftanı başlat; tempon buradan çıkacak.',
};

/// What is enough today, or why today has no share; null when there is
/// nothing to say.
String? suggestionLine(GoalWeekPlan plan) {
  final s = plan.todaySuggestionSeconds;
  if (s != null) return 'Bugün ${formatDuration(s)} yeter.';
  if (!plan.todayIsPlanDay && plan.pace != WeekPace.noPlan) {
    return 'Bugün plan dışı; çalışırsan öne geçersin.';
  }
  return null;
}

/// "Üst üste 3 hafta hedef tamam"; null below one week.
String? streakLine(GoalWeekPlan plan) => plan.streakWeeks >= 1
    ? 'Üst üste ${plan.streakWeeks} hafta hedef tamam'
    : null;
