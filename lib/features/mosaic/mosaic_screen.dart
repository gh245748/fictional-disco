import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../domain/format.dart';
import '../../domain/mosaic.dart';
import '../../domain/stats.dart';
import '../../ui/theme.dart';
import '../../ui/widgets/buttons.dart';
import '../../ui/widgets/section_header.dart';
import 'mosaic_painter.dart';
import 'mosaic_providers.dart';
import '../../ui/pixel/pixel_glyphs.dart';

/// The (at most) three stats with the most tiles on [panel] and their share,
/// largest first; ties keep the stat order.
List<(Stat, double)> topStats(MosaicPanel panel) {
  final counts = <Stat, int>{};
  for (final t in panel.tiles) {
    counts[t.stat] = (counts[t.stat] ?? 0) + 1;
  }
  final stats = counts.keys.toList()
    ..sort((a, b) {
      final byCount = counts[b]!.compareTo(counts[a]!);
      return byCount != 0 ? byCount : a.index.compareTo(b.index);
    });
  return [for (final s in stats.take(3)) (s, counts[s]! / panel.tiles.length)];
}

/// "Zihin %40 · Yaratıcılık %35 · Beden %25".
String topStatsLine(MosaicPanel panel) => [
  for (final (s, share) in topStats(panel))
    '${s.label} ${formatPercent(share)}',
].join(' · ');

/// "1 Şubat – 8 Nisan 2026"; the year is written once when both dates share
/// it, and one date is enough when they fall on the same day.
String panelDateRange(DateTime firstLocal, DateTime lastLocal) {
  if (DateUtils.isSameDay(firstLocal, lastLocal)) return formatDate(lastLocal);
  final first = firstLocal.year == lastLocal.year
      ? formatDayMonth(firstLocal)
      : formatDate(firstLocal);
  return '$first – ${formatDate(lastLocal)}';
}

/// `/mozaik`: the panel being filled, large, what it is made of, and the
/// finished panels.
class MosaicScreen extends ConsumerWidget {
  const MosaicScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final panels = ref.watch(mosaicProvider).value;
    return Scaffold(
      appBar: AppBar(title: const Text('Mozaik', style: MeskType.sectionTitle)),
      body: panels == null
          ? const SizedBox.shrink()
          : SafeArea(
              top: false,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                children: [
                  _CurrentPanel(panels.last),
                  const SizedBox(height: 28),
                  _Gallery([
                    for (final p in panels.reversed)
                      if (p.complete) p,
                  ]),
                ],
              ),
            ),
    );
  }
}

class _CurrentPanel extends StatelessWidget {
  const _CurrentPanel(this.panel);

  final MosaicPanel panel;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 290),
          child: MosaicPanelView(panel: panel),
        ),
      ),
      const SizedBox(height: 18),
      Text(
        'Pano ${panel.index + 1}',
        textAlign: TextAlign.center,
        style: MeskType.sectionTitle,
      ),
      const SizedBox(height: 4),
      Text(
        '${panel.tiles.length}/$panelTiles karo · '
        '${patternFor(panel.index).name} deseni',
        textAlign: TextAlign.center,
        style: MeskType.caption,
      ),
      const SizedBox(height: 18),
      if (panel.tiles.isEmpty)
        Text(
          'Her 25 dakikalık çalışma bu panoya bir karo ekler; '
          '120 karo bir pano eder.',
          textAlign: TextAlign.center,
          style: MeskType.body14.copyWith(
            fontWeight: FontWeight.w400,
            color: MeskColors.muted,
            height: 1.45,
          ),
        )
      else ...[
        const Center(child: MeskLabel('Bu panoda en çok')),
        const SizedBox(height: 8),
        Semantics(
          container: true,
          label: 'Bu panoda en çok: ${topStatsLine(panel)}',
          child: ExcludeSemantics(child: _StatShares(panel)),
        ),
      ],
    ],
  );
}

/// The top stats, each after a swatch of its tile color. The swatches part
/// them instead of the "·" of [topStatsLine], so a wrapped line never ends
/// in a dangling separator.
class _StatShares extends StatelessWidget {
  const _StatShares(this.panel);

  final MosaicPanel panel;

  @override
  Widget build(BuildContext context) {
    final shares = topStats(panel);
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 16,
      runSpacing: 6,
      children: [
        for (final (stat, share) in shares)
          Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 6,
            children: [
              SizedBox.square(
                dimension: 10,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: MeskColors.statTile(stat),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Text(
                '${stat.label} ${formatPercent(share)}',
                style: MeskType.body14,
              ),
            ],
          ),
      ],
    );
  }
}

class _Gallery extends ConsumerWidget {
  const _Gallery(this.finished);

  /// Finished panels, newest first.
  final List<MosaicPanel> finished;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 12,
    children: [
      const SectionHeader(title: 'Tamamlanan panolar'),
      if (finished.isEmpty)
        Column(
          spacing: 12,
          children: [
            const Text(
              'Biten panolar burada durur. Bir pano 50 saatlik emek.',
              textAlign: TextAlign.center,
              style: MeskType.caption,
            ),
            MeskSecondaryButton(
              label: 'Odaklan',
              icon: PixelGlyph.playArrowRounded,
              onPressed: () => context.go('/odak'),
            ),
          ],
        )
      else
        LayoutBuilder(
          builder: (context, constraints) {
            const columns = 4, spacing = 12.0;
            final width =
                (constraints.maxWidth - spacing * (columns - 1)) / columns;
            return Wrap(
              key: const ValueKey('mosaic-gallery'),
              spacing: spacing,
              runSpacing: 14,
              children: [
                for (final p in finished)
                  SizedBox(
                    width: width,
                    child: _Thumbnail(
                      p,
                      onTap: () => _showPanel(context, ref, p),
                    ),
                  ),
              ],
            );
          },
        ),
    ],
  );

  void _showPanel(BuildContext context, WidgetRef ref, MosaicPanel panel) {
    final clock = ref.read(clockProvider);
    DateTime local(DateTime utc) =>
        utc.add(Duration(minutes: clock.offsetMinutesAt(utc)));
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: MeskColors.surface,
      builder: (_) => _PanelSheet(
        panel: panel,
        dates: panelDateRange(
          local(panel.tiles.first.at),
          local(panel.tiles.last.at),
        ),
      ),
    );
  }
}

class _Thumbnail extends StatelessWidget {
  const _Thumbnail(this.panel, {required this.onTap});

  final MosaicPanel panel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    key: ValueKey('mosaic-panel-${panel.index}'),
    onTap: onTap,
    borderRadius: BorderRadius.circular(8),
    child: Column(
      spacing: 6,
      children: [
        MosaicPanelView(panel: panel),
        Text(
          'Pano ${panel.index + 1}',
          style: MeskType.caption,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    ),
  );
}

/// A finished panel, large, with when it was laid and what it holds.
class _PanelSheet extends StatelessWidget {
  const _PanelSheet({required this.panel, required this.dates});

  final MosaicPanel panel;
  final String dates;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(24, 24, 24, 28),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            'Pano ${panel.index + 1}',
            textAlign: TextAlign.center,
            style: MeskType.sectionTitle,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '${patternFor(panel.index).name} deseni',
          textAlign: TextAlign.center,
          style: MeskType.caption,
        ),
        const SizedBox(height: 16),
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 230),
            child: MosaicPanelView(panel: panel),
          ),
        ),
        const SizedBox(height: 16),
        Text(dates, textAlign: TextAlign.center, style: MeskType.body14),
        const SizedBox(height: 2),
        Text(
          '50 saat',
          textAlign: TextAlign.center,
          style: MeskType.titleItalic.copyWith(
            color: MeskColors.accent,
            fontSize: 20,
          ),
        ),
      ],
    ),
  );
}
