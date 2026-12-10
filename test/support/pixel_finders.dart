import 'package:flutter_test/flutter_test.dart';
import 'package:mesk/ui/pixel/pixel_glyphs.dart';
import 'package:mesk/ui/pixel/pixel_icon.dart';

/// Finds the [PixelIcon]s showing [glyph], the pixel stand-in for
/// `find.byIcon`.
Finder findGlyph(PixelGlyph glyph) =>
    find.byWidgetPredicate((w) => w is PixelIcon && w.glyph == glyph);
