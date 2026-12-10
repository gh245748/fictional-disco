import '../../domain/format.dart';
import '../../domain/goal_plan.dart';

/// How this week compares with the plan; never blaming. "Kolay" only when
/// the gap is within one study day's share; a catch-up of more than a
/// working day a day is called hard, with the way out.
String paceLine(GoalWeekPlan plan) {
  if (plan.catchUpHard) {
    return plan.hasDeadline
        ? 'Bu hafta hedefe yetişmek zor; son tarihi uzatmayı '
              'düşünebilirsin.'
        : 'Bu haftanın hedefi zor görünüyor; kendi temponda devam et.';
  }
  return switch (plan.pace) {
    WeekPace.onPace => 'Tempodasın.',
    WeekPace.ahead => 'Plandan öndesin.',
    WeekPace.behind =>
      plan.behindSeconds <= plan.plannedPerDaySeconds
          ? 'Biraz geridesin — toparlamak kolay.'
          : 'Biraz geridesin; adım adım toparlarsın.',
    WeekPace.done => 'Bu haftanın hedefi tamam.',
    WeekPace.noPlan => 'İlk haftanı başlat; tempon buradan çıkacak.',
    WeekPace.startsNextWeek => 'Planın pazartesi başlıyor.',
  };
}

/// Whether the goal card shows its own "Tarihi uzat": an expired goal, or a
/// hard catch-up on a goal with a deadline. The progress chart skips its
/// button when this is true, so the page never shows two.
bool goalCardShowsExtend({
  required bool expired,
  required bool hasDeadline,
  GoalWeekPlan? plan,
}) => expired || (plan != null && plan.catchUpHard && hasDeadline);

/// What is enough today, or why today has no share; null when there is
/// nothing to say (a hard catch-up never claims an amount "yeter").
String? suggestionLine(GoalWeekPlan plan) {
  if (plan.catchUpHard) return null;
  final s = plan.todaySuggestionSeconds;
  if (s != null) return 'Bugün ${formatDuration(s)} yeter.';
  if (!plan.todayIsPlanDay && plan.pace != WeekPace.noPlan) {
    return 'Bugün plan dışı; çalışırsan öne geçersin.';
  }
  return null;
}

/// "Üst üste 3 hafta hedef tamam"; for one week "Geçen haftanın hedefi
/// tamamdı", or nothing when that week is this one (the pace line says so).
String? streakLine(GoalWeekPlan plan) {
  final n = plan.streakWeeks;
  if (n >= 2) return 'Üst üste $n hafta hedef tamam';
  if (n == 1 && plan.pace != WeekPace.done) {
    return 'Geçen haftanın hedefi tamamdı';
  }
  return null;
}
