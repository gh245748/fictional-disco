import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mesk/app/providers.dart';
import 'package:mesk/app/shell.dart';
import 'package:mesk/data/kv_repo.dart';
import 'package:mesk/domain/models.dart';
import 'package:mesk/domain/stats.dart';
import 'package:mesk/features/character/character_screen.dart';
import 'package:mesk/ui/pixel/pixel_glyphs.dart';

import '../support/app_harness.dart';
import '../support/demo_data.dart';
import '../support/golden.dart';
import '../support/pixel_finders.dart';

/// Scrolls [f] into view, lets the scroll finish, then taps it.
Future<void> _tap(WidgetTester t, Finder f) async {
  if (f.evaluate().isEmpty) {
    await t.scrollUntilVisible(
      f,
      200,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

void main() {
  testWidgets('header shows name and total level, no title or chooser', (
    t,
  ) async {
    final db = await openTestDb(t);
    await t.runAsync(
      () => KvRepo(db).saveCharacter(
        const Character(name: 'Gezgin', titleSkillId: 'okuma', titleLevel: 31),
      ),
    );
    await pumpMeskApp(t, db, '/karakter');
    expect(find.text('Gezgin'), findsOneWidget);
    expect(find.text('TOPLAM SEVİYE'), findsOneWidget);
    expect(find.text('220'), findsOneWidget);
    for (final gone in ['Rehber', 'Zanaatkâr']) {
      expect(find.text(gone), findsNothing, reason: gone);
    }
    expect(find.text('Unvanını seç'), findsNothing);
    expect(find.byTooltip('Unvanı değiştir'), findsNothing);

    // The stored choice is ignored, not erased; renaming keeps it.
    await t.tap(find.byTooltip('Adı değiştir'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'Yolcu');
    await t.tap(find.text('Kaydet'));
    await t.pumpAndSettle();
    final saved = (await t.runAsync(() => KvRepo(db).character()))!;
    expect(
      (saved.name, saved.titleSkillId, saved.titleLevel),
      ('Yolcu', 'okuma', 31),
    );
  });

  testWidgets('character name can be edited', (t) async {
    final db = await openTestDb(t);
    await pumpMeskApp(t, db, '/karakter');
    await t.tap(find.byTooltip('Adı değiştir'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'Yolcu');
    await t.tap(find.text('Kaydet'));
    await t.pumpAndSettle();
    expect(find.text('Yolcu'), findsOneWidget);
    expect(find.text('Gezgin'), findsNothing);
    final saved = (await t.runAsync(() => KvRepo(db).character()))!;
    expect(saved.name, 'Yolcu');
  });

  testWidgets('stat detail lists contributions', (t) async {
    final db = await openTestDb(t);
    await pumpMeskApp(t, db, '/karakter');
    await _tap(t, find.byKey(const ValueKey('stat-karizma')));
    expect(find.text('Hitabet · Sv. 5 · +5'), findsOneWidget);
    expect(find.text('İngilizce · Sv. 23 · +11,5'), findsOneWidget);
    // 5 + 11,5 = 16,5, displayed as 17.
    expect(
      t.widget<Text>(find.byKey(const ValueKey('stat-detail-value'))).data,
      '17',
    );
  });

  testWidgets('irade detail lists habits and matches the character view', (
    t,
  ) async {
    final db = await openTestDb(t);
    await pumpMeskApp(t, db, '/karakter');
    final view = await t.container().read(characterViewProvider.future);
    await _tap(t, find.byKey(const ValueKey('stat-irade')));
    expect(find.text('Erken kalk'), findsOneWidget);
    expect(find.text('12 tamamlama · +5 seri ödülü'), findsOneWidget);
    expect(find.text('Şekersiz gün'), findsOneWidget);
    expect(find.text('9 tamamlama · +5 seri ödülü'), findsOneWidget);
    expect(find.text('İngilizce · 30 dk'), findsOneWidget);
    expect(find.text('1 tamamlama · +0 seri ödülü'), findsOneWidget);
    // 1 + 17 + 14 = 32 points; 32 / 8 = 4.
    expect(find.text('32 puan ÷ 8'), findsOneWidget);
    expect(view.stats[Stat.irade], 4);
    expect(
      t.widget<Text>(find.byKey(const ValueKey('stat-detail-value'))).data,
      '4',
    );
  });

  testWidgets('how stats are calculated expands; achievements link', (t) async {
    final db = await openTestDb(t);
    await pumpMeskApp(t, db, '/karakter');
    expect(find.textContaining('düşmez'), findsNothing);
    await _tap(t, find.text('Statlar nasıl hesaplanır?'));
    expect(find.textContaining('ana statına'), findsOneWidget);
    expect(find.textContaining('alışkanlık'), findsOneWidget);
    expect(find.textContaining('düşmez'), findsOneWidget);

    await _tap(t, find.text('Başarımlar'));
    expect(currentLocation(t), '/basarimlar');
  });

  testWidgets('a deep link to /karakter shows Karakter with a back control '
      'that goes to Bugün', (t) async {
    final db = await openTestDb(t);
    await pumpMeskApp(t, db, '/karakter');
    expect(find.byType(CharacterScreen), findsOneWidget);
    // Karakter is a page above the tabs now.
    expect(find.byType(MeskShell), findsNothing);
    final back = find.byTooltip('Geri');
    expect(back, findsOneWidget);
    expect(t.getSize(back).height, greaterThanOrEqualTo(44));
    // The arrow is the pixel chevron, not Material's.
    expect(
      find.descendant(of: back, matching: findGlyph(PixelGlyph.chevronLeft)),
      findsOneWidget,
    );
    expect(find.byType(BackButtonIcon), findsNothing);
    await t.tap(back);
    await t.pumpAndSettle();
    expect(currentLocation(t), '/bugun');
    expect(find.byType(CharacterScreen), findsNothing);
  });

  testWidgets('character', (t) async {
    final db = await openTestDb(t);
    await pumpPhone(
      t,
      const CharacterScreen(),
      overrides: appOverrides(db, demoClock()),
      // Tall enough to show Belgelerim under the stats.
      height: 1320,
    );
    await expectGolden(t, 'character');
  }, tags: 'golden');
}
