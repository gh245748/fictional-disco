import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mesk/ui/pixel/pixel_border.dart';
import 'package:mesk/ui/theme.dart';

Future<ByteData> _paint(PixelBorder border, Rect rect, Size size) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  border.paint(canvas, rect);
  final image = await recorder.endRecording().toImage(
    size.width.toInt(),
    size.height.toInt(),
  );
  return (await image.toByteData())!;
}

int _alpha(ByteData data, int width, int x, int y) =>
    data.getUint8((y * width + x) * 4 + 3);

void main() {
  testWidgets('PixelBorder paints four bars and leaves corners empty', (
    t,
  ) async {
    const rect = Rect.fromLTWH(0, 0, 30, 20);
    final data = (await t.runAsync(
      () => _paint(const PixelBorder(), rect, const Size(30, 20)),
    ))!;
    // The corner square is empty.
    expect(_alpha(data, 30, rect.left.toInt() + 1, rect.top.toInt() + 1), 0);
    // The top bar is the frame colour.
    expect(_alpha(data, 30, rect.left.toInt() + 5, rect.top.toInt() + 1), 255);
    final r = data.getUint8((1 * 30 + 5) * 4);
    expect(r, 0xFC);
    // The other three bars.
    expect(_alpha(data, 30, 5, 18), 255);
    expect(_alpha(data, 30, 1, 10), 255);
    expect(_alpha(data, 30, 28, 10), 255);
    // The content is empty.
    expect(_alpha(data, 30, rect.left.toInt() + 5, rect.top.toInt() + 5), 0);
  });

  test('geometry: dimensions, inner path, notched outer path', () {
    const b = PixelBorder(thickness: 3);
    const rect = Rect.fromLTWH(10, 10, 100, 50);
    expect(b.dimensions, const EdgeInsets.all(3));
    expect(b.getInnerPath(rect).getBounds(), rect.deflate(3));
    final outer = b.getOuterPath(rect);
    expect(outer.getBounds(), rect);
    expect(outer.contains(const Offset(11, 11)), isFalse);
    expect(outer.contains(const Offset(50, 11)), isTrue);
    expect(outer.contains(const Offset(50, 30)), isTrue);
  });

  test('copyWith(side) maps colour and width', () {
    final b = const PixelBorder().copyWith(
      side: const BorderSide(color: MeskColors.accent, width: 2),
    );
    expect(b, const PixelBorder(color: MeskColors.accent, thickness: 2));
    expect(b.side.color, MeskColors.accent);
  });
}
