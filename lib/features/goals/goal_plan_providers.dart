import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../app/views.dart';
import '../../domain/day.dart';
import '../../domain/goal_plan.dart';
import '../../domain/habits.dart';
import '../../domain/models.dart';

/// A goal with the skill it belongs to and its weekly plan.
class GoalPlanView {
  const GoalPlanView({
    required this.goal,
    required this.skill,
    required this.plan,
  });

  final Goal goal;
  final SkillView skill;
  final GoalWeekPlan plan;
}

/// The plan of [goal]: its creation day follows the app's logical-day rule,
/// and only the tracked time of its own skill counts.
GoalPlanView _planView(
  Goal goal,
  SkillView skill,
  HabitDayData dayData,
  LocalDay today,
  int dayStartHour,
  Clock clock,
) => GoalPlanView(
  goal: goal,
  skill: skill,
  plan: goalWeekPlan(
    goal,
    realSeconds: skill.totals.realSeconds,
    trackedByDay: dayData.trackedSecondsBySkillDay[goal.skillId] ?? const {},
    today: today,
    createdDay: dayOfInstant(
      goal.createdAt,
      clock.offsetMinutesAt(goal.createdAt),
      dayStartHour,
    ),
    planWeekdays: goal.planWeekdays,
  ),
);

/// The weekly plan of the goal [id]; null when the goal or its skill does not
/// exist.
final goalPlanProvider = FutureProvider.family<GoalPlanView?, String>((
  ref,
  id,
) async {
  final goals = await ref.watch(goalsProvider.future);
  final goal = goals.where((g) => g.id == id).firstOrNull;
  if (goal == null) return null;
  final views = await ref.watch(skillViewsProvider.future);
  final skill = views.where((v) => v.skill.id == goal.skillId).firstOrNull;
  if (skill == null) return null;
  final dayData = await ref.watch(habitDayDataProvider.future);
  final today = await ref.watch(todayProvider.future);
  final dayStartHour = await ref.watch(
    settingsProvider.selectAsync((s) => s.dayStartHour),
  );
  final clock = ref.watch(clockProvider);
  return _planView(goal, skill, dayData, today, dayStartHour, clock);
});

/// Plans of the active goals whose deadline has not passed, archived skills
/// left out (Today's invite also offers only active skills): behind first,
/// then the nearest deadline, goals without a deadline last.
final activeGoalPlansProvider = FutureProvider<List<GoalPlanView>>((ref) async {
  final views = await ref.watch(skillViewsProvider.future);
  final dayData = await ref.watch(habitDayDataProvider.future);
  final today = await ref.watch(todayProvider.future);
  final dayStartHour = await ref.watch(
    settingsProvider.selectAsync((s) => s.dayStartHour),
  );
  final clock = ref.watch(clockProvider);
  final plans = <GoalPlanView>[];
  for (final skill in views) {
    final goal = skill.activeGoal;
    if (goal == null || skill.skill.archived) continue;
    final deadline = goal.deadline;
    if (deadline != null && deadline.compareTo(today) < 0) continue;
    plans.add(_planView(goal, skill, dayData, today, dayStartHour, clock));
  }
  int rank(GoalPlanView p) => p.plan.pace == WeekPace.behind ? 0 : 1;
  plans.sort((a, b) {
    final byPace = rank(a).compareTo(rank(b));
    if (byPace != 0) return byPace;
    final da = a.goal.deadline;
    final db = b.goal.deadline;
    final int byDeadline;
    if (da == null || db == null) {
      byDeadline = da == null && db == null ? 0 : (da == null ? 1 : -1);
    } else {
      byDeadline = da.compareTo(db);
    }
    return byDeadline != 0 ? byDeadline : a.goal.id.compareTo(b.goal.id);
  });
  return plans;
});
