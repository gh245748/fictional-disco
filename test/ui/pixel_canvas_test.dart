import 'dart:io';
import 'dart:math';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:mesk/ui/pixel/pixel_canvas.dart';
import 'package:mesk/ui/pixel/pixel_glyphs.dart';

PixelCanvas _canvas() {
  final recorder = PictureRecorder();
  return PixelCanvas(Canvas(recorder), record: true);
}

const _c = Color(0xFFFCFCFC);

void main() {
  test('line is Bresenham', () {
    final p = _canvas()..line(0, 0, 4, 2, _c);
    expect(p.recorded.map((e) => (e.x, e.y)).toList(), [
      (0, 0),
      (1, 0),
      (2, 1),
      (3, 1),
      (4, 2),
    ]);
  });

  test('line works downwards, leftwards and steep', () {
    final p = _canvas()..line(2, 4, 0, 0, _c);
    expect(p.recorded.length, 5);
    expect(p.recorded.first.y, 4);
    expect(p.recorded.last.y, 0);
  });

  test('dotted paints every second cell', () {
    final p = _canvas()..dotted(0, 0, 6, 0, _c);
    expect(p.recorded.map((e) => e.x).toList(), [0, 2, 4, 6]);
  });

  test('dither paints (x+y) even', () {
    final p = _canvas()..rect(0, 0, 4, 4, _c, dither: true);
    expect(p.recorded.length, 8);
    expect(p.recorded.every((e) => (e.x + e.y).isEven), isTrue);
  });

  test('fillPolygon of a 4x4 square paints 16 cells', () {
    final p = _canvas()
      ..fillPolygon(const [
        Point(0, 0),
        Point(4, 0),
        Point(4, 4),
        Point(0, 4),
      ], _c);
    expect(p.recorded.length, 16);
    expect(p.recorded.map((e) => e.x).reduce(max), 3);
  });

  test('bitmap paints the # cells at the offset', () {
    final p = _canvas()..bitmap(['#.', '.#'], 5, 7, _c);
    expect(p.recorded.map((e) => (e.x, e.y)).toList(), [(5, 7), (6, 8)]);
  });

  test('flush draws and clears the batch', () {
    final p = _canvas()..rect(0, 0, 2, 2, _c);
    p.flush();
    p.flush();
    expect(p.recorded.length, 4);
  });

  test('every glyph is 9x9', () {
    for (final g in PixelGlyph.values) {
      final rows = g.bitmap;
      expect(rows.length, 9, reason: '$g rows');
      for (final r in rows) {
        expect(r.length, 9, reason: '$g row "$r"');
        expect(RegExp(r'^[#.]+$').hasMatch(r), isTrue, reason: '$g');
      }
      expect(rows.any((r) => r.contains('#')), isTrue, reason: '$g empty');
    }
  });

  test('no Material icons remain', () {
    final offenders = [
      for (final f in Directory('lib').listSync(recursive: true))
        if (f is File &&
            f.path.endsWith('.dart') &&
            RegExp(r'\bIcons\.').hasMatch(f.readAsStringSync()))
          f.path,
    ];
    expect(offenders, isEmpty);
  });
}
