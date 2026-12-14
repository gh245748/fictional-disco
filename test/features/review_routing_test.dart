import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mesk/app/notification_routes.dart';
import 'package:mesk/app/providers.dart';
import 'package:mesk/app/router.dart';
import 'package:mesk/data/exam_repos.dart';
import 'package:mesk/domain/exam/exam_models.dart';
import 'package:mesk/services/local_notifications.dart';

import '../support/app_harness.dart';
import '../support/demo_data.dart';

Future<void> _seedExam(dynamic db, {required bool enabled}) async {
  await seedDemo(db);
  await ExamMetaRepo(db).putSettings(ExamSettings(enabled: enabled));
}

void main() {
  Future<ProviderContainer> open(
    WidgetTester t, {
    required bool enabled,
  }) async {
    final db = await openTestDb(
      t,
      seed: (db) => _seedExam(db, enabled: enabled),
    );
    await pumpMeskApp(t, db, '/ayarlar');
    return t.container();
  }

  Future<void> tap(WidgetTester t, ProviderContainer c, String route) async {
    // The settings stream delivers through real async work.
    await t.runAsync(() async {
      await c.read(examSettingsProvider.future);
      await openNotificationRoute(c, route);
    });
    await t.pumpAndSettle();
  }

  String where(ProviderContainer c) =>
      c.read(routerProvider).state.uri.toString();

  testWidgets('a review tap with exam mode on stacks the notebook on Sınav', (
    t,
  ) async {
    final c = await open(t, enabled: true);
    await tap(t, c, reviewsRoute);
    expect(where(c), '/sinav/yanlislar');
    expect(find.byTooltip('Geri'), findsOneWidget);
    await t.tap(find.byTooltip('Geri'));
    await t.pumpAndSettle();
    expect(where(c), '/sinav');
  });

  testWidgets('a review tap with exam mode off goes to Bugün', (t) async {
    final c = await open(t, enabled: false);
    await tap(t, c, reviewsRoute);
    expect(where(c), '/bugun');
  });

  testWidgets('a timer tap still goes to Odak', (t) async {
    final c = await open(t, enabled: true);
    await tap(t, c, focusRoute);
    expect(where(c), '/odak');
  });

  testWidgets('the notebook as the only page: Geri and system back land on '
      'Sınav', (t) async {
    final db = await openTestDb(t, seed: (db) => _seedExam(db, enabled: true));
    await pumpMeskApp(t, db, '/sinav/yanlislar');
    final c = t.container();
    expect(c.read(routerProvider).canPop(), isFalse);
    expect(find.byTooltip('Geri'), findsOneWidget);
    await t.tap(find.byTooltip('Geri'));
    await t.pumpAndSettle();
    expect(where(c), '/sinav');

    c.read(routerProvider).go('/sinav/yanlislar');
    await t.pumpAndSettle();
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(where(c), '/sinav');
  });
}
