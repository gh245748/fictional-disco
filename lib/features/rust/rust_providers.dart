import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../domain/rust.dart';

/// The rust on every skill that has any, by skill id.
final rustProvider = FutureProvider<Map<String, SkillRust>>((ref) async {
  final skills = await ref.watch(skillsProvider.future);
  final entries = await ref.watch(entriesProvider.future);
  final dayStartHour = await ref.watch(
    settingsProvider.selectAsync((s) => s.dayStartHour),
  );
  final today = await ref.watch(todayProvider.future);
  return {
    for (final s in skills) s.id: ?rustFor(s, entries, today, dayStartHour),
  };
});

/// The rust Today nudges about, or null: none, or all of them snoozed.
final rustNudgeProvider = FutureProvider<SkillRust?>((ref) async {
  final rusts = await ref.watch(rustProvider.future);
  final snoozed = await ref.watch(
    settingsProvider.selectAsync((s) => s.rustSnoozedUntil),
  );
  final today = await ref.watch(todayProvider.future);
  return rustNudge(rusts.values.toList(), snoozed, today);
});
