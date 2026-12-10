import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/views.dart';
import '../../domain/format.dart';
import '../../domain/projection.dart';
import '../../ui/theme.dart';
import 'backward_section.dart';
import 'forward_section.dart';
import 'trial_section.dart';
import '../../ui/pixel/pixel_glyphs.dart';
import '../../ui/pixel/pixel_icon.dart';

enum _Mode {
  forward('Ne zaman varırım'),
  backward('Ne kadar gerekir'),
  trial('Yeni bir şey');

  const _Mode(this.title);

  final String title;
}

/// The skill to start with: the most recently worked one, else the first by
/// name.
SkillView? _mostRecent(List<SkillView> choices) {
  SkillView? best;
  for (final v in choices) {
    final at = v.lastEntryAt;
    if (at == null) continue;
    if (best == null || at.isAfter(best.lastEntryAt!)) best = v;
  }
  return best ?? choices.firstOrNull;
}

/// The Hesapla tab: what-if calculations. Where a skill gets to at a chosen
/// pace, what a target by a date takes, and how a new skill would grow.
class HesaplaScreen extends ConsumerStatefulWidget {
  const HesaplaScreen({super.key, this.skillId});

  /// The skill to preselect, from the `skill` query parameter.
  final String? skillId;

  @override
  ConsumerState<HesaplaScreen> createState() => _HesaplaScreenState();
}

class _HesaplaScreenState extends ConsumerState<HesaplaScreen> {
  _Mode _mode = _Mode.forward;

  /// The skill picked here or by a link; null starts with the most recent,
  /// which is then kept.
  String? _skillId;

  @override
  void initState() {
    super.initState();
    _skillId = widget.skillId;
  }

  @override
  void didUpdateWidget(HesaplaScreen old) {
    super.didUpdateWidget(old);
    final requested = widget.skillId;
    if (requested != null && requested != old.skillId) _skillId = requested;
  }

  Future<void> _pickSkill(List<SkillView> choices, String selected) async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: MeskColors.surface,
      builder: (context) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.symmetric(vertical: 12),
        children: [
          for (final v in choices)
            ListTile(
              minTileHeight: 48,
              title: Text(v.skill.name, style: MeskType.body15),
              subtitle: Text('Sv. ${v.level}', style: MeskType.caption),
              trailing: v.skill.id == selected
                  ? const PixelIcon(PixelGlyph.check, color: MeskColors.accent)
                  : null,
              onTap: () => Navigator.pop(context, v.skill.id),
            ),
        ],
      ),
    );
    if (picked != null && mounted) setState(() => _skillId = picked);
  }

  @override
  Widget build(BuildContext context) {
    final views = ref.watch(skillViewsProvider).value;
    final entries = ref.watch(entriesProvider).value;
    final settings = ref.watch(settingsProvider).value;
    final today = ref.watch(todayProvider).value;
    if (views == null || entries == null || settings == null || today == null) {
      return const Scaffold();
    }
    final choices = [
      for (final v in views)
        if (!v.skill.archived) v,
    ]..sort((a, b) => trCompare(a.skill.name, b.skill.name));
    final selected =
        choices.where((v) => v.skill.id == _skillId).firstOrNull ??
        _mostRecent(choices);
    // Pin the skill once resolved, so newer work on another skill does not
    // switch it (and reset the inputs) under the user. It is what this build
    // shows, so no rebuild is needed.
    if (selected != null) _skillId = selected.skill.id;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        // Not a lazy list: a section scrolled far out of view would be
        // dropped with its inputs.
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Hesapla', style: MeskType.screenTitle),
              const SizedBox(height: 16),
              _ModeSwitch(
                mode: _mode,
                onChanged: (m) => setState(() => _mode = m),
              ),
              const SizedBox(height: 20),
              if (_mode != _Mode.trial)
                if (selected == null)
                  const Text(
                    'Henüz yeteneğin yok. "Yeni bir şey" ile bir yeteneği '
                    'önceden deneyebilirsin.',
                    style: MeskType.caption,
                  )
                else ...[
                  _SkillSelector(
                    view: selected,
                    onTap: () => _pickSkill(choices, selected.skill.id),
                  ),
                  const SizedBox(height: 20),
                ],
              if (selected != null) ...[
                _section(
                  _Mode.forward,
                  ForwardSection(
                    key: ValueKey('forward-${selected.skill.id}'),
                    view: selected,
                    starting: startingPace(
                      selected.skill.id,
                      entries,
                      today,
                      settings.dayStartHour,
                    ),
                    today: today,
                  ),
                ),
                _section(
                  _Mode.backward,
                  BackwardSection(
                    key: ValueKey('backward-${selected.skill.id}'),
                    view: selected,
                    today: today,
                  ),
                ),
              ],
              _section(_Mode.trial, TrialSection(today: today)),
            ],
          ),
        ),
      ),
    );
  }

  /// Keeps every section's inputs while another one is shown. The key keeps
  /// the section's state when the rows above it come and go.
  Widget _section(_Mode mode, Widget child) => Visibility(
    key: ValueKey(mode),
    visible: _mode == mode,
    maintainState: true,
    child: child,
  );
}

/// The picked skill, its level and total; tapping opens the skill list.
class _SkillSelector extends StatelessWidget {
  const _SkillSelector({required this.view, required this.onTap});

  final SkillView view;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Yetenek',
    value: view.skill.name,
    excludeSemantics: true,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 2,
                children: [
                  Text(view.skill.name, style: MeskType.sectionTitle),
                  Text(
                    'Şu an Sv. ${view.level} · '
                    '${formatHours(view.totals.xpSeconds)}',
                    style: MeskType.caption,
                  ),
                ],
              ),
            ),
            const PixelIcon(PixelGlyph.expandMore, color: MeskColors.muted),
          ],
        ),
      ),
    ),
  );
}

/// The three calculators as a segmented control; each segment is at least
/// 44 px tall and its label may take two lines.
class _ModeSwitch extends StatelessWidget {
  const _ModeSwitch({required this.mode, required this.onChanged});

  final _Mode mode;
  final ValueChanged<_Mode> onChanged;

  Widget _segment(_Mode m) {
    final on = m == mode;
    return Expanded(
      child: Semantics(
        button: true,
        selected: on,
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => onChanged(m),
          child: Container(
            constraints: const BoxConstraints(minHeight: 44),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            decoration: BoxDecoration(
              color: on ? MeskColors.chipSelected : null,
              borderRadius: BorderRadius.circular(8),
              border: on ? Border.all(color: MeskColors.accent) : null,
            ),
            child: Text(
              m.title,
              maxLines: 2,
              textAlign: TextAlign.center,
              style: MeskType.body14.copyWith(
                fontSize: 13,
                height: 1.25,
                color: on ? MeskColors.accent : MeskColors.muted,
                fontWeight: on ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: MeskColors.surface,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: MeskColors.surfaceBorder),
    ),
    child: Padding(
      padding: const EdgeInsets.all(2),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 2,
          children: [for (final m in _Mode.values) _segment(m)],
        ),
      ),
    ),
  );
}
