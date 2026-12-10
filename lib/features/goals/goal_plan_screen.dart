import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/format.dart';
import '../../domain/goal_plan.dart';
import '../../ui/theme.dart';
import '../../ui/widgets/buttons.dart';
import '../../ui/widgets/mesk_card.dart';
import '../../ui/widgets/progress_bar.dart';
import '../../ui/widgets/section_header.dart';
import 'extend_deadline.dart';
import 'goal_plan_providers.dart';
import 'goals_controller.dart';
import 'pace_copy.dart';
import 'week_strip.dart';
import '../../ui/pixel/pixel_glyphs.dart';
import '../../ui/pixel/pixel_icon.dart';

/// How many upcoming weeks are listed before "ve N hafta daha".
const _upcomingShown = 4;

/// The weekly plan of one goal: streak, this week day by day, optional study
/// days, past and upcoming weeks.
class GoalPlanScreen extends ConsumerWidget {
  const GoalPlanScreen({super.key, required this.goalId});

  final String goalId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(goalPlanProvider(goalId));
    final data = view.value;
    if (data == null) {
      return Scaffold(
        appBar: AppBar(),
        body: view.isLoading
            ? null
            : const Center(
                child: Text('Hedef bulunamadı.', style: MeskType.caption),
              ),
      );
    }
    final goal = data.goal;
    final plan = data.plan;
    final deadline = goal.deadline;
    final suggestion = suggestionLine(plan);
    final streak = streakLine(plan);
    return Scaffold(
      appBar: AppBar(
        title: Text(data.skill.skill.name, style: MeskType.sectionTitle),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            Text(
              'Hedef ${formatHours(goal.targetSeconds)}'
              '${deadline == null ? '' : ' · ${formatDate(deadline.toDateTime())}'}',
              style: MeskType.body14,
            ),
            if (data.skill.goal?.projectedDay case final p?)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  'Bu hızla ${formatDayMonth(p.toDateTime())}',
                  style: MeskType.caption,
                ),
              ),
            if (streak != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  streak,
                  style: MeskType.body14.copyWith(color: MeskColors.accent),
                ),
              ),
            const SizedBox(height: 20),
            const SectionHeader(title: 'Bu hafta'),
            const SizedBox(height: 10),
            MeskCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 12,
                children: [
                  Text(
                    '${formatDuration(plan.weekDoneSeconds)} / '
                    '${formatDuration(plan.weekTargetSeconds)}',
                    style: MeskType.levelNumber,
                  ),
                  if (plan.weekTargetSeconds > 0)
                    MeskProgressBar(
                      value: plan.weekDoneSeconds / plan.weekTargetSeconds,
                      color: MeskColors.accent,
                      height: 4,
                    ),
                  WeekStrip(days: plan.days),
                  Text(paceLine(plan), style: MeskType.body15),
                  if (suggestion != null)
                    Text(suggestion, style: MeskType.caption),
                  if (plan.catchUpHard && deadline != null)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: MeskTextButton(
                        'Tarihi uzat',
                        key: const ValueKey('plan-extend'),
                        onPressed: () => extendGoalDeadline(context, ref, goal),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            const MeskLabel('Çalışma günlerim'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (var d = 1; d <= 7; d++)
                  FilterChip(
                    key: ValueKey('plan-day-$d'),
                    label: Text(weekdayShortNames[d - 1]),
                    selected: goal.planWeekdays.contains(d),
                    side: goal.planWeekdays.contains(d)
                        ? meskSelectedChipSide
                        : null,
                    onSelected: (v) => ref
                        .read(goalsControllerProvider)
                        .setPlanWeekdays(goal.id, {
                          for (final w in goal.planWeekdays)
                            if (w != d) w,
                          if (v) d,
                        }),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            const Text(
              'Seçmezsen plan her güne yayılır.',
              style: MeskType.caption,
            ),
            if (plan.pastWeeks.isNotEmpty) ...[
              const SizedBox(height: 24),
              const SectionHeader(title: 'Geçen haftalar'),
              const SizedBox(height: 6),
              for (final w in plan.pastWeeks.reversed) _PastWeekRow(w),
            ],
            if (plan.upcomingWeeks.isNotEmpty) ...[
              const SizedBox(height: 24),
              SectionHeader(
                title: 'Gelecek haftalar',
                trailing: Text(
                  '${plan.upcomingWeeks.length} hafta',
                  style: MeskType.caption,
                ),
              ),
              const SizedBox(height: 6),
              for (final w in plan.upcomingWeeks.take(_upcomingShown))
                _WeekRow(
                  week: w,
                  trailing: formatDuration(w.targetSeconds),
                  leading: const SizedBox(width: 18),
                ),
              if (plan.upcomingWeeks.length > _upcomingShown)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    've ${plan.upcomingWeeks.length - _upcomingShown} hafta daha',
                    style: MeskType.caption,
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PastWeekRow extends StatelessWidget {
  const _PastWeekRow(this.week);

  final WeekResult week;

  @override
  Widget build(BuildContext context) {
    // A week without a target (the first week of a goal without deadline,
    // say) was neither met nor missed.
    if (week.targetSeconds <= 0) {
      return _WeekRow(
        week: week,
        leading: const SizedBox(width: 18),
        trailing: '${formatDuration(week.doneSeconds)} — hedef yoktu',
      );
    }
    final met = week.met;
    return _WeekRow(
      week: week,
      leading: PixelIcon(
        met ? PixelGlyph.check : PixelGlyph.close,
        size: 18,
        color: met ? MeskColors.accent : MeskColors.faint,
      ),
      trailing:
          '${formatDuration(week.doneSeconds)} / '
          '${formatDuration(week.targetSeconds)}',
    );
  }
}

class _WeekRow extends StatelessWidget {
  const _WeekRow({
    required this.week,
    required this.leading,
    required this.trailing,
  });

  final WeekResult week;
  final Widget leading;
  final String trailing;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 44),
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: MeskColors.divider)),
    ),
    child: Row(
      spacing: 10,
      children: [
        leading,
        Expanded(
          child: Text(
            '${formatDayMonth(week.weekStart.toDateTime())} haftası',
            style: MeskType.body14,
          ),
        ),
        Text(trailing, style: MeskType.caption),
      ],
    ),
  );
}
