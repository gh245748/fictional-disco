import 'package:material_ui/material_ui.dart';

import '../../app/views.dart';
import '../../domain/day.dart';
import '../../domain/level_curve.dart';
import '../../domain/projection.dart';
import '../../ui/theme.dart';
import '../../ui/pixel/pixel_border.dart';
import '../../ui/widgets/mesk_card.dart';
import 'pace_sliders.dart';

/// "Ne zaman varırım": the milestones of [view] at a pace the user sets,
/// starting from [starting] (the skill's own pace, or the default when it
/// has none lately).
class ForwardSection extends StatefulWidget {
  const ForwardSection({
    super.key,
    required this.view,
    required this.starting,
    required this.today,
  });

  final SkillView view;
  final StartingPace starting;
  final LocalDay today;

  @override
  State<ForwardSection> createState() => _ForwardSectionState();
}

class _ForwardSectionState extends State<ForwardSection> {
  late Pace _pace = widget.starting;

  @override
  Widget build(BuildContext context) {
    final xp = widget.view.totals.xpSeconds;
    final today = widget.today;
    // Past Sv. 99 there is no yardstick left: no comparison at any pace
    // (paceComparison still calls an unchanged pace "şu anki tempon"). The
    // default pace is not the user's, so nothing is compared with it.
    final starting = widget.starting;
    final comparison = xp >= thresholdSeconds(maxLevel) || !starting.fromHistory
        ? null
        : paceComparison(
            currentXp: xp,
            chosen: _pace,
            current: starting,
            today: today,
          );
    final panels = panelsPerYear(_pace);
    final milestones = forwardMilestones(
      currentXp: xp,
      pace: _pace,
      today: today,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PaceSliders(pace: _pace, onChanged: (p) => setState(() => _pace = p)),
        if (!starting.fromHistory) ...[
          const SizedBox(height: 12),
          Text(
            'Son 28 günde kayıt yok; ${starting.minutesPerDay} dk × '
            '${starting.daysPerWeek} gün ile başladık.',
            style: MeskType.caption,
          ),
        ],
        if (comparison != null) ...[
          const SizedBox(height: 12),
          Text(
            comparison,
            style: MeskType.body14.copyWith(
              color: comparison.endsWith('erken')
                  ? MeskColors.accent
                  : MeskColors.text,
            ),
          ),
        ],
        if (panels >= 1) ...[
          const SizedBox(height: 4),
          Text('Bu tempoyla yılda +$panels pano', style: MeskType.caption),
        ],
        const SizedBox(height: 24),
        const MeskLabel('Duraklar'),
        const SizedBox(height: 8),
        MeskCard(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
          child: milestones.isEmpty
              ? const Text(
                  'Görünür bir durak kalmadı.',
                  style: MeskType.caption,
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < milestones.length; i++)
                      _MilestoneRow(
                        milestone: milestones[i],
                        today: today,
                        last: i == milestones.length - 1,
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

/// One stop on the timeline: a dot on the line, the milestone, its date and
/// the time left.
class _MilestoneRow extends StatelessWidget {
  const _MilestoneRow({
    required this.milestone,
    required this.today,
    required this.last,
  });

  final Milestone milestone;
  final LocalDay today;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final date = milestone.date;
    final major = milestone.kind != MilestoneKind.level;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 14,
            child: Column(
              children: [
                const SizedBox(height: 5),
                Container(
                  width: 12,
                  height: 12,
                  decoration: ShapeDecoration(
                    color: major ? MeskColors.accent : MeskColors.surface,
                    shape: const PixelBorder(
                      color: MeskColors.accent,
                      thickness: 2,
                    ),
                  ),
                ),
                if (!last)
                  const Expanded(
                    child: Padding(
                      padding: EdgeInsets.symmetric(vertical: 4),
                      child: VerticalDivider(
                        width: 1,
                        thickness: 1,
                        color: MeskColors.track,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: last ? 0 : 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 2,
                children: [
                  Text(
                    milestone.label,
                    style: major
                        ? MeskType.body15
                        : MeskType.body15.copyWith(fontWeight: FontWeight.w500),
                  ),
                  Text.rich(
                    date == null
                        ? const TextSpan(
                            text: '50 yıldan uzun',
                            style: MeskType.caption,
                          )
                        : TextSpan(
                            children: [
                              TextSpan(
                                text: formatMilestoneDate(date, today),
                                style: MeskType.body14.copyWith(
                                  color: MeskColors.accent,
                                ),
                              ),
                              TextSpan(
                                text:
                                    ' · ${formatTimeAway(milestone.daysAway)} sonra',
                                style: MeskType.caption,
                              ),
                            ],
                          ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
