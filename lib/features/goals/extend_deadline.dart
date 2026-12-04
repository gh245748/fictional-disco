import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../domain/day.dart';
import '../../domain/models.dart';
import 'goals_controller.dart';

/// "Tarihi uzat": picks a new deadline for [goal], suggesting a week after
/// the later of today and the current deadline, and saves it.
Future<void> extendGoalDeadline(
  BuildContext context,
  WidgetRef ref,
  Goal goal,
) async {
  final today = await ref.read(todayProvider.future);
  if (!context.mounted) return;
  final deadline = goal.deadline;
  final from = deadline != null && deadline.compareTo(today) > 0
      ? deadline
      : today;
  final initial = from.addDays(7).toDateTime();
  final picked = await showDatePicker(
    context: context,
    initialDate: initial,
    firstDate: today.toDateTime(),
    lastDate: DateTime(initial.year + 20),
  );
  if (picked == null) return;
  await ref
      .read(goalsControllerProvider)
      .extend(goal.id, LocalDay(picked.year, picked.month, picked.day));
}
