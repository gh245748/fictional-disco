import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mesk/domain/mosaic.dart';
import 'package:mesk/domain/stats.dart';
import 'package:mesk/features/certificates/certificate_view.dart';
import 'package:mesk/features/mosaic/mosaic_painter.dart';
import 'package:mesk/ui/pixel/pixel_canvas.dart';
import 'package:mesk/ui/theme.dart';
import 'package:mesk/ui/widgets/progress_ring.dart';

/// A canvas that only remembers what was filled, as rects by colour.
class _Recorder implements Canvas {
  final List<(Rect, Color)> fills = [];

  @override
  void drawPath(Path path, Paint paint) =>
      fills.add((path.getBounds(), paint.color));

  @override
  void drawRect(Rect rect, Paint paint) => fills.add((rect, paint.color));

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

bool _whole(double v) => v == v.roundToDouble();

void _expectWholePixels(_Recorder r) {
  for (final (rect, _) in r.fills) {
    expect(
      [rect.left, rect.top, rect.right, rect.bottom].every(_whole),
      isTrue,
      reason: '$rect',
    );
  }
}

void main() {
  group('PixelCanvas.fit', () {
    test('snaps the cell down to whole pixels and centres the grid', () {
      final f = PixelCanvas.fit(const Size(34, 34), 10, 10);
      expect(f.cell, 3);
      expect(f.origin, const Offset(2, 2));
    });

    test('keeps at least one pixel per cell', () {
      final f = PixelCanvas.fit(const Size(5, 5), 10, 10);
      expect(f.cell, 1);
    });

    test('centres on whole pixels when the slack is odd', () {
      final f = PixelCanvas.fit(const Size(131, 157), 60, 72);
      expect(f.cell, 2);
      expect(f.origin, const Offset(5, 6));
    });
  });

  testWidgets('the certificate seal draws whole-pixel cells, centred', (
    t,
  ) async {
    await t.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: Center(child: CertificateSeal(mark: '25', size: 34)),
      ),
    );
    final paint = t.widget<CustomPaint>(
      find.descendant(
        of: find.byType(CertificateSeal),
        matching: find.byType(CustomPaint),
      ),
    );
    final r = _Recorder();
    paint.painter!.paint(r, const Size(34, 34));
    _expectWholePixels(r);
    // 10 cells of 3 px, not of 3.4 px, with 2 px left on each side.
    final ink = r.fills
        .firstWhere((f) => f.$2.toARGB32() == MeskColors.ink.toARGB32())
        .$1;
    expect(ink, const Rect.fromLTWH(2, 2, 30, 30));
  });

  test('a mosaic panel draws whole-pixel cells, centred', () {
    final panel = MosaicPanel(
      index: 0,
      tiles: [
        for (var i = 0; i < 40; i++)
          MosaicTile(stat: Stat.values[i % 5], at: DateTime.utc(2026)),
      ],
    );
    final r = _Recorder();
    MosaicPainter(panel: panel).paint(r, const Size(130, 156));
    _expectWholePixels(r);
    // The grout: 60 x 72 cells of 2 px, centred in 130 x 156.
    expect(r.fills.first.$1, const Rect.fromLTWH(5, 6, 120, 144));
  });

  test('a progress ring centres its cells on whole pixels', () {
    final r = _Recorder();
    const RingPainter(
      value: 0.5,
      color: MeskColors.xp,
      trackColor: MeskColors.track,
      strokeWidth: 3,
      size: 100,
    ).paint(r, const Size(100, 100));
    _expectWholePixels(r);
  });
}
