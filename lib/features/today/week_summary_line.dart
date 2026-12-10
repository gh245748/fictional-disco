import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/format.dart';
import '../../ui/theme.dart';
import 'today_providers.dart';
import '../../ui/pixel/pixel_glyphs.dart';
import '../../ui/pixel/pixel_icon.dart';

/// "geçen haftadan %12 fazla" only when this week is ahead of last week up to
/// the same weekday (more than double reads "geçen haftanın iki katından
/// fazla"); otherwise the neutral "Geçen hafta bu güne kadar: 3 sa"; null
/// when last week had no work by this weekday.
String? weekChangeText(WeekSummary s) {
  final last = s.lastWeekSoFar;
  if (last <= 0) return null;
  if (s.thisWeek > 2 * last) return 'geçen haftanın iki katından fazla';
  final n = ((s.thisWeek - last) * 100 / last).round();
  if (n > 0) return 'geçen haftadan %$n fazla';
  // The whole duration stays on one line ("26\u00A0sa\u00A046\u00A0dk") so a
  // wrap happens before it, never inside it.
  final span = formatDuration(last).replaceAll(' ', '\u00A0');
  return 'Geçen hafta bu güne kadar: $span';
}

/// The "Bu hafta" summary under the week card: tracked time this week, the
/// change against the same span of last week, and the total level. Opens
/// Karakter.
class WeekSummaryLine extends StatelessWidget {
  const WeekSummaryLine({super.key, required this.summary});

  final WeekSummary summary;

  @override
  Widget build(BuildContext context) {
    final change = weekChangeText(summary);
    return InkWell(
      onTap: () => context.push('/karakter'),
      borderRadius: BorderRadius.circular(12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 0, 4),
          child: Row(
            spacing: 12,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 1,
                  children: [
                    Text.rich(
                      TextSpan(
                        style: MeskType.caption,
                        children: [
                          const TextSpan(text: 'Bu hafta '),
                          TextSpan(
                            text: formatDuration(summary.thisWeek),
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              color: MeskColors.text,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (change != null) Text(change, style: MeskType.caption),
                  ],
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 2,
                children: [
                  Text(
                    'Toplam Sv. ${summary.totalLevel}',
                    style: MeskType.caption.copyWith(
                      fontWeight: FontWeight.w600,
                      color: MeskColors.accent,
                    ),
                  ),
                  const PixelIcon(
                    PixelGlyph.chevronRight,
                    size: 18,
                    color: MeskColors.accent,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
