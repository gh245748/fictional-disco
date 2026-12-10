import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Sets the text scale to 1.3 for the rest of the test.
void setTextScale13(WidgetTester t) {
  t.platformDispatcher.textScaleFactorTestValue = 1.3;
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
}

/// Every [IconButton] on screen keeps a 44 x 44 px touch target.
void expectIconButtonTargets(WidgetTester t, {String? reason}) {
  for (final e in find.byType(IconButton).evaluate()) {
    final size = (e.renderObject! as RenderBox).size;
    expect(
      size.width >= 44 && size.height >= 44,
      isTrue,
      reason: '${reason ?? ''} ${e.widget}: $size',
    );
  }
}

/// Checks the screen for overflow and small icon targets, then scrolls its
/// vertical list to the end page by page, checking again at every step, and
/// back to the top.
Future<void> expectFitsWhileScrolling(WidgetTester t, {String? reason}) async {
  expect(t.takeException(), isNull, reason: reason);
  expectIconButtonTargets(t, reason: reason);
  final vertical = find.byWidgetPredicate(
    (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
  );
  if (vertical.evaluate().isEmpty) return;
  for (var i = 0; i < 12; i++) {
    await t.drag(vertical.first, const Offset(0, -500));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull, reason: '$reason, page $i');
    expectIconButtonTargets(t, reason: '$reason, page $i');
  }
  await t.drag(vertical.first, const Offset(0, 6000));
  await t.pumpAndSettle();
  expect(t.takeException(), isNull, reason: reason);
}
