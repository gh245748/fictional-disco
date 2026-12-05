import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/views.dart';
import '../../domain/certificates.dart';
import '../../domain/day.dart';
import '../../domain/format.dart';
import '../../domain/level_curve.dart';
import '../../domain/models.dart';
import '../../domain/projection.dart';
import '../../domain/titles.dart';
import '../../ui/theme.dart';
import '../../ui/widgets/buttons.dart';
import '../../ui/widgets/mesk_card.dart';
import '../celebrations/celebration_host.dart';
import '../goals/goals_controller.dart';

/// How far ahead the date starts.
const _defaultDays = 90;

/// "Ne kadar gerekir": what it takes to reach a level or an hour count by a
/// date, and saving that as the skill's goal.
class BackwardSection extends ConsumerStatefulWidget {
  const BackwardSection({super.key, required this.view, required this.today});

  final SkillView view;
  final LocalDay today;

  @override
  ConsumerState<BackwardSection> createState() => _BackwardSectionState();
}

class _BackwardSectionState extends ConsumerState<BackwardSection> {
  bool _byLevel = true;

  /// The next certificate's level, or 99 once they are all earned.
  late int _level = [for (final c in CertificateKind.values) c.level]
      .firstWhere((l) => l > widget.view.level, orElse: () => maxLevel);
  late final _hours = TextEditingController(
    text: '${(thresholdSeconds(_level) / 3600).ceil()}',
  );
  late LocalDay _date = widget.today.addDays(_defaultDays);

  /// The active goal's study days a week (none set means every day), else 5.
  late int _days = switch (widget.view.activeGoal?.planWeekdays) {
    null => 5,
    final days when days.isEmpty => 7,
    final days => days.length,
  };
  bool _busy = false;

  @override
  void dispose() {
    _hours.dispose();
    super.dispose();
  }

  /// The target in XP seconds; null when no hours are entered.
  int? get _targetSeconds {
    if (_byLevel) return thresholdSeconds(_level);
    final h = int.tryParse(_hours.text.trim());
    return h != null && h > 0 ? h * 3600 : null;
  }

  void _setLevel(int level) =>
      setState(() => _level = level.clamp(2, maxLevel));

  Future<void> _pickDate() async {
    final first = widget.today.addDays(1);
    final current = _date.compareTo(first) < 0 ? first : _date;
    final picked = await showDatePicker(
      context: context,
      initialDate: current.toDateTime(),
      firstDate: first.toDateTime(),
      lastDate: DateTime(widget.today.year + 30),
    );
    if (picked != null && mounted) {
      setState(() => _date = LocalDay(picked.year, picked.month, picked.day));
    }
  }

  Future<void> _save(int targetSeconds) async {
    if (_busy) return;
    setState(() => _busy = true);
    final active = widget.view.activeGoal;
    // An updated goal keeps its study days while their count is unchanged
    // (none set counts as every day).
    final kept = active?.planWeekdays;
    final weekdays = kept != null && (kept.isEmpty ? 7 : kept.length) == _days
        ? kept
        : planWeekdaysFor(_days);
    final goal = active == null
        ? Goal(
            id: newId(),
            skillId: widget.view.skill.id,
            targetSeconds: targetSeconds,
            deadline: _date,
            createdAt: ref.read(clockProvider).nowUtc(),
            planWeekdays: weekdays,
          )
        : active.copyWith(
            targetSeconds: targetSeconds,
            deadline: _date,
            planWeekdays: weekdays,
          );
    try {
      await runAndCelebrate(
        ref,
        () => ref.read(goalsControllerProvider).save(goal),
      );
      if (mounted) await context.push('/plan/${goal.id}');
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Kaydedilemedi, tekrar dene.')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final target = _targetSeconds;
    final need = target == null
        ? null
        : backwardNeed(
            currentXp: widget.view.totals.xpSeconds,
            targetXp: target,
            today: widget.today,
            date: _date,
            daysPerWeek: _days,
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const MeskLabel('Hedef'),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            for (final (byLevel, label, key) in const [
              (true, 'Seviye', 'target-level'),
              (false, 'Saat', 'target-hours'),
            ])
              ChoiceChip(
                key: ValueKey(key),
                label: Text(label),
                selected: _byLevel == byLevel,
                side: _byLevel == byLevel ? meskSelectedChipSide : null,
                onSelected: (_) => setState(() => _byLevel = byLevel),
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (_byLevel) _levelPicker() else _hoursField(),
        const SizedBox(height: 20),
        const MeskLabel('Tarih'),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: MeskSecondaryButton(
            key: const ValueKey('need-date'),
            label: formatDate(_date.toDateTime()),
            icon: Icons.event,
            onPressed: _pickDate,
          ),
        ),
        const SizedBox(height: 20),
        const MeskLabel('Haftada kaç gün'),
        const SizedBox(height: 8),
        _DaysPicker(days: _days, onChanged: (d) => setState(() => _days = d)),
        if (need != null && target != null) ...[
          const SizedBox(height: 20),
          MeskCard(child: Text(_needLine(need), style: MeskType.body15)),
          if (!need.alreadyReached) ...[
            const SizedBox(height: 16),
            MeskPrimaryButton(
              label: widget.view.activeGoal == null
                  ? 'Hedef olarak kaydet'
                  : 'Hedefi güncelle',
              onPressed: _busy ? null : () => _save(target),
            ),
          ],
        ],
      ],
    );
  }

  static String _needLine(Need need) {
    if (need.alreadyReached) return 'Bu hedefe zaten ulaştın.';
    if (need.hard) {
      return 'Bu tarihe yetişmek zor; tarihi ileri almayı düşünebilirsin.';
    }
    return 'Günde ${formatDuration(need.dailySeconds)}, '
        'haftada ${need.daysPerWeek} gün — '
        'haftalık ${formatDuration(need.weeklySeconds)}';
  }

  Widget _levelPicker() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        spacing: 12,
        children: [
          Expanded(
            child: Text(
              'Sv. $_level · ${titleForLevel(_level)}',
              style: MeskType.body15,
            ),
          ),
          Text(formatHours(thresholdSeconds(_level)), style: MeskType.caption),
        ],
      ),
      Row(
        children: [
          IconButton(
            key: const ValueKey('level-minus'),
            tooltip: 'Bir seviye azalt',
            icon: const Icon(Icons.remove),
            color: MeskColors.accent,
            onPressed: _level > 2 ? () => _setLevel(_level - 1) : null,
          ),
          Expanded(
            child: SliderTheme(
              data: meskSliderTheme,
              child: Slider(
                key: const ValueKey('level-slider'),
                value: _level.toDouble(),
                min: 2,
                max: maxLevel.toDouble(),
                divisions: maxLevel - 2,
                semanticFormatterCallback: (v) => 'Seviye ${v.round()}',
                onChanged: (v) => _setLevel(v.round()),
              ),
            ),
          ),
          IconButton(
            key: const ValueKey('level-plus'),
            tooltip: 'Bir seviye artır',
            icon: const Icon(Icons.add),
            color: MeskColors.accent,
            onPressed: _level < maxLevel ? () => _setLevel(_level + 1) : null,
          ),
        ],
      ),
    ],
  );

  Widget _hoursField() => TextField(
    key: const ValueKey('target-hours-field'),
    controller: _hours,
    keyboardType: TextInputType.number,
    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
    maxLength: 5,
    style: MeskType.body15,
    decoration: const InputDecoration(
      labelText: 'Hedef süre (saat)',
      counterText: '',
    ),
    onChanged: (_) => setState(() {}),
  );
}

/// Days a week, 1 to 7, as one row of round chips at least 44 px wide.
class _DaysPicker extends StatelessWidget {
  const _DaysPicker({required this.days, required this.onChanged});

  final int days;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Row(
    spacing: 6,
    children: [
      for (var d = 1; d <= 7; d++)
        Expanded(
          child: Semantics(
            button: true,
            selected: d == days,
            label: '$d gün',
            excludeSemantics: true,
            child: InkWell(
              key: ValueKey('need-days-$d'),
              customBorder: const StadiumBorder(),
              onTap: () => onChanged(d),
              child: Container(
                constraints: const BoxConstraints(minHeight: 44),
                alignment: Alignment.center,
                decoration: ShapeDecoration(
                  color: d == days
                      ? MeskColors.chipSelected
                      : MeskColors.surface,
                  shape: StadiumBorder(
                    side: d == days
                        ? meskSelectedChipSide
                        : const BorderSide(color: MeskColors.surfaceBorder),
                  ),
                ),
                child: Text(
                  '$d',
                  style: MeskType.body14.copyWith(
                    color: d == days ? MeskColors.accent : MeskColors.text,
                  ),
                ),
              ),
            ),
          ),
        ),
    ],
  );
}
