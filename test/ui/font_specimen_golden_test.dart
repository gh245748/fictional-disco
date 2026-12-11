@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mesk/ui/theme.dart';
import 'package:mesk/ui/widgets/buttons.dart';

import '../support/golden.dart';

const _line = 'İngilizce Başlat ğüşıöç ÇĞŞÜÖİ 0123456789 %,·→';
const _digits = 'Sv. 25 · 5 Ağustos 2S5';

void main() {
  testWidgets('font specimen: every MeskType style', (t) async {
    const styles = {
      'screenTitle': MeskType.screenTitle,
      'sectionTitle': MeskType.sectionTitle,
      'bigNumber': MeskType.bigNumber,
      'levelNumber': MeskType.levelNumber,
      'titleItalic': MeskType.titleItalic,
      'body15': MeskType.body15,
      'body14': MeskType.body14,
      'caption': MeskType.caption,
      'label': MeskType.label,
    };
    await pumpPhone(
      t,
      Scaffold(
        body: ListView(
          padding: const EdgeInsets.all(8),
          children: [
            for (final e in styles.entries) ...[
              Text(e.key, style: MeskType.label),
              Text(_line, style: e.value),
              Text(_digits, style: e.value),
              const SizedBox(height: 6),
            ],
          ],
        ),
      ),
      height: 1150,
    );
    await expectGolden(t, 'font_specimen');
  });

  // Pixelify's "B" against the glyphs it was mistaken for, at 64 px in the
  // three weights: B, 8, 5, S and 3 must all read differently.
  testWidgets('glyph specimen: B 8 5 S 3', (t) async {
    await pumpPhone(
      t,
      Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final w in const [
                FontWeight.w400,
                FontWeight.w600,
                FontWeight.w700,
              ])
                Text(
                  'B8 5S3 Bu',
                  textScaler: TextScaler.noScaling,
                  style: MeskType.screenTitle.copyWith(
                    fontSize: 64,
                    fontWeight: w,
                    height: 1.2,
                  ),
                ),
              const SizedBox(height: 8),
              const Text(
                'Bu dönem · Belgelerim · Başlat · 8 saat',
                style: MeskType.sectionTitle,
              ),
              const Text(
                'Bekleme listesi · BAŞLAT · 85 S3',
                style: MeskPrimaryButton.textStyle,
              ),
            ],
          ),
        ),
      ),
      height: 360,
    );
    await expectGolden(t, 'glyph_specimen_b');
  });
}
