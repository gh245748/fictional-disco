import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../domain/format.dart';
import '../../domain/level_curve.dart';
import '../../ui/theme.dart';
import '../../ui/pixel/pixel_border.dart';

/// "Seviye yolu" (§5.5): Sv. 1-99 with the total hours each needs, reached
/// ones bright with their date, future ones faint. From level 99 on, the
/// three hidden tiers follow as hours; before that they are not mentioned at
/// all (§5.3, Ruling R16).
class LevelPathScreen extends ConsumerWidget {
  const LevelPathScreen({super.key, required this.skillId});

  final String skillId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(skillViewProvider(skillId)).value;
    final clock = ref.watch(clockProvider);
    final levelDates = {
      for (final r in ref.watch(levelReachedProvider).value ?? const [])
        if (r.skillId == skillId) r.level: r.at,
    };
    final tierDates = {
      for (final r in ref.watch(tierReachedProvider).value ?? const [])
        if (r.skillId == skillId) r.tier: r.at,
    };
    String date(DateTime utc) =>
        formatDate(utc.add(Duration(minutes: clock.offsetMinutesAt(utc))));

    final rows = <Widget>[
      if (view != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            '${view.skill.name} · Sv. ${view.level}',
            style: MeskType.caption,
          ),
        ),
    ];
    for (var level = 1; level <= maxLevel; level++) {
      final at = levelDates[level];
      rows.add(
        _LevelRow(
          name: 'Sv. $level',
          hours: levelHoursLabel(level),
          date: at == null ? null : date(at),
          current: view?.tier == null && view?.level == level,
          milestone: milestoneLevels.contains(level),
        ),
      );
    }
    final showTiers = (view?.level ?? 1) >= maxLevel;
    for (final t in showTiers ? HiddenTier.values : const <HiddenTier>[]) {
      final at = tierDates[t];
      rows.add(
        _LevelRow(
          name: hiddenTierLabel(t),
          date: at == null ? null : date(at),
          current: view?.tier == t,
          milestone: true,
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Seviye yolu', style: MeskType.sectionTitle),
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
          children: rows,
        ),
      ),
    );
  }
}

class _LevelRow extends StatelessWidget {
  const _LevelRow({
    required this.name,
    this.hours,
    required this.date,
    required this.current,
    required this.milestone,
  });

  final String name;

  /// Total hours the level needs; null for a hidden tier, whose name is
  /// already its hours.
  final String? hours;

  /// Local date the level was first reached; null while it is ahead.
  final String? date;
  final bool current;
  final bool milestone;

  @override
  Widget build(BuildContext context) {
    final reached = date != null;
    final color = reached ? MeskColors.text : MeskColors.faint;
    return Container(
      constraints: const BoxConstraints(minHeight: 40),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: ShapeDecoration(
        color: current ? MeskColors.surfaceRaised : null,
        shape: PixelBorder(
          color: current ? MeskColors.accent : Colors.transparent,
        ),
      ),
      child: Row(
        spacing: 12,
        children: [
          Expanded(
            child: Text(
              name,
              style: MeskType.levelNumber.copyWith(
                fontSize: 17,
                color: milestone && reached ? MeskColors.accent : color,
              ),
            ),
          ),
          if (hours case final h?)
            Text(h, style: MeskType.body14.copyWith(color: color)),
          if (date case final d?) Text(d, style: MeskType.caption),
        ],
      ),
    );
  }
}
