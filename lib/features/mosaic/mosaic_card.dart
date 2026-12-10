import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/mosaic.dart';
import '../../ui/theme.dart';
import '../../ui/widgets/mesk_card.dart';
import 'mosaic_painter.dart';
import '../../ui/pixel/pixel_glyphs.dart';
import '../../ui/pixel/pixel_icon.dart';

/// "Pano 3 · 47/120 karo".
String panelProgressText(MosaicPanel panel) =>
    'Pano ${panel.index + 1} · ${panel.tiles.length}/$panelTiles karo';

/// Today's mosaic row: the panel being filled, small, and how far it is.
/// Opens `/mozaik`.
class MosaicCard extends StatelessWidget {
  const MosaicCard({super.key, required this.panel});

  /// The panel being filled.
  final MosaicPanel panel;

  @override
  Widget build(BuildContext context) => MeskCard(
    padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
    onTap: () => context.push('/mozaik'),
    child: Row(
      spacing: 14,
      children: [
        SizedBox(height: 64, child: MosaicPanelView(panel: panel)),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 4,
            children: [
              const MeskLabel('Çini mozaiği'),
              Text(panelProgressText(panel), style: MeskType.body15),
              Text(
                panel.tiles.isEmpty && panel.index == 0
                    ? 'Her 25 dakika bir karo'
                    : '${panelTiles - panel.tiles.length} karo kaldı',
                style: MeskType.caption,
              ),
            ],
          ),
        ),
        const PixelIcon(
          PixelGlyph.chevronRight,
          size: 20,
          color: MeskColors.muted,
        ),
      ],
    ),
  );
}
