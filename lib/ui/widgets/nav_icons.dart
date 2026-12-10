import 'package:material_ui/material_ui.dart';

import '../pixel/pixel_glyphs.dart';
import '../pixel/pixel_icon.dart';

/// The tab glyphs (sun, star, hourglass, calculator, pouch) as 9x9 pixel
/// bitmaps, plus the character shield that Bugün's chip uses.
enum NavGlyph { bugun, yetenekler, odak, hesapla, kese, karakter }

class NavIcon extends StatelessWidget {
  const NavIcon(this.glyph, {super.key, required this.color, this.size = 22});

  final NavGlyph glyph;
  final Color color;
  final double size;

  PixelGlyph get _glyph => switch (glyph) {
    NavGlyph.bugun => PixelGlyph.bugun,
    NavGlyph.yetenekler => PixelGlyph.yetenekler,
    NavGlyph.odak => PixelGlyph.odak,
    NavGlyph.hesapla => PixelGlyph.hesapla,
    NavGlyph.kese => PixelGlyph.kese,
    NavGlyph.karakter => PixelGlyph.karakter,
  };

  @override
  Widget build(BuildContext context) =>
      PixelIcon(_glyph, size: size, color: color);
}
