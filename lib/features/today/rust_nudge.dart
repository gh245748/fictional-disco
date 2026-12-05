import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../data/kv_repo.dart';
import '../../domain/rust.dart';
import '../../ui/theme.dart';
import '../../ui/widgets/mesk_card.dart';
import '../rust/rust_providers.dart';
import '../rust/rust_ring.dart';

/// Today's quiet note on the skill resting longest; never blaming. Hidden
/// when nothing rests or every rested skill is snoozed.
class RustNudge extends ConsumerWidget {
  const RustNudge({super.key});

  Future<void> _snooze(WidgetRef ref, SkillRust rust) async {
    final today = await ref.read(todayProvider.future);
    final kv = KvRepo(ref.read(dbProvider));
    final s = await kv.settings();
    await kv.saveSettings(
      s.copyWith(
        rustSnoozedUntil: {
          ...s.rustSnoozedUntil,
          rust.skillId: today.addDays(7),
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rust = ref.watch(rustNudgeProvider).value;
    final skills = ref.watch(skillsProvider).value;
    if (rust == null || skills == null) return const SizedBox.shrink();
    final name = [
      for (final s in skills)
        if (s.id == rust.skillId) s.name,
    ].firstOrNull;
    if (name == null) return const SizedBox.shrink();
    return MeskCard(
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 2,
        children: [
          Row(
            spacing: 10,
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: rustRingColor(rust.shade),
                    width: 2,
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  '$name ${restingText(rust.daysResting)}',
                  style: MeskType.body15,
                ),
              ),
            ],
          ),
          Wrap(
            alignment: WrapAlignment.end,
            children: [
              TextButton(
                onPressed: () => _snooze(ref, rust),
                style: TextButton.styleFrom(
                  minimumSize: const Size(44, 44),
                  foregroundColor: MeskColors.muted,
                ),
                child: const Text('Şimdilik değil'),
              ),
              TextButton(
                onPressed: () => context.go('/odak?skill=${rust.skillId}'),
                style: TextButton.styleFrom(
                  minimumSize: const Size(44, 44),
                  foregroundColor: MeskColors.accent,
                ),
                child: const Text('Odaklan'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
