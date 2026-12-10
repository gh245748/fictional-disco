import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/format.dart';
import '../../ui/theme.dart';
import '../../ui/widgets/buttons.dart';
import '../../ui/widgets/mesk_card.dart';
import '../../ui/pixel/pixel_glyphs.dart';

/// Today's focus time and the "Odaklan" shortcut to the focus tab, which
/// preselects the last used skill. Secondary to the week card's button.
class FocusCard extends StatelessWidget {
  const FocusCard({
    super.key,
    required this.seconds,
    required this.pomodoros,
    this.lastSkillName,
  });

  final int seconds;
  final int pomodoros;
  final String? lastSkillName;

  @override
  Widget build(BuildContext context) => MeskCard(
    padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
    child: Row(
      spacing: 12,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 3,
            children: [
              Text(
                'Bugün ${formatDuration(seconds)} odak',
                style: MeskType.body15,
              ),
              Text(
                '$pomodoros pomodoro'
                '${lastSkillName == null ? '' : ' · son: $lastSkillName'}',
                style: MeskType.caption,
              ),
            ],
          ),
        ),
        MeskSecondaryButton(
          key: const ValueKey('today-focus'),
          label: 'Odaklan',
          icon: PixelGlyph.playArrowRounded,
          onPressed: () => context.go('/odak'),
        ),
      ],
    ),
  );
}
