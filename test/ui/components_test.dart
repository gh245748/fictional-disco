import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mesk/app/shell.dart';
import 'package:mesk/ui/theme.dart';
import 'package:mesk/ui/widgets/buttons.dart';
import 'package:mesk/ui/widgets/mesk_card.dart';
import 'package:mesk/ui/widgets/progress_bar.dart';

import '../support/app_harness.dart';
import '../support/golden.dart';

Future<void> _pump(WidgetTester t, Widget child) =>
    pumpPhone(t, Scaffold(body: Center(child: child)));

Material _material(WidgetTester t, Finder button) => t.widget<Material>(
  find.descendant(of: button, matching: find.byType(Material)).first,
);

void main() {
  test('progress bar is segmented', () {
    // value 0.5 on 100 px: floor((50 + 2) / 8) = 6 blocks.
    expect(MeskProgressBar.debugBlockCount(0.5, 100), 6);
    expect(MeskProgressBar.debugBlockCount(0, 100), 0);
    expect(MeskProgressBar.debugBlockCount(1, 100), 12);
    expect(MeskProgressBar.debugBlockCount(2, 100), 12);
  });

  testWidgets('progress bar paints with the helper count', (t) async {
    await _pump(
      t,
      const SizedBox(width: 100, child: MeskProgressBar(value: 0.5)),
    );
    expect(t.getSize(find.byType(MeskProgressBar)), const Size(100, 10));
    final paint = find.descendant(
      of: find.byType(MeskProgressBar),
      matching: find.byType(CustomPaint),
    );
    expect(paint, findsWidgets);
  });

  testWidgets('disabled buttons keep contrast', (t) async {
    await _pump(
      t,
      const Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          MeskPrimaryButton(label: 'Kaydet', onPressed: null),
          MeskSecondaryButton(label: 'Vazgeç', onPressed: null),
        ],
      ),
    );
    const disabled = {WidgetState.disabled};
    final fb = t.widget<FilledButton>(find.byType(FilledButton)).style!;
    final ob = t.widget<OutlinedButton>(find.byType(OutlinedButton)).style!;
    final fg = fb.foregroundColor!.resolve(disabled)!;
    final bg = fb.backgroundColor!.resolve(disabled)!;
    expect(contrastRatio(fg, bg), greaterThanOrEqualTo(3));
    final ofg = ob.foregroundColor!.resolve(disabled)!;
    expect(contrastRatio(ofg, MeskColors.bg), greaterThanOrEqualTo(3));
  });

  testWidgets('pressed primary inverts', (t) async {
    await _pump(t, MeskPrimaryButton(label: 'Odaklan', onPressed: () {}));
    final button = find.byType(FilledButton);
    expect(_material(t, button).color, MeskColors.accent);
    final g = await t.startGesture(t.getCenter(button));
    await t.pump();
    final m = _material(t, button);
    expect(m.color, MeskColors.frame);
    expect(m.textStyle?.color, MeskColors.bg);
    await g.up();
    await t.pumpAndSettle();
    expect(_material(t, button).color, MeskColors.accent);
  });

  testWidgets('card uses the pixel frame and muted variant', (t) async {
    await _pump(
      t,
      const Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          MeskCard(child: Text('a')),
          MeskCard(muted: true, child: Text('b')),
        ],
      ),
    );
    final shapes = [
      for (final m in t.widgetList<Material>(
        find.descendant(
          of: find.byType(MeskCard),
          matching: find.byType(Material),
        ),
      ))
        m.shape,
    ];
    expect(shapes, hasLength(2));
    expect((shapes[0]! as dynamic).color, MeskColors.frame);
    expect((shapes[1]! as dynamic).color, MeskColors.frameMuted);
  });

  testWidgets('nav and dialog fit at 1.3', (t) async {
    t.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    final db = await openTestDb(t);
    await pumpMeskApp(t, db, '/bugun');
    expect(t.takeException(), isNull);
    expect(find.byKey(MeskShell.navKey), findsOneWidget);

    final context = t.element(find.byType(MeskShell));
    unawaited(
      showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Kaydı sil?'),
          content: const Text('Bu işlem geri alınamaz, emin misin?'),
          actions: [
            MeskTextButton('Vazgeç', onPressed: () => Navigator.pop(c)),
            MeskTextButton('Sil', onPressed: () => Navigator.pop(c)),
          ],
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.byType(AlertDialog), findsOneWidget);
    for (final label in ['Vazgeç', 'Sil']) {
      expect(
        t.getSize(find.widgetWithText(TextButton, label)).height,
        greaterThanOrEqualTo(44),
      );
    }
  });
}
