@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mesk/ui/pixel/pixel_glyphs.dart';
import 'package:mesk/ui/pixel/pixel_icon.dart';
import 'package:mesk/ui/theme.dart';

import '../support/golden.dart';

void main() {
  testWidgets('glyph sheet: every glyph at 24 px', (t) async {
    await pumpPhone(
      t,
      Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(8),
          child: Wrap(
            spacing: 4,
            runSpacing: 8,
            children: [
              for (final g in PixelGlyph.values)
                SizedBox(
                  width: 178,
                  child: Row(
                    spacing: 6,
                    children: [
                      PixelIcon(g, color: MeskColors.text),
                      Expanded(
                        child: Text(
                          g.name,
                          style: MeskType.caption.copyWith(fontSize: 14),
                          maxLines: 1,
                          overflow: TextOverflow.clip,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
      height: 760,
    );
    await expectGolden(t, 'pixel_glyphs');
  });
}
