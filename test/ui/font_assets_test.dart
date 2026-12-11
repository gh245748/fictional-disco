import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mesk/ui/theme.dart';

/// Code points of a format 4 or 12 subtable of the 'cmap' table.
Set<int> _cmapCodes(Uint8List bytes) {
  final d = ByteData.sublistView(bytes);
  final tables = d.getUint16(4);
  var cmapAt = -1;
  for (var i = 0; i < tables; i++) {
    final rec = 12 + 16 * i;
    if (String.fromCharCodes(bytes.sublist(rec, rec + 4)) == 'cmap') {
      cmapAt = d.getUint32(rec + 8);
    }
  }
  expect(cmapAt, isNonNegative, reason: 'no cmap table');
  final codes = <int>{};
  for (var i = 0; i < d.getUint16(cmapAt + 2); i++) {
    final at = cmapAt + d.getUint32(cmapAt + 4 + 8 * i + 4);
    switch (d.getUint16(at)) {
      case 4:
        final segs = d.getUint16(at + 6) ~/ 2;
        final ends = at + 14;
        final starts = ends + 2 * segs + 2;
        for (var s = 0; s < segs; s++) {
          final a = d.getUint16(starts + 2 * s);
          final b = d.getUint16(ends + 2 * s);
          if (a <= 0x2192 && 0x2192 <= b) codes.add(0x2192);
        }
      case 12:
        for (var g = 0; g < d.getUint32(at + 12); g++) {
          final a = d.getUint32(at + 16 + 12 * g);
          final b = d.getUint32(at + 20 + 12 * g);
          if (a <= 0x2192 && 0x2192 <= b) codes.add(0x2192);
        }
    }
  }
  return codes;
}

/// The ink of [char] in Pixelify at [weight], 64 px, white on black: for each
/// row of its ink box, which columns are lit.
Future<List<List<bool>>> _ink(
  WidgetTester t,
  String char,
  FontWeight weight,
) async {
  const key = ValueKey('glyph');
  await t.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        child: RepaintBoundary(
          key: key,
          child: ColoredBox(
            color: const Color(0xFF000000),
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Text(
                char,
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                  fontFamily: MeskType.pixel,
                  fontWeight: weight,
                  fontSize: 64,
                  height: 1,
                  color: const Color(0xFFFFFFFF),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  final boundary = t.renderObject<RenderRepaintBoundary>(find.byKey(key));
  final image = (await t.runAsync(() => boundary.toImage()))!;
  final bytes = (await t.runAsync(image.toByteData))!;
  bool lit(int x, int y) => bytes.getUint8((y * image.width + x) * 4) > 128;
  var (left, top, right, bottom) = (image.width, image.height, -1, -1);
  for (var y = 0; y < image.height; y++) {
    for (var x = 0; x < image.width; x++) {
      if (!lit(x, y)) continue;
      if (x < left) left = x;
      if (x > right) right = x;
      if (y < top) top = y;
      if (y > bottom) bottom = y;
    }
  }
  final rows = [
    for (var y = top; y <= bottom; y++)
      [for (var x = left; x <= right; x++) lit(x, y)],
  ];
  image.dispose();
  return rows;
}

/// Whether the glyph's leftmost columns form one straight stem: the second
/// column (clear of edge anti-aliasing) is lit on every row but the outermost.
bool _straightLeftStem(List<List<bool>> rows) =>
    rows.sublist(1, rows.length - 1).every((r) => r[1]);

void main() {
  for (final (name, weight) in [
    ('Regular', FontWeight.w400),
    ('SemiBold', FontWeight.w600),
    ('Bold', FontWeight.w700),
  ]) {
    testWidgets('Pixelify $name "B" has a straight, square-cornered stem', (
      t,
    ) async {
      final b = await _ink(t, 'B', weight);
      expect(_straightLeftStem(b), isTrue, reason: 'B');
      // The squared corner: B's top-left ink is lit, so it is not an "8".
      expect(b[1][1], isTrue);
      expect(b[b.length - 2][1], isTrue);
      // "8" keeps its notched corners and waist: told apart from "B".
      final eight = await _ink(t, '8', weight);
      expect(_straightLeftStem(eight), isFalse, reason: '8');
    });
  }

  for (final f in [
    'PixelifySans-Regular',
    'PixelifySans-SemiBold',
    'PixelifySans-Bold',
    'VT323-Regular',
  ]) {
    test('$f maps the arrow U+2192', () {
      final bytes = File('assets/fonts/$f.ttf').readAsBytesSync();
      expect(_cmapCodes(bytes), contains(0x2192));
    });
  }
}
