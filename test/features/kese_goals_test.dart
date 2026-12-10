import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mesk/app/providers.dart';
import 'package:mesk/app/router.dart';
import 'package:mesk/data/db.dart';
import 'package:mesk/data/money_repos.dart';
import 'package:mesk/domain/day.dart';
import 'package:mesk/domain/finance/money.dart';
import 'package:mesk/domain/level_events.dart';
import 'package:mesk/features/certificates/certificate_providers.dart';
import 'package:mesk/features/kese/goals_screen.dart';
import 'package:mesk/features/kese/murat_card.dart';
import 'package:mesk/ui/theme.dart';

import '../support/app_harness.dart';
import '../support/demo_data.dart';
import '../support/golden.dart';
import '../support/kese_seed.dart';

/// Records the PNG handed to the share sheet.
class _FakeSharer implements CertificateSharer {
  final shared = Completer<Uint8List>();

  @override
  Future<void> sharePng(Uint8List bytes) async => shared.complete(bytes);
}

Future<void> _enter(WidgetTester t, String key, String text) async {
  final f = find.byKey(ValueKey(key));
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.enterText(f, text);
  await t.pumpAndSettle();
}

String _text(WidgetTester t, String key) =>
    t.widget<Text>(find.byKey(ValueKey(key))).data!;

Future<MeskDb> _openGoals(
  WidgetTester t, {
  int pcMonthlyKurus = 0,
  bool withReached = false,
}) async {
  final db = await openTestDb(
    t,
    seed: seedKeseGoals(
      pcMonthlyKurus: pcMonthlyKurus,
      withReached: withReached,
    ),
  );
  await pumpMeskApp(t, db, '/kese');
  await pushRoute(t, '/kese/hedefler');
  return db;
}

/// Opens [action] ("put", "withdraw" or "pay") on goal [goalId], types
/// [amount] and saves.
Future<void> _move(
  WidgetTester t,
  String action,
  String goalId,
  String amount,
) async {
  await tapVisible(t, find.byKey(ValueKey('goal-$action-$goalId')));
  await t.enterText(find.byKey(const ValueKey('goal-amount')), amount);
  await t.pumpAndSettle();
  await t.tap(find.byKey(const ValueKey('goal-amount-save')));
  await t.pumpAndSettle();
}

/// Taps [action] in the open confirm dialog.
Future<void> _confirm(WidgetTester t, String action) async {
  await t.tap(
    find.descendant(of: find.byType(AlertDialog), matching: find.text(action)),
  );
  await t.pumpAndSettle();
}

Future<List<MoneyGoal>> _goals(WidgetTester t, MeskDb db) async =>
    (await t.runAsync(() => MoneyGoalsRepo(db).all()))!;

void main() {
  testWidgets('Yastık comes first, with months, mertebe and what is left to '
      'the next one', (t) async {
    await _openGoals(t);
    // 30.000 ÷ 27.000 (60 % of the salary) = 1,1 months.
    expect(find.text('1,1 ay · Kese'), findsOneWidget);
    // Sandık at 3 × 27.000 = 81.000.
    expect(find.text("Sandık'a 51.000 ₺ kaldı"), findsOneWidget);
    // Yastık's id is made at setup: compare the headings.
    expect(
      t.getTopLeft(find.text('Yastık')).dy,
      lessThan(t.getTopLeft(find.text('Bilgisayar')).dy),
    );
  });

  testWidgets('a dated goal: balance / target and "Ayda 4.400 ₺ gerekir"', (
    t,
  ) async {
    await _openGoals(t);
    expect(_text(t, 'goal-balance-pc'), '18.000 ₺ / 40.000 ₺ · %45');
    // 22.000 left over the paydays 15 Dec … 15 Apr (5).
    expect(find.text('Ayda 4.400 ₺ gerekir'), findsOneWidget);
  });

  testWidgets('a dated goal whose allocation differs shows both figures', (
    t,
  ) async {
    await _openGoals(t, pcMonthlyKurus: 300000);
    expect(
      find.text(
        'Ayda 3.000 ₺ ayırıyorsun · tarihe yetişmek için 4.400 ₺ gerekir',
      ),
      findsOneWidget,
    );
    expect(find.text('Ayda 4.400 ₺ gerekir'), findsNothing);
  });

  testWidgets('an undated goal: "Ayda X ile → Ay Yıl"; the slider saves the '
      'allocation', (t) async {
    final db = await _openGoals(t);
    // 8.000 left at 2.000 a month: 4 months from 21 Nov.
    expect(find.text('Ayda 2.000 ₺ ile → Mart 2027'), findsOneWidget);
    final slider = find.byKey(const ValueKey('goal-slider-tatil'));
    await t.ensureVisible(slider);
    await t.pumpAndSettle();
    // The slider runs to the 8.000 left; dragged to its end, all of it.
    await t.drag(slider, const Offset(600, 0));
    await t.pumpAndSettle();
    final tatil = (await _goals(t, db)).singleWhere((g) => g.id == 'tatil');
    expect(tatil.monthlyKurus, 800000);
    expect(find.text('Ayda 8.000 ₺ ile → Aralık 2026'), findsOneWidget);
  });

  testWidgets('Kenara koy 3.000 lowers Kalan by 3.000 ₺ and raises the '
      'balance', (t) async {
    await _openGoals(t);
    await _move(t, 'put', 'pc', '3.000');
    expect(_text(t, 'goal-balance-pc'), '21.000 ₺ / 40.000 ₺ · %53');
    t.container().read(routerProvider).go('/kese');
    await t.pumpAndSettle();
    expect(_text(t, 'kese-kalan'), '9.000 ₺');
    expect(find.text('Kenara koy'), findsOneWidget);
  });

  testWidgets('Hedeften çek raises Kalan; more than the balance is refused', (
    t,
  ) async {
    await _openGoals(t);
    await tapVisible(t, find.byKey(const ValueKey('goal-withdraw-tatil')));
    await t.enterText(find.byKey(const ValueKey('goal-amount')), '12.500');
    await t.pumpAndSettle();
    final save = t.widget<FilledButton>(
      find.descendant(
        of: find.byKey(const ValueKey('goal-amount-save')),
        matching: find.byType(FilledButton),
      ),
    );
    expect(save.onPressed, isNull);
    expect(find.text('Hedefte 12.000 ₺ var.'), findsOneWidget);
    await t.enterText(find.byKey(const ValueKey('goal-amount')), '2.000');
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('goal-amount-save')));
    await t.pumpAndSettle();
    expect(_text(t, 'goal-balance-tatil'), '10.000 ₺ / 20.000 ₺ · %50');
    t.container().read(routerProvider).go('/kese');
    await t.pumpAndSettle();
    expect(_text(t, 'kese-kalan'), '14.000 ₺');
  });

  testWidgets('Hedeften öde: an expense paid from the goal, Kalan unchanged', (
    t,
  ) async {
    final db = await _openGoals(t);
    await tapVisible(t, find.byKey(const ValueKey('goal-pay-pc')));
    await t.enterText(find.byKey(const ValueKey('goal-amount')), '5.000');
    await t.tap(find.widgetWithText(ChoiceChip, 'Keyif'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('goal-amount-save')));
    await t.pumpAndSettle();
    expect(_text(t, 'goal-balance-pc'), '13.000 ₺ / 40.000 ₺ · %33');
    final paid = (await t.runAsync(() => MoneyRecordsRepo(db).all()))!
        .where((r) => r.kind == MoneyKind.expense)
        .single;
    expect(paid.goalId, 'pc');
    expect(paid.expenseCategory, ExpenseCategory.keyif);
    expect(paid.note, 'Bilgisayar');
    t.container().read(routerProvider).go('/kese');
    await t.pumpAndSettle();
    expect(_text(t, 'kese-kalan'), '12.000 ₺');
    expect(find.text('hedeften'), findsOneWidget);
  });

  testWidgets('reaching the target queues one moneyGoal celebration', (
    t,
  ) async {
    await _openGoals(t);
    await _move(t, 'put', 'tatil', '8.000');
    final queued = t.container().read(celebrationQueueProvider);
    expect(queued, hasLength(1));
    expect(queued.single.kind, CelebrationKind.moneyGoal);
    expect(queued.single.goalId, 'tatil');
    expect(queued.single.detail, 'Tatil · 20.000 ₺');
    await t.tap(find.text('Devam'));
    await t.pumpAndSettle();
    expect(t.container().read(celebrationQueueProvider), isEmpty);

    // Reached: listed apart, with Arşivle. More money celebrates nothing.
    expect(find.byKey(const ValueKey('goal-archive-tatil')), findsOneWidget);
    await _move(t, 'put', 'tatil', '500');
    expect(t.container().read(celebrationQueueProvider), isEmpty);
  });

  testWidgets('reached goals come after the active ones; Arşivle hides one', (
    t,
  ) async {
    final db = await _openGoals(t, withReached: true);
    final bisiklet = find.byKey(const ValueKey('goal-card-bisiklet'));
    await t.ensureVisible(bisiklet);
    await t.pumpAndSettle();
    double top(String id) => t.getTopLeft(find.byKey(ValueKey(id))).dy;
    expect(top('goal-card-bisiklet'), greaterThan(top('goal-card-tatil')));
    expect(top('goal-card-tatil'), greaterThan(top('goal-card-pc')));
    expect(find.byKey(const ValueKey('goal-archive-pc')), findsNothing);

    // Holding 15.000 ₺: Arşivle asks first and names the balance.
    await tapVisible(t, find.byKey(const ValueKey('goal-archive-bisiklet')));
    expect(find.textContaining('Hedefte 15.000 ₺ var.'), findsOneWidget);
    await _confirm(t, 'Vazgeç');
    expect(bisiklet, findsOneWidget);
    await tapVisible(t, find.byKey(const ValueKey('goal-archive-bisiklet')));
    await _confirm(t, 'Arşivle');
    expect(bisiklet, findsNothing);
    expect(
      (await _goals(t, db)).singleWhere((g) => g.id == 'bisiklet').archived,
      isTrue,
    );

    // The collapsed Arşiv lists it, with Arşivden çıkar.
    expect(find.text('Bisiklet'), findsNothing);
    await tapVisible(t, find.byKey(const ValueKey('goals-archive-toggle')));
    expect(find.text('Bisiklet'), findsOneWidget);
    await tapVisible(t, find.byKey(const ValueKey('goal-unarchive-bisiklet')));
    expect(
      (await _goals(t, db)).singleWhere((g) => g.id == 'bisiklet').archived,
      isFalse,
    );
    expect(bisiklet, findsOneWidget);
    expect(find.byKey(const ValueKey('goals-archive-toggle')), findsNothing);
  });

  testWidgets('Hedeften öde on a reached goal keeps it in Erişilenler (Y19)', (
    t,
  ) async {
    await _openGoals(t, withReached: true);
    await tapVisible(t, find.byKey(const ValueKey('goal-pay-bisiklet')));
    await t.enterText(find.byKey(const ValueKey('goal-amount')), '15.000');
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('goal-amount-save')));
    await t.pumpAndSettle();
    expect(_text(t, 'goal-balance-bisiklet'), '0 ₺ / 15.000 ₺ · %0');
    expect(find.byKey(const ValueKey('goal-murat-bisiklet')), findsOneWidget);
    expect(find.byKey(const ValueKey('goal-archive-bisiklet')), findsOneWidget);
    double top(String id) => t.getTopLeft(find.byKey(ValueKey(id))).dy;
    expect(top('goal-card-bisiklet'), greaterThan(top('goal-card-tatil')));
    expect(find.byKey(const ValueKey('goal-slider-bisiklet')), findsNothing);
  });

  testWidgets('an overdue dated goal says "Tarih geçti"; its date can still '
      'be moved (Y22)', (t) async {
    final db = await openTestDb(
      t,
      seed: (db) async {
        await seedKeseGoals()(db);
        await MoneyGoalsRepo(db).put(
          const MoneyGoal(
            id: 'eski',
            name: 'Eski hedef',
            targetKurus: 1000000,
            deadline: LocalDay(2026, 10, 1),
            createdDay: LocalDay(2026, 9, 1),
          ),
        );
      },
    );
    await pumpMeskApp(t, db, '/kese');
    await pushRoute(t, '/kese/hedefler');
    await t.ensureVisible(find.byKey(const ValueKey('goal-card-eski')));
    await t.pumpAndSettle();
    expect(find.text('Tarih geçti'), findsOneWidget);
    expect(find.text('Ayda 10.000 ₺ gerekir'), findsNothing);

    await pushRoute(t, '/kese/hedef/eski');
    await tapVisible(t, find.byKey(const ValueKey('goal-date')));
    expect(t.takeException(), isNull);
    expect(find.byType(DatePickerDialog), findsOneWidget);
  });

  testWidgets('the entry sheet refuses a goal record edit that would '
      'overdraw the goal (Y20)', (t) async {
    final db = await _openGoals(t);
    await _move(t, 'withdraw', 'tatil', '2.000');
    t.container().read(routerProvider).go('/kese');
    await t.pumpAndSettle();
    await tapVisible(t, find.text('Hedeften çek'));
    await t.enterText(find.byKey(const ValueKey('money-amount')), '20.000');
    await t.pumpAndSettle();
    expect(find.text('Hedefte bu kadar para yok.'), findsOneWidget);
    final line = t.widget<Text>(find.text('Hedefte bu kadar para yok.'));
    expect(line.style?.color, MeskColors.muted);
    FilledButton save() => t.widget<FilledButton>(
      find.descendant(
        of: find.byKey(const ValueKey('money-save')),
        matching: find.byType(FilledButton),
      ),
    );
    expect(save().onPressed, isNull);
    // All 12.000 ₺ the goal held before is fine.
    await t.enterText(find.byKey(const ValueKey('money-amount')), '12.000');
    await t.pumpAndSettle();
    expect(find.text('Hedefte bu kadar para yok.'), findsNothing);
    await t.tap(find.byKey(const ValueKey('money-save')));
    await t.pumpAndSettle();
    expect(_text(t, 'kese-kalan'), '24.000 ₺');
    final tatil = (await t.runAsync(() => MoneyRecordsRepo(db).all()))!
        .where((r) => r.goalId == 'tatil');
    expect(
      tatil.map((r) => r.amountKurus),
      unorderedEquals([1200000, 1200000]),
    );
  });

  testWidgets('deleting the deposit a payment came from is refused calmly '
      '(Y20)', (t) async {
    final db = await _openGoals(t);
    await _move(t, 'put', 'pc', '3.000');
    await _move(t, 'pay', 'pc', '21.000');
    t.container().read(routerProvider).go('/kese');
    await t.pumpAndSettle();
    await tapVisible(t, find.text('Kenara koy'));
    await t.tap(find.text('Sil'));
    await t.pumpAndSettle();
    await _confirm(t, 'Sil');
    expect(find.text('Hedefte bu kadar para yok.'), findsOneWidget);
    final deposits = (await t.runAsync(() => MoneyRecordsRepo(db).all()))!
        .where((r) => r.kind == MoneyKind.toGoal);
    expect(deposits, hasLength(1));
  });

  group('goal editor', () {
    testWidgets('a new goal: name, icon, target, Elde olan, date; the '
        'monthly figure is pre-filled from the need', (t) async {
      final db = await _openGoals(t);
      await tapVisible(t, find.byKey(const ValueKey('goals-add')));
      expect(currentLocation(t), '/kese/hedef/yeni');
      await _enter(t, 'goal-name', 'Ev');
      await tapVisible(t, find.byKey(const ValueKey('goal-icon-1')));
      await _enter(t, 'goal-target', '50.000');
      await _enter(t, 'goal-opening', '5.000');
      await tapVisible(t, find.byKey(const ValueKey('goal-date')));
      // The date picker: pick 30 Nisan 2027 by typing it.
      // The date picker's own Material icon.
      await t.tap(find.byIcon(Icons.edit_outlined));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField).last, '30.04.2027');
      await t.tap(find.text('Tamam'));
      await t.pumpAndSettle();
      // 45.000 left over the 5 paydays to 30 Apr.
      expect(find.text('9.000'), findsOneWidget);
      await tapVisible(t, find.byKey(const ValueKey('goal-save')));
      expect(currentLocation(t), '/kese/hedefler');

      final ev = (await _goals(t, db)).singleWhere((g) => g.name == 'Ev');
      expect(ev.targetKurus, 5000000);
      expect(ev.deadline, const LocalDay(2027, 4, 30));
      expect(ev.monthlyKurus, 900000);
      expect(ev.icon, goalIcons[1]);
      expect(ev.createdDay, keseSeedDay);
      expect(find.byKey(ValueKey('goal-card-${ev.id}')), findsOneWidget);
      expect(_text(t, 'goal-balance-${ev.id}'), '5.000 ₺ / 50.000 ₺ · %10');
      // Elde olan only fills the goal: a goalOpening, Kalan untouched.
      final opening = (await t.runAsync(() => MoneyRecordsRepo(db).all()))!
          .singleWhere((r) => r.goalId == ev.id);
      expect(opening.kind, MoneyKind.goalOpening);
      expect(opening.amountKurus, 500000);
      t.container().read(routerProvider).go('/kese');
      await t.pumpAndSettle();
      expect(_text(t, 'kese-kalan'), '12.000 ₺');
    });

    testWidgets('a dated goal without an allocation opens with the need '
        'pre-filled; Elde olan is only for a new goal (Y22, Y18)', (t) async {
      await _openGoals(t);
      await pushRoute(t, '/kese/hedef/pc');
      expect(find.text('4.400'), findsOneWidget);
      expect(find.byKey(const ValueKey('goal-opening')), findsNothing);
    });

    testWidgets('Kaydet waits for a name and a target', (t) async {
      await _openGoals(t);
      await pushRoute(t, '/kese/hedef/yeni');
      FilledButton save() => t.widget<FilledButton>(
        find.descendant(
          of: find.byKey(const ValueKey('goal-save')),
          matching: find.byType(FilledButton),
        ),
      );
      expect(save().onPressed, isNull);
      await _enter(t, 'goal-name', 'Ev');
      expect(save().onPressed, isNull);
      await _enter(t, 'goal-target', 'abc');
      expect(save().onPressed, isNull);
      await _enter(t, 'goal-target', '50.000');
      expect(save().onPressed, isNotNull);
    });

    testWidgets('tapping a card edits the goal; Yastık edits only its '
        'monthly figure', (t) async {
      final db = await _openGoals(t);
      await tapVisible(t, find.text('Tatil'));
      expect(currentLocation(t), '/kese/hedef/tatil');
      expect(find.text('20.000'), findsOneWidget);
      await _enter(t, 'goal-monthly', '2.500');
      await tapVisible(t, find.byKey(const ValueKey('goal-save')));
      expect(
        (await _goals(t, db)).singleWhere((g) => g.id == 'tatil').monthlyKurus,
        250000,
      );

      await tapVisible(t, find.text('Yastık'));
      expect(find.byKey(const ValueKey('goal-name')), findsNothing);
      expect(find.byKey(const ValueKey('goal-target')), findsNothing);
      await _enter(t, 'goal-monthly', '1.000');
      await tapVisible(t, find.byKey(const ValueKey('goal-save')));
      expect(
        (await _goals(t, db)).singleWhere((g) => g.isYastik).monthlyKurus,
        100000,
      );
    });

    testWidgets('a goal with records is archived, one without is deleted', (
      t,
    ) async {
      final db = await _openGoals(t);
      await pushRoute(t, '/kese/hedef/pc');
      expect(find.text('Sil'), findsNothing);
      await tapVisible(t, find.text('Arşivle'));
      expect(find.textContaining('Hedefte 18.000 ₺ var.'), findsOneWidget);
      await _confirm(t, 'Arşivle');
      expect(
        (await _goals(t, db)).singleWhere((g) => g.id == 'pc').archived,
        isTrue,
      );
      expect(find.byKey(const ValueKey('goal-card-pc')), findsNothing);

      await t.runAsync(
        () => MoneyGoalsRepo(db).put(
          const MoneyGoal(
            id: 'bos',
            name: 'Boş hedef',
            targetKurus: 100000,
            createdDay: keseSeedDay,
          ),
        ),
      );
      await pushRoute(t, '/kese/hedef/bos');
      await tapVisible(t, find.text('Sil'));
      expect(find.byType(AlertDialog), findsOneWidget);
      await _confirm(t, 'Sil');
      expect((await _goals(t, db)).where((g) => g.id == 'bos'), isEmpty);
    });

    testWidgets('editor at text scale 1.3 keeps its inputs while scrolling', (
      t,
    ) async {
      t.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      await _openGoals(t);
      await pushRoute(t, '/kese/hedef/yeni');
      setPhoneView(t, height: 600);
      await t.pumpAndSettle();
      await _enter(t, 'goal-name', 'Ev');
      await _enter(t, 'goal-target', '50.000');
      expect(t.takeException(), isNull);
      await t.drag(find.byType(Scrollable).first, const Offset(0, -3000));
      await t.pumpAndSettle();
      await t.drag(find.byType(Scrollable).first, const Offset(0, 3000));
      await t.pumpAndSettle();
      expect(find.text('Ev'), findsOneWidget);
      expect(find.text('50.000'), findsOneWidget);
    });
  });

  group('Muradına erdin', () {
    testWidgets('the card names the goal and the day it was reached; Paylaş '
        'hands a PNG to the sharer', (t) async {
      final db = await openTestDb(t, seed: seedKeseGoals(withReached: true));
      final sharer = _FakeSharer();
      await pumpMeskApp(
        t,
        db,
        '/kese',
        overrides: [certificateSharerProvider.overrideWithValue(sharer)],
      );
      await pushRoute(t, '/kese/murat/bisiklet');
      expect(find.text('Muradına erdin'), findsOneWidget);
      expect(find.text('Bisiklet'), findsOneWidget);
      expect(find.text('15.000 ₺'), findsOneWidget);
      expect(find.text('21 Kasım 2026'), findsOneWidget);

      await t.tap(find.byKey(const ValueKey('murat-share')));
      for (var i = 0; i < 100 && !sharer.shared.isCompleted; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await t.pump();
      }
      final bytes = await sharer.shared.future;
      expect(bytes.sublist(0, 4), [0x89, 0x50, 0x4E, 0x47]);
    });

    testWidgets('a reached goal links to its card', (t) async {
      await _openGoals(t, withReached: true);
      await tapVisible(t, find.byKey(const ValueKey('goal-murat-bisiklet')));
      expect(currentLocation(t), '/kese/murat/bisiklet');
    });

    testWidgets('an unknown or unreached goal has no card', (t) async {
      await _openGoals(t);
      await pushRoute(t, '/kese/murat/yok');
      expect(find.text('Hedef bulunamadı.'), findsOneWidget);
      expect(find.byKey(const ValueKey('murat-share')), findsNothing);
      await pushRoute(t, '/kese/murat/tatil');
      expect(find.text('Bu hedefe henüz erişilmedi.'), findsOneWidget);
      expect(find.byKey(const ValueKey('murat-share')), findsNothing);
    });
  });

  testWidgets('text scale 1.3 on 390 px: no overflow', (t) async {
    t.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await _openGoals(t, withReached: true, pcMonthlyKurus: 300000);
    expect(t.takeException(), isNull);
    await t.drag(find.byType(Scrollable).first, const Offset(0, -3000));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    await tapVisible(t, find.byKey(const ValueKey('goal-pay-bisiklet')));
    expect(t.takeException(), isNull);
    Navigator.of(t.element(find.byKey(const ValueKey('goal-amount')))).pop();
    await t.pumpAndSettle();
    await pushRoute(t, '/kese/murat/bisiklet');
    expect(t.takeException(), isNull);
  });

  group('goldens', () {
    testWidgets('kese_goals', (t) async {
      final db = await openTestDb(
        t,
        seed: seedKeseGoals(withReached: true, pcMonthlyKurus: 300000),
      );
      await pumpPhone(
        t,
        const MoneyGoalsScreen(),
        overrides: appOverrides(db, demoClock()),
        height: 1250,
      );
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await t.pumpAndSettle();
      await expectGolden(t, 'kese_goals');
    }, tags: 'golden');

    testWidgets('murat_card', (t) async {
      final db = await openTestDb(t, seed: seedKeseGoals(withReached: true));
      await pumpPhone(
        t,
        const MuratScreen(goalId: 'bisiklet'),
        overrides: appOverrides(db, demoClock()),
      );
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await t.pumpAndSettle();
      await expectGolden(t, 'murat_card');
    }, tags: 'golden');
  });
}
