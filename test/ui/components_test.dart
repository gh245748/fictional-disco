import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mesk/app/shell.dart';
import 'package:mesk/ui/pixel/pixel_border.dart';
import 'package:mesk/ui/theme.dart';
import 'package:mesk/ui/widgets/buttons.dart';
import 'package:mesk/ui/widgets/mesk_card.dart';
import 'package:mesk/ui/widgets/pixel_switch.dart';
import 'package:mesk/ui/widgets/progress_bar.dart';

import '../support/app_harness.dart';
import '../support/golden.dart';

Future<void> _pump(WidgetTester t, Widget child) =>
    pumpPhone(t, Scaffold(body: Center(child: child)));

Material _material(WidgetTester t, Finder button) => t.widget<Material>(
  find.descendant(of: button, matching: find.byType(Material)).first,
);

/// Records each drawRect with its colour; nothing else is expected.
class _RectRecorder implements Canvas {
  final List<(Rect, Color)> rects = [];

  @override
  void drawRect(Rect rect, Paint paint) => rects.add((rect, paint.color));

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      fail('unexpected canvas call ${invocation.memberName}');
}

void main() {
  test('progress bar is segmented', () {
    // value 0.5 on 100 px: floor((50 + 2) / 8) = 6 blocks.
    expect(MeskProgressBar.debugBlockCount(0.5, 100), 6);
    expect(MeskProgressBar.debugBlockCount(0, 100), 0);
    expect(MeskProgressBar.debugBlockCount(1, 100), 12);
    expect(MeskProgressBar.debugBlockCount(2, 100), 12);
  });

  test('progress bar keeps the segmented minimum height', () {
    // One 6 px block inside the 2 px frame: 10 px.
    expect(() => MeskProgressBar(value: 0.5, height: 8), throwsAssertionError);
    expect(const MeskProgressBar(value: 0.5, height: 10).height, 10);
  });

  testWidgets('progress bar: a 2 px frame, the blocks inside it', (t) async {
    await _pump(
      t,
      const SizedBox(
        width: 100,
        child: MeskProgressBar(value: 0.5, fill: MeskColors.accent),
      ),
    );
    expect(t.getSize(find.byType(MeskProgressBar)), const Size(100, 10));
    final painter = t
        .widget<CustomPaint>(
          find.descendant(
            of: find.byType(MeskProgressBar),
            matching: find.byType(CustomPaint),
          ),
        )
        .painter!;
    final canvas = _RectRecorder();
    painter.paint(canvas, const Size(100, 10));

    List<Rect> painted(Color c) => [
      for (final (r, colour) in canvas.rects)
        if (colour.toARGB32() == c.toARGB32()) r,
    ];
    // The frame: four 2 px edges, the corner cells left empty.
    expect(
      painted(MeskColors.frameMuted),
      unorderedEquals([
        const Rect.fromLTWH(2, 0, 96, 2),
        const Rect.fromLTWH(2, 8, 96, 2),
        const Rect.fromLTWH(0, 2, 2, 6),
        const Rect.fromLTWH(98, 2, 2, 6),
      ]),
    );
    // The track fills the inside only.
    expect(painted(MeskColors.track), [const Rect.fromLTWH(2, 2, 96, 6)]);
    // Blocks: the helper's count for the 96 px inside, 6 px wide, 8 px pitch.
    final blocks = painted(MeskColors.accent);
    expect(blocks, hasLength(MeskProgressBar.debugBlockCount(0.5, 96)));
    expect(blocks, hasLength(6));
    for (final (i, b) in blocks.indexed) {
      expect(b, Rect.fromLTWH(2 + i * 8.0, 2, 6, 6));
    }
    // No paint on the corner pixels.
    for (final corner in const [
      Offset(0.5, 0.5),
      Offset(99.5, 0.5),
      Offset(0.5, 9.5),
      Offset(99.5, 9.5),
    ]) {
      expect(
        canvas.rects.where((e) => e.$1.contains(corner)),
        isEmpty,
        reason: '$corner',
      );
    }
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

  testWidgets('every button style switches instantly, with no tween', (
    t,
  ) async {
    await _pump(
      t,
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          MeskPrimaryButton(label: 'a', onPressed: () {}),
          MeskSecondaryButton(label: 'b', onPressed: () {}),
          MeskTextButton('c', onPressed: () {}),
        ],
      ),
    );
    expect(
      t
          .widget<FilledButton>(find.byType(FilledButton))
          .style!
          .animationDuration,
      Duration.zero,
    );
    expect(
      t
          .widget<OutlinedButton>(find.byType(OutlinedButton))
          .style!
          .animationDuration,
      Duration.zero,
    );
    expect(
      t.widget<TextButton>(find.byType(TextButton)).style!.animationDuration,
      Duration.zero,
    );
  });

  testWidgets('a plain TextButton takes the pixel text-button style', (
    t,
  ) async {
    await _pump(t, TextButton(onPressed: () {}, child: const Text('Vazgeç')));
    final style = Theme.of(t.element(find.byType(TextButton)))
        .textButtonTheme
        .style!;
    expect(style, isNotNull);
    expect(style.animationDuration, Duration.zero);
    expect(style.shape!.resolve({}), const PixelBorder(thickness: 0));
    expect(
      style.overlayColor!.resolve({WidgetState.pressed}),
      Colors.transparent,
    );
    expect(style.textStyle!.resolve({}), MeskPrimaryButton.textStyle);
    expect(style.minimumSize!.resolve({}), const Size(44, 44));

    final button = find.byType(TextButton);
    expect(t.getSize(button).height, greaterThanOrEqualTo(44));
    expect(_material(t, button).color, Colors.transparent);
    expect(_material(t, button).textStyle?.color, MeskColors.accent);
    final g = await t.startGesture(t.getCenter(button));
    await t.pump();
    // Pressed inverts at once: a white fill with black text.
    expect(_material(t, button).color, MeskColors.frame);
    expect(_material(t, button).textStyle?.color, MeskColors.bg);
    expect(_material(t, button).textStyle?.fontFamily, MeskType.pixel);
    await g.up();
    await t.pumpAndSettle();
    expect(_material(t, button).color, Colors.transparent);
  });

  test("the time and date pickers' İptal/Tamam use the pixel style", () {
    final theme = buildMeskTheme();
    for (final style in [
      theme.timePickerTheme.cancelButtonStyle!,
      theme.timePickerTheme.confirmButtonStyle!,
      theme.datePickerTheme.cancelButtonStyle!,
      theme.datePickerTheme.confirmButtonStyle!,
    ]) {
      expect(style.shape!.resolve({}), const PixelBorder(thickness: 0));
      expect(
        style.backgroundColor!.resolve({WidgetState.pressed}),
        MeskColors.frame,
      );
      expect(
        style.foregroundColor!.resolve({WidgetState.pressed}),
        MeskColors.bg,
      );
      expect(style.textStyle!.resolve({}), MeskPrimaryButton.textStyle);
      expect(style.animationDuration, Duration.zero);
    }
  });

  testWidgets('a selected chip has accent text', (t) async {
    await _pump(
      t,
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ChoiceChip(
            label: const Text('Tümü'),
            selected: true,
            onSelected: (_) {},
          ),
          ChoiceChip(
            label: const Text('Zihin'),
            selected: false,
            onSelected: (_) {},
          ),
        ],
      ),
    );
    Color? colour(String text) => t
        .widget<RichText>(
          find.descendant(of: find.text(text), matching: find.byType(RichText)),
        )
        .text
        .style
        ?.color;
    expect(colour('Tümü')?.toARGB32(), MeskColors.accent.toARGB32());
    expect(colour('Zihin')?.toARGB32(), MeskColors.text.toARGB32());
    expect(
      buildMeskTheme().chipTheme.secondaryLabelStyle?.color,
      MeskColors.accent,
    );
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

  testWidgets('a tappable card frame turns accent while pressed', (t) async {
    var taps = 0;
    await _pump(
      t,
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          MeskCard(onTap: () => taps++, child: const Text('Kart')),
          MeskCard(muted: true, onTap: () {}, child: const Text('Sessiz')),
        ],
      ),
    );
    PixelBorder frame(String text) =>
        t
                .widget<Material>(
                  find
                      .descendant(
                        of: find.ancestor(
                          of: find.text(text),
                          matching: find.byType(MeskCard),
                        ),
                        matching: find.byType(Material),
                      )
                      .first,
                )
                .shape!
            as PixelBorder;
    expect(frame('Kart').color, MeskColors.frame);
    // No grey wash over the content; the frame carries the press.
    final ink = t.widget<InkWell>(find.byType(InkWell).first);
    expect(
      ink.overlayColor!.resolve({WidgetState.pressed}),
      Colors.transparent,
    );

    final g = await t.startGesture(t.getCenter(find.text('Kart')));
    // Instant: the very next frame, no animation to wait for.
    await t.pump();
    expect(frame('Kart').color, MeskColors.accent);
    expect(frame('Sessiz').color, MeskColors.frameMuted);
    await g.up();
    await t.pump();
    expect(frame('Kart').color, MeskColors.frame);
    expect(taps, 1);

    final m = await t.startGesture(t.getCenter(find.text('Sessiz')));
    await t.pump();
    expect(frame('Sessiz').color, MeskColors.accent);
    await m.cancel();
    await t.pump();
    expect(frame('Sessiz').color, MeskColors.frameMuted);
  });

  testWidgets('the switch is square, accent when on, 44 px target', (t) async {
    var on = false;
    await _pump(
      t,
      StatefulBuilder(
        builder: (context, setState) =>
            PixelSwitch(value: on, onChanged: (v) => setState(() => on = v)),
      ),
    );
    final box = t.getSize(find.byType(PixelSwitch));
    expect(box.width, greaterThanOrEqualTo(44));
    expect(box.height, greaterThanOrEqualTo(44));

    ShapeDecoration track() =>
        t.widget<Container>(find.byKey(PixelSwitch.trackKey)).decoration!
            as ShapeDecoration;
    Rect thumb() => t.getRect(find.byKey(PixelSwitch.thumbKey));
    Color thumbColor() =>
        t.widget<ColoredBox>(find.byKey(PixelSwitch.thumbKey)).color;

    expect(track().shape, const PixelBorder(color: MeskColors.frameMuted));
    expect(track().color, MeskColors.track);
    expect(thumb().width, thumb().height);
    expect(thumbColor(), MeskColors.muted);
    final offLeft = thumb().left;
    expect(
      t.getSemantics(find.byType(PixelSwitch)),
      isSemantics(hasToggledState: true, isToggled: false),
    );

    await t.tap(find.byType(PixelSwitch));
    await t.pump();
    expect(on, isTrue);
    expect(track().shape, const PixelBorder());
    expect(track().color, MeskColors.accent);
    expect(thumbColor(), MeskColors.onAccent);
    expect(thumb().width, thumb().height);
    expect(thumb().left, greaterThan(offLeft));
    expect(
      t.getSemantics(find.byType(PixelSwitch)),
      isSemantics(hasToggledState: true, isToggled: true),
    );
  });

  testWidgets('a disabled switch does not toggle', (t) async {
    await _pump(t, const PixelSwitch(value: false, onChanged: null));
    await t.tap(find.byType(PixelSwitch));
    await t.pump();
    final track =
        t.widget<Container>(find.byKey(PixelSwitch.trackKey)).decoration!
            as ShapeDecoration;
    expect(track.color, MeskColors.bg);
    expect(
      t.getSemantics(find.byType(PixelSwitch)),
      isSemantics(hasEnabledState: true, isEnabled: false),
    );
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
