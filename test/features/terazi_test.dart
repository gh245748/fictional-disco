import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mesk/data/db.dart';
import 'package:mesk/data/money_repos.dart';
import 'package:mesk/domain/day.dart';
import 'package:mesk/domain/finance/money.dart';
import 'package:mesk/features/kese/terazi_screen.dart';

import '../support/app_harness.dart';
import '../support/demo_data.dart';
import '../support/golden.dart';
import '../support/kese_seed.dart';

Future<void> _enter(WidgetTester t, String key, String text) async {
  final f = find.byKey(ValueKey(key));
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.enterText(f, text);
  await t.pumpAndSettle();
}

/// Kese with goals, at Terazi (pushed above Kese).
Future<MeskDb> _openTerazi(
  WidgetTester t, {
  bool withBought = false,
  int pcMonthlyKurus = 0,
}) async {
  final db = await openTestDb(
    t,
    seed: seedKeseGoals(withBought: withBought, pcMonthlyKurus: pcMonthlyKurus),
  );
  await pumpMeskApp(t, db, '/kese');
  await pushRoute(t, '/kese/terazi');
  return db;
}

Future<void> _weigh(
  WidgetTester t, {
  String name = 'Kablosuz kulaklık',
  String price = '2.400',
}) async {
  await _enter(t, 'terazi-name', name);
  await _enter(t, 'terazi-price', price);
}

MoneyGoal _goal(
  String id, {
  int? target,
  int monthly = 0,
  bool yastik = false,
  bool archived = false,
}) => MoneyGoal(
  id: id,
  name: id,
  targetKurus: target,
  monthlyKurus: monthly,
  isYastik: yastik,
  archived: archived,
  createdDay: const LocalDay(2026, 1, 1),
);

void main() {
  group('teraziNearestGoal', () {
    const today = LocalDay(2026, 11, 21);
    MoneyRecord opening(String goalId, int kurus) => keseRecord(
      'open-$goalId',
      MoneyKind.goalOpening,
      kurus,
      goalId: goalId,
    );

    test('the active non-Yastık goal with the earliest projected date', () {
      final goals = [
        _goal('yastik', yastik: true, monthly: 500000),
        // 30.000 left at 3.000 → 10 months.
        _goal('ev', target: 3000000, monthly: 300000),
        // 8.000 left at 2.000 → 4 months.
        _goal('tatil', target: 1000000, monthly: 200000),
        // No allocation: no projected date.
        _goal('araba', target: 100000),
        // Reached and archived goals are not active.
        _goal('bisiklet', target: 100000, monthly: 900000),
        _goal('eski', target: 9000000, monthly: 9000000, archived: true),
      ];
      final records = [
        opening('tatil', 200000),
        opening('bisiklet', 100000),
        // Bisiklet was bought from its money: still reached (Y19).
        keseRecord(
          'buy-bisiklet',
          MoneyKind.expense,
          100000,
          goalId: 'bisiklet',
          expense: ExpenseCategory.keyif,
        ),
      ];
      expect(teraziNearestGoal(goals, records, today), (
        name: 'tatil',
        monthlyKurus: 200000,
      ));
    });

    test('falls back to Yastık when its allocation is above 0', () {
      final yastik = _goal('yastik', yastik: true, monthly: 500000);
      expect(teraziNearestGoal([yastik, _goal('ev', target: 100)], [], today), (
        name: 'yastik',
        monthlyKurus: 500000,
      ));
      expect(
        teraziNearestGoal([_goal('yastik', yastik: true)], [], today),
        isNull,
      );
    });
  });

  testWidgets('results wait for a price, then keep the last one while it '
      'is mid-typing (Y22)', (t) async {
    await _openTerazi(t);
    await _enter(t, 'terazi-name', 'Kulaklık');
    expect(find.byKey(const ValueKey('terazi-verdict')), findsNothing);
    expect(find.textContaining('saatlik emeğin'), findsNothing);
    await _enter(t, 'terazi-price', '2.4');
    expect(find.byKey(const ValueKey('terazi-verdict')), findsNothing);
    await _enter(t, 'terazi-price', '2.400');
    expect(find.byKey(const ValueKey('terazi-verdict')), findsOneWidget);
    expect(find.text('12 saatlik emeğin'), findsOneWidget);
    // "2.40" on the way to "2.400,50": the 2.400 result stays.
    await _enter(t, 'terazi-price', '2.40');
    expect(find.text('12 saatlik emeğin'), findsOneWidget);
    // The buttons still wait for a price that reads.
    final buy = t.widget<FilledButton>(
      find.descendant(
        of: find.byKey(const ValueKey('terazi-buy')),
        matching: find.byType(FilledButton),
      ),
    );
    expect(buy.onPressed, isNull);
    await _enter(t, 'terazi-price', '');
    expect(find.byKey(const ValueKey('terazi-verdict')), findsNothing);
  });

  testWidgets('a Heves item says Bekle: "Hevesler 48 saat bekler."', (t) async {
    await _openTerazi(t);
    await _weigh(t);
    await tapVisible(t, find.widgetWithText(ChoiceChip, 'Heves'));
    expect(
      t.widget<Text>(find.byKey(const ValueKey('terazi-verdict'))).data,
      'Bekle',
    );
    expect(find.text('Hevesler 48 saat bekler.'), findsOneWidget);
  });

  testWidgets('a seen price of 1.950 for a 2.400 item: %23 pahalı', (t) async {
    await _openTerazi(t);
    await _weigh(t);
    await tapVisible(t, find.text('+ fiyat ekle'));
    await _enter(t, 'terazi-seen-0', '1.950');
    expect(find.text('Gördüğün en ucuz fiyattan %23 pahalı'), findsOneWidget);
    expect(find.text('Daha ucuzunu görmüştün.'), findsOneWidget);

    // Seen higher elsewhere: this price is the cheapest.
    await _enter(t, 'terazi-seen-0', '2.500');
    expect(find.text('Gördüğün en ucuz fiyat bu'), findsOneWidget);
    expect(find.textContaining('pahalı'), findsNothing);
  });

  testWidgets('emek, kullanım başı, geçen sefer and hedef etkisi', (t) async {
    await _openTerazi(t, withBought: true);
    await _weigh(t);
    await tapVisible(t, find.widgetWithText(ChoiceChip, 'Haftada'));
    // 2.400 ÷ (45.000 ÷ 225) = 12 hours.
    expect(find.text('12 saatlik emeğin'), findsOneWidget);
    // 2.400 ÷ 52 = 46,15 → ~46 ₺.
    expect(find.text('kullanım başı ~46 ₺ (1 yıl)'), findsOneWidget);
    expect(find.text('Geçen sefer 2.100 ₺ ödemiştin'), findsOneWidget);
    // Tatil, 2.000 ₺ a month: 2.400 ÷ 2.000 × 52 / 12 = 5,2 → 6 weeks.
    expect(find.text('Bu, Tatil hedefini ~6 hafta geciktirir'), findsOneWidget);

    await tapVisible(t, find.widgetWithText(ChoiceChip, 'Her gün'));
    // 2.400 ÷ 365 = 6,58 ₺: kuruş kept below 10 ₺.
    expect(find.text('kullanım başı ~6,58 ₺ (1 yıl)'), findsOneWidget);

    // Under half a week the delay line is hidden: 50 ÷ 2.000 × 52/12 ≈ 0,1.
    await _enter(t, 'terazi-price', '50');
    expect(find.textContaining('geciktirir'), findsNothing);
    // One decimal under 10 hours: 50 ÷ 200 = 0,25 → 0,3.
    expect(find.text('0,3 saatlik emeğin'), findsOneWidget);
  });

  testWidgets('the nearer goal wins the delay line', (t) async {
    // Bilgisayar at 30.000 ₺ a month: 22.000 left → 1 month, before Tatil.
    await _openTerazi(t, pcMonthlyKurus: 3000000);
    await _weigh(t);
    // 2.400 ÷ 30.000 × 52/12 = 0,35 < 0,5: hidden.
    expect(find.textContaining('geciktirir'), findsNothing);
    await _enter(t, 'terazi-price', '24.000');
    // 24.000 ÷ 30.000 × 52/12 = 3,47 → 4 weeks.
    expect(
      find.text('Bu, Bilgisayar hedefini ~4 hafta geciktirir'),
      findsOneWidget,
    );
  });

  testWidgets('the action buttons wait for a name and a price', (t) async {
    await _openTerazi(t);
    FilledButton buy() => t.widget<FilledButton>(
      find.descendant(
        of: find.byKey(const ValueKey('terazi-buy')),
        matching: find.byType(FilledButton),
      ),
    );
    expect(buy().onPressed, isNull);
    await _enter(t, 'terazi-price', '2.400');
    expect(buy().onPressed, isNull, reason: 'no name');
    await _enter(t, 'terazi-name', 'Kulaklık');
    expect(buy().onPressed, isNotNull);
  });

  testWidgets('Al books a Keyif expense linked to the item', (t) async {
    final db = await _openTerazi(t);
    await _weigh(t);
    await tapVisible(t, find.byKey(const ValueKey('terazi-buy')));
    expect(currentLocation(t), '/kese');
    final expense = (await t.runAsync(() => MoneyRecordsRepo(db).all()))!
        .where((r) => r.kind == MoneyKind.expense)
        .single;
    expect(expense.amountKurus, 240000);
    expect(expense.expenseCategory, ExpenseCategory.keyif);
    expect(expense.note, 'Kablosuz kulaklık');
    final item = (await t.runAsync(() => TeraziRepo(db).all()))!.single;
    expect(item.status, TeraziStatus.bought);
    expect(expense.teraziItemId, item.id);
    expect(item.recordId, expense.id);
    expect(
      t.widget<Text>(find.byKey(const ValueKey('kese-giden'))).data,
      '2.400 ₺',
    );
  });

  testWidgets('İhtiyaç bought through Terazi is an İhtiyaç expense', (t) async {
    final db = await _openTerazi(t);
    await _weigh(t, name: 'Kışlık mont', price: '3.000');
    await tapVisible(t, find.widgetWithText(ChoiceChip, 'İhtiyaç'));
    expect(
      t.widget<Text>(find.byKey(const ValueKey('terazi-verdict'))).data,
      'Değer',
    );
    await tapVisible(t, find.byKey(const ValueKey('terazi-buy')));
    final expense = (await t.runAsync(() => MoneyRecordsRepo(db).all()))!
        .where((r) => r.kind == MoneyKind.expense)
        .single;
    expect(expense.expenseCategory, ExpenseCategory.ihtiyac);
  });

  testWidgets('Vazgeç keeps the item as given up: its price is Kurtarılan', (
    t,
  ) async {
    final db = await _openTerazi(t);
    await _weigh(t);
    await tapVisible(t, find.byKey(const ValueKey('terazi-give-up')));
    expect(currentLocation(t), '/kese');
    final item = (await t.runAsync(() => TeraziRepo(db).all()))!.single;
    expect(item.status, TeraziStatus.givenUp);
    expect(item.priceKurus, 240000);
    // Decided in the open period (21 Nov – 14 Dec), so it counts there.
    expect(item.decidedAt, demoClock().nowUtc());
    final records = (await t.runAsync(() => MoneyRecordsRepo(db).all()))!;
    expect(records.where((r) => r.kind == MoneyKind.expense), isEmpty);
  });

  testWidgets('Bekleme listesine koy lists the item on Kese for 48 hours', (
    t,
  ) async {
    final db = await _openTerazi(t);
    await _weigh(t);
    await tapVisible(t, find.byKey(const ValueKey('terazi-wait')));
    expect(currentLocation(t), '/kese');
    await t.scrollUntilVisible(
      find.text('Kablosuz kulaklık'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Bekleme listesi'), findsOneWidget);
    expect(find.text('48 saat sonra sorarım'), findsOneWidget);
    final item = (await t.runAsync(() => TeraziRepo(db).all()))!.single;
    expect(item.status, TeraziStatus.waiting);
  });

  testWidgets('seen prices are kept with the item', (t) async {
    final db = await _openTerazi(t);
    await _weigh(t);
    await tapVisible(t, find.text('+ fiyat ekle'));
    await _enter(t, 'terazi-seen-0', '1.950');
    await tapVisible(t, find.text('+ fiyat ekle'));
    await _enter(t, 'terazi-seen-1', '2.4');
    await tapVisible(t, find.byKey(const ValueKey('terazi-give-up')));
    final item = (await t.runAsync(() => TeraziRepo(db).all()))!.single;
    expect(item.seenPricesKurus, [195000]);
  });

  testWidgets('text scale 1.3 on 390 px: no overflow, inputs survive '
      'scrolling', (t) async {
    t.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await _openTerazi(t, withBought: true);
    setPhoneView(t, height: 600);
    await t.pumpAndSettle();
    await _weigh(t);
    await tapVisible(t, find.text('+ fiyat ekle'));
    await _enter(t, 'terazi-seen-0', '1.950');
    expect(t.takeException(), isNull);
    await t.drag(find.byType(Scrollable).first, const Offset(0, -3000));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    await t.drag(find.byType(Scrollable).first, const Offset(0, 3000));
    await t.pumpAndSettle();
    expect(find.text('Kablosuz kulaklık'), findsOneWidget);
    expect(find.text('2.400'), findsOneWidget);
    expect(find.text('1.950'), findsOneWidget);
    for (var i = 1; i <= 5; i++) {
      final size = t.getSize(find.byKey(ValueKey('terazi-benefit-$i')));
      expect(size.height, greaterThanOrEqualTo(44));
      expect(size.width, greaterThanOrEqualTo(44));
    }
  });

  testWidgets('terazi', (t) async {
    final db = await openTestDb(t, seed: seedKeseGoals(withBought: true));
    await pumpPhone(
      t,
      const TeraziScreen(),
      overrides: appOverrides(db, demoClock()),
      height: 1150,
    );
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await t.pumpAndSettle();
    await _weigh(t);
    await t.tap(find.widgetWithText(ChoiceChip, 'Haftada'));
    await t.tap(find.byKey(const ValueKey('terazi-benefit-4')));
    await t.pumpAndSettle();
    await t.tap(find.text('+ fiyat ekle'));
    await t.pumpAndSettle();
    await _enter(t, 'terazi-seen-0', '1.950');
    FocusManager.instance.primaryFocus?.unfocus();
    await t.pumpAndSettle();
    await expectGolden(t, 'terazi');
  }, tags: 'golden');
}
