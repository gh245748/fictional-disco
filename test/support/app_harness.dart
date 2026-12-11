import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mesk/app/app.dart';
import 'package:mesk/app/router.dart';
import 'package:mesk/data/db.dart';
import 'package:mesk/data/log_pipeline.dart';
import 'package:mesk/domain/day.dart';
import 'package:mesk/services/notifications.dart';

import 'demo_data.dart';
import 'golden.dart';

/// An in-memory database prepared by [seed] (the demo data by default),
/// closed when the test ends.
Future<MeskDb> openTestDb(
  WidgetTester t, {
  Future<void> Function(MeskDb db) seed = seedDemo,
}) async {
  final db = (await t.runAsync(() async {
    final db = await MeskDb.openMemory();
    await seed(db);
    return db;
  }))!;
  addTearDown(() => t.runAsync(db.close));
  return db;
}

/// Pumps the whole app on a phone and navigates to [location].
Future<void> pumpMeskApp(
  WidgetTester t,
  MeskDb db,
  String location, {
  Clock? clock,
  NotificationService? notifications,
  LogPipeline? pipeline,
  List<Override> overrides = const [],
}) async {
  setPhoneView(t);
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        ...appOverrides(
          db,
          clock ?? demoClock(),
          notifications: notifications,
          pipeline: pipeline,
        ),
        ...overrides,
      ],
      child: const MeskApp(),
    ),
  );
  await t.pumpAndSettle();
  t.container().read(routerProvider).go(location);
  await t.pumpAndSettle();
}

/// Pumps until [ready] holds, letting real async work (database reads) finish
/// between frames; gives up after about [timeout] of real time, leaving the
/// caller's own expectations to fail.
Future<void> settleUntil(
  WidgetTester t,
  bool Function() ready, {
  Duration timeout = const Duration(seconds: 5),
}) async {
  final watch = Stopwatch()..start();
  await t.pumpAndSettle();
  while (!ready() && watch.elapsed < timeout) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await t.pumpAndSettle();
  }
}

bool _hasScrollable() => find.byType(Scrollable).evaluate().isNotEmpty;

/// Whether [scaffold] shows a page body, not a loading placeholder (no body,
/// or an empty `SizedBox.shrink()`).
bool _hasBody(Element scaffold) => switch ((scaffold.widget as Scaffold).body) {
  null => false,
  SizedBox(child: null, width: 0.0, height: 0.0) => false,
  _ => true,
};

/// Pushes [location] on top of the current page and waits until the new page
/// has loaded its data (its Scaffold shows a body): on a slow runner the
/// database reads behind it can take a few real milliseconds.
Future<void> pushRoute(WidgetTester t, String location) async {
  final before = find.byType(Scaffold).evaluate().toSet();
  t.container().read(routerProvider).push(location);
  await settleUntil(
    t,
    () => find
        .byType(Scaffold)
        .evaluate()
        .any((e) => !before.contains(e) && _hasBody(e)),
    timeout: const Duration(seconds: 2),
  );
}

String currentLocation(WidgetTester t) =>
    t.container().read(routerProvider).state.uri.toString();

/// Scrolls [f] into view if needed, taps it and settles.
Future<void> tapVisible(WidgetTester t, Finder f) async {
  if (f.evaluate().isEmpty) {
    await settleUntil(t, () => f.evaluate().isNotEmpty || _hasScrollable());
  }
  if (f.evaluate().isEmpty) {
    await t.scrollUntilVisible(
      f,
      200,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await t.ensureVisible(f);
  // Lay out the scrolled position before reading where to tap.
  await t.pump();
  await t.tap(f, warnIfMissed: false);
  await t.pumpAndSettle();
}
