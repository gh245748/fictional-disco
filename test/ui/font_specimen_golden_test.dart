@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mesk/ui/theme.dart';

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
}
