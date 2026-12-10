import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mesk/ui/pixel/pixel_glyphs.dart';
import 'package:mesk/ui/pixel/pixel_icon.dart';

Widget _wrap(Widget child) => MaterialApp(
  home: Scaffold(body: Center(child: child)),
);

void main() {
  testWidgets('PixelIcon is size x size and exposes its label', (t) async {
    final handle = t.ensureSemantics();
    await t.pumpWidget(
      _wrap(const PixelIcon(PixelGlyph.add, semanticLabel: 'Ekle')),
    );
    expect(t.getSize(find.byType(PixelIcon)), const Size(24, 24));
    expect(find.bySemanticsLabel('Ekle'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('PixelIcon without a label has no semantics', (t) async {
    final handle = t.ensureSemantics();
    await t.pumpWidget(_wrap(const PixelIcon(PixelGlyph.add)));
    expect(t.getSemantics(find.byType(PixelIcon)).label, isEmpty);
    handle.dispose();
  });

  testWidgets('PixelIcon takes its colour from the IconTheme', (t) async {
    await t.pumpWidget(
      _wrap(
        const IconTheme(
          data: IconThemeData(color: Color(0xFF123456)),
          child: PixelIcon(PixelGlyph.check),
        ),
      ),
    );
    final icon = t.widget<CustomPaint>(
      find.descendant(
        of: find.byType(PixelIcon),
        matching: find.byType(CustomPaint),
      ),
    );
    expect((icon.painter! as PixelIconPainter).color, const Color(0xFF123456));
  });

  test('cell size is floor(size / 9), at least 1', () {
    expect(PixelIcon.cellFor(24), 2);
    expect(PixelIcon.cellFor(27), 3);
    expect(PixelIcon.cellFor(8), 1);
  });
}
