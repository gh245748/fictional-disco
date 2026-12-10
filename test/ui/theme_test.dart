import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mesk/domain/stats.dart';
import 'package:mesk/ui/theme.dart';

void main() {
  test('tokens match spec', () {
    expect(MeskColors.bg, const Color(0xFF000000));
    expect(MeskColors.surface, const Color(0xFF000000));
    expect(MeskColors.surfaceRaised, const Color(0xFF101010));
    expect(MeskColors.frame, const Color(0xFFFCFCFC));
    expect(MeskColors.surfaceBorder, MeskColors.frame);
    expect(MeskColors.frameMuted, const Color(0xFF686868));
    expect(MeskColors.text, const Color(0xFFFCFCFC));
    expect(MeskColors.muted, const Color(0xFFBCBCBC));
    expect(MeskColors.faint, const Color(0xFF8C8C8C));
    expect(MeskColors.accent, const Color(0xFFF8B800));
    expect(MeskColors.onAccent, const Color(0xFF000000));
    expect(MeskColors.xp, const Color(0xFF58D854));
    expect(MeskColors.track, const Color(0xFF1C2C1C));
    expect(MeskColors.info, const Color(0xFF3CBCFC));
    expect(MeskColors.danger, const Color(0xFFF87858));
    expect(MeskColors.heat0, const Color(0xFF141414));
    expect(MeskColors.heat1, const Color(0xFF005800));
    expect(MeskColors.heat2, const Color(0xFF00A800));
    expect(MeskColors.heat3, const Color(0xFF58D854));
    expect(MeskColors.heat4, const Color(0xFFB8F818));
    expect(MeskColors.rust, const Color(0xFFAC7C00));
    expect(MeskColors.paper, const Color(0xFFFCE0A8));
    expect(MeskColors.ink, const Color(0xFF1C1C1C));

    expect(statColor(Stat.zihin), const Color(0xFF3CBCFC));
    expect(statColor(Stat.beden), const Color(0xFFF87858));
    expect(statColor(Stat.yaraticilik), const Color(0xFF9878F8));
    expect(statColor(Stat.karizma), const Color(0xFFF878F8));
    expect(statColor(Stat.denge), const Color(0xFF00E8D8));
    expect(statColor(Stat.irade), const Color(0xFFFCA044));

    expect(MeskColors.statTile(Stat.zihin), const Color(0xFF0058F8));
    expect(MeskColors.statTile(Stat.beden), const Color(0xFFE45C10));
    expect(MeskColors.statTile(Stat.yaraticilik), const Color(0xFF6844FC));
    expect(MeskColors.statTile(Stat.karizma), const Color(0xFFD800CC));
    expect(MeskColors.statTile(Stat.denge), const Color(0xFF008888));
    expect(MeskColors.statTile(Stat.irade), const Color(0xFFC84C0C));
  });

  test('rust is visible on bg; mosaic tiles are distinct and darker', () {
    expect(
      contrastRatio(MeskColors.rust, MeskColors.bg),
      greaterThanOrEqualTo(3),
    );
    // Tile fills are decorative grounds, exempt from contrast: a stat's
    // identity is carried by statColor, checked at >= 3 in 'contrast'.
    final tiles = [for (final s in Stat.values) MeskColors.statTile(s)];
    expect(tiles.toSet(), hasLength(6));
    for (final c in tiles) {
      expect(
        c.computeLuminance(),
        lessThan(MeskColors.accent.computeLuminance()),
      );
    }
  });

  test('type scale matches spec', () {
    void check(
      TextStyle s,
      String family,
      FontWeight? weight,
      double size, {
      FontStyle style = FontStyle.normal,
    }) {
      expect(
        (
          s.fontFamily,
          s.fontWeight,
          s.fontSize,
          s.fontStyle ?? FontStyle.normal,
        ),
        (family, weight, size, style),
      );
    }

    expect(MeskType.pixel, 'PixelifySans');
    expect(MeskType.mono, 'VT323');
    const p = 'PixelifySans';
    const m = 'VT323';
    check(MeskType.screenTitle, p, FontWeight.w700, 32);
    check(MeskType.sectionTitle, p, FontWeight.w600, 22);
    check(MeskType.bigNumber, p, FontWeight.w700, 44);
    check(MeskType.levelNumber, p, FontWeight.w600, 20);
    check(MeskType.titleItalic, p, FontWeight.w400, 18);
    check(MeskType.body15, m, FontWeight.w400, 21);
    check(MeskType.body14, m, FontWeight.w400, 20);
    check(MeskType.caption, m, FontWeight.w400, 17);
    check(MeskType.label, m, FontWeight.w400, 16);

    expect(MeskType.caption.color, MeskColors.muted);
    expect(MeskType.label.color, MeskColors.muted);
    expect(MeskType.label.letterSpacing, 1);
  });

  testWidgets('labels are upper-cased the Turkish way', (t) async {
    await t.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: MeskLabel('Toplam seviye · istanbul'),
      ),
    );
    expect(find.text('TOPLAM SEVİYE · İSTANBUL'), findsOneWidget);
  });

  testWidgets('MeskLabel upper-cases Turkish', (t) async {
    await t.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: MeskLabel('Zihin'),
      ),
    );
    expect(find.text('ZİHİN'), findsOneWidget);
  });

  test('contrast', () {
    expect(
      contrastRatio(MeskColors.muted, MeskColors.bg),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      contrastRatio(MeskColors.faint, MeskColors.bg),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      contrastRatio(MeskColors.text, MeskColors.surface),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      contrastRatio(MeskColors.onAccent, MeskColors.accent),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      contrastRatio(MeskColors.text, MeskColors.bg),
      greaterThanOrEqualTo(4.5),
    );
    for (final c in [MeskColors.accent, MeskColors.xp, MeskColors.info]) {
      expect(contrastRatio(c, MeskColors.bg), greaterThanOrEqualTo(3));
    }
    for (final s in Stat.values) {
      expect(
        contrastRatio(statColor(s), MeskColors.bg),
        greaterThanOrEqualTo(3),
      );
    }
    // Symmetric, and 21:1 for black on white.
    expect(
      contrastRatio(const Color(0xFF000000), const Color(0xFFFFFFFF)),
      closeTo(21, 1e-9),
    );
    expect(
      contrastRatio(MeskColors.bg, MeskColors.accent),
      contrastRatio(MeskColors.accent, MeskColors.bg),
    );
  });

  test('theme uses the tokens', () {
    final theme = buildMeskTheme();
    expect(theme.brightness, Brightness.dark);
    expect(theme.scaffoldBackgroundColor, MeskColors.bg);
    expect(theme.colorScheme.primary, MeskColors.accent);
    expect(theme.colorScheme.onPrimary, MeskColors.onAccent);
    expect(theme.splashFactory, NoSplash.splashFactory);
    expect(theme.textTheme.bodyMedium!.fontFamily, MeskType.mono);
    expect(theme.colorScheme.surface, MeskColors.surface);
    expect(theme.colorScheme.onSurface, MeskColors.text);
    expect(theme.dividerColor, MeskColors.divider);
  });
}
