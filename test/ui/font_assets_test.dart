import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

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

void main() {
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
