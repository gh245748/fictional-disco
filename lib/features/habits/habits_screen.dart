import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../domain/day.dart';
import '../../domain/habits.dart';
import '../../domain/models.dart';
import '../../ui/theme.dart';
import '../../ui/widgets/buttons.dart';
import '../../ui/widgets/section_header.dart';
import 'habit_row.dart';

const _weekdayNames = ['Pzt', 'Sal', 'Çar', 'Per', 'Cum', 'Cmt', 'Paz'];

/// Every habit, grouped by when it is due. Opens from "Tümü" on Today.
class HabitsScreen extends ConsumerWidget {
  const HabitsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final habits = ref.watch(habitsProvider).value;
    final today = ref.watch(todayProvider).value;
    final data = ref.watch(habitDayDataProvider).value;
    final bar = AppBar(
      title: const Text('Alışkanlıklar', style: MeskType.sectionTitle),
      actions: [
        IconButton(
          tooltip: 'Yeni alışkanlık',
          icon: const Icon(Icons.add, color: MeskColors.accent),
          onPressed: () => context.push('/aliskanlik/yeni'),
        ),
      ],
    );
    if (habits == null || today == null || data == null) {
      return Scaffold(appBar: bar);
    }
    if (habits.isEmpty) {
      return Scaffold(
        appBar: bar,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 12,
              children: [
                const Text(
                  'Henüz alışkanlık yok. İlkini ekle.',
                  textAlign: TextAlign.center,
                  style: MeskType.caption,
                ),
                MeskPrimaryButton(
                  label: 'Yeni alışkanlık',
                  icon: Icons.add,
                  onPressed: () => context.push('/aliskanlik/yeni'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final dueToday = <TodayHabit>[];
    final thisWeek = <TodayHabit>[];
    final otherDays = <Habit>[];
    final archived = <Habit>[];
    for (final h in habits) {
      if (h.archivedAt != null) {
        archived.add(h);
        continue;
      }
      final view = _view(h, today, data);
      if (h.schedule is TimesPerWeekSchedule) {
        (view.done ? dueToday : thisWeek).add(view);
      } else if (isScheduledOn(h, today)) {
        dueToday.add(view);
      } else {
        otherDays.add(h);
      }
    }

    return Scaffold(
      appBar: bar,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          if (dueToday.isNotEmpty) ...[
            const _Heading('Bugün'),
            for (final v in dueToday) HabitRow(v),
          ],
          if (thisWeek.isNotEmpty) ...[
            const _Heading('Bu hafta'),
            for (final v in thisWeek) HabitRow(v, subtitle: _weekSubtitle(v)),
          ],
          if (otherDays.isNotEmpty) ...[
            const _Heading('Başka günler'),
            for (final h in otherDays)
              _PlainRow(h, _daysLabel(h.schedule as WeekdaysSchedule)),
          ],
          if (archived.isNotEmpty) _Archive(archived),
        ],
      ),
    );
  }
}

TodayHabit _view(Habit h, LocalDay today, HabitDayData data) {
  final schedule = h.schedule;
  final weekly = schedule is TimesPerWeekSchedule;
  return TodayHabit(
    habit: h,
    done: isCompletedOn(h, today, data),
    progressSeconds: h.kind == HabitKind.timed
        ? timedSecondsOn(h, today, data)
        : null,
    weekDone: weekly ? weekCompletions(h, today, data) : null,
    weekTarget: weekly ? schedule.times : null,
    streak: currentStreak(h, today, data),
  );
}

String _weekSubtitle(TodayHabit v) {
  final left = v.weekTarget! - v.weekDone!;
  return '${habitSubtitle(v)} · ${left > 0 ? '$left kalan' : 'tamam'}';
}

String _daysLabel(WeekdaysSchedule s) =>
    ([...s.weekdays]..sort()).map((d) => _weekdayNames[d - 1]).join(' · ');

class _Heading extends StatelessWidget {
  const _Heading(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 6),
    child: SectionHeader(title: title),
  );
}

/// A habit without a check or ring; the whole row opens the editor.
class _PlainRow extends StatelessWidget {
  const _PlainRow(this.habit, this.subtitle);

  final Habit habit;
  final String subtitle;

  @override
  Widget build(BuildContext context) => InkWell(
    key: ValueKey('habit-open-${habit.id}'),
    onTap: () => context.push('/aliskanlik/${habit.id}'),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(habit.name, style: MeskType.body15),
            Text(subtitle, style: MeskType.caption),
          ],
        ),
      ),
    ),
  );
}

class _Archive extends StatefulWidget {
  const _Archive(this.habits);

  final List<Habit> habits;

  @override
  State<_Archive> createState() => _ArchiveState();
}

class _ArchiveState extends State<_Archive> {
  bool _open = false;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SizedBox(height: 16),
      Semantics(
        button: true,
        expanded: _open,
        child: InkWell(
          onTap: () => setState(() => _open = !_open),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Arşiv (${widget.habits.length})',
                    style: MeskType.sectionTitle,
                  ),
                ),
                Icon(
                  _open ? Icons.expand_less : Icons.expand_more,
                  color: MeskColors.muted,
                ),
              ],
            ),
          ),
        ),
      ),
      if (_open)
        for (final h in widget.habits) _PlainRow(h, 'Arşivlendi'),
    ],
  );
}
