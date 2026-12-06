import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mesk/data/db.dart';
import 'package:mesk/data/money_repos.dart';
import 'package:mesk/domain/day.dart';
import 'package:mesk/domain/finance/money.dart';
import 'package:mesk/features/kese/karne_screen.dart';
import 'package:mesk/features/kese/kese_providers.dart';

import '../support/app_harness.dart';
import '../support/demo_data.dart';
import '../support/golden.dart';

const _oct15 = LocalDay(2026, 10, 15);

MoneyRecord _rec(
  String id,
  MoneyKind kind,
  int kurus,
  LocalDay day, {
  String? note,
  IncomeCategory? income,
  ExpenseCategory? expense,
  String? goalId,
  RegretAnswer? regret,
}) => MoneyRecord(
  id: id,
  kind: kind,
  amountKurus: kurus,
  day: day,
  note: note,
  incomeCategory: income,
  expenseCategory: expense,
  goalId: goalId,
  regret: regret,
  createdAt: DateTime.utc(day.year, day.month, day.day, 9),
);

/// Kese set up on 15 Oct with that day's 40.000 ₺ salary; the next salary
/// on 14 Nov closes the period 15 Oct – 13 Nov:
/// - Giden 30.000 ₺ (Kira 15.000, Market 10.000, Kulaklık 5.000), so
///   Biriken 10.000 ₺ = 25 %; 2.000 ₺ of it went to Yastık;
/// - Yastık 32.000 ₺ at close over 25.000 ₺ of essentials: 1,2 ay, Kese;
/// - a 3.500 ₺ Saat given up on 20 Oct;
/// - [hardMonth]: another 15.000 ₺ Keyif, so Biriken is −5.000 ₺;
/// - [answered]: Kulaklık's regret check answered Evet;
/// - [devir]: the 40.000 ₺ of 15 Oct is a setup Devir, not a Maaş, so the
///   first period is the setup period.
Future<void> Function(MeskDb) _seed({
  bool hardMonth = false,
  bool answered = false,
  bool devir = false,
}) => (db) async {
  await seedDemo(db);
  await MoneyMetaRepo(db).putSettings(
    const KeseSettings(netSalaryKurus: 4000000, payday: 15, setupDay: _oct15),
  );
  await MoneyGoalsRepo(db).put(
    const MoneyGoal(
      id: 'yastik',
      name: 'Yastık',
      isYastik: true,
      createdDay: _oct15,
    ),
  );
  final records = MoneyRecordsRepo(db);
  for (final r in [
    _rec(
      'maas-eki',
      MoneyKind.income,
      4000000,
      _oct15,
      income: devir ? IncomeCategory.devir : IncomeCategory.maas,
    ),
    _rec(
      'yastik-open',
      MoneyKind.goalOpening,
      3000000,
      _oct15,
      goalId: 'yastik',
    ),
    _rec('kenara', MoneyKind.toGoal, 200000, _oct15, goalId: 'yastik'),
    _rec(
      'kira',
      MoneyKind.expense,
      1500000,
      const LocalDay(2026, 10, 16),
      note: 'Kira',
      expense: ExpenseCategory.sabit,
    ),
    _rec(
      'market',
      MoneyKind.expense,
      1000000,
      const LocalDay(2026, 10, 20),
      note: 'Market',
      expense: ExpenseCategory.ihtiyac,
    ),
    _rec(
      'kulaklik',
      MoneyKind.expense,
      500000,
      const LocalDay(2026, 10, 25),
      note: 'Kulaklık',
      expense: ExpenseCategory.keyif,
      regret: answered ? RegretAnswer.evet : null,
    ),
    if (hardMonth)
      _rec(
        'tatil',
        MoneyKind.expense,
        1500000,
        const LocalDay(2026, 11, 1),
        note: 'Tatil',
        expense: ExpenseCategory.keyif,
      ),
    _rec(
      'maas-kas',
      MoneyKind.income,
      4000000,
      const LocalDay(2026, 11, 14),
      income: IncomeCategory.maas,
    ),
  ]) {
    await records.put(r);
  }
  await TeraziRepo(db).put(
    TeraziItem(
      id: 'saat',
      name: 'Saat',
      priceKurus: 350000,
      need: TeraziNeed.heves,
      frequency: TeraziFrequency.nadiren,
      benefit: 2,
      status: TeraziStatus.givenUp,
      decidedAt: DateTime.utc(2026, 10, 20, 9),
    ),
  );
};

String _text(WidgetTester t, String key) =>
    t.widget<Text>(find.byKey(ValueKey(key))).data!;

Future<void> _settleDb(WidgetTester t) async {
  await t.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 50)),
  );
  await t.pumpAndSettle();
}

void main() {
  group('formatBirikenPercent', () {
    test('one decimal with a comma', () {
      expect(formatBirikenPercent(198, 1000), '%19,8');
      expect(formatBirikenPercent(250, 1000), '%25,0');
    });

    test('never contradicts the seal at its boundaries', () {
      // Bereketli from 20 %: 19,96 % is not shown as 20,0.
      expect(formatBirikenPercent(1996, 10000), '%19,9');
      expect(formatBirikenPercent(2000, 10000), '%20,0');
      // Denk up to 1 %, saved above it.
      expect(formatBirikenPercent(100, 10000), '%1,0');
      expect(formatBirikenPercent(104, 10000), '%1,1');
      // Denk down to −1 %, Zor below it.
      expect(formatBirikenPercent(-100, 10000), '%−1,0');
      expect(formatBirikenPercent(-104, 10000), '%−1,1');
      expect(formatBirikenPercent(-96, 10000), '%−1,0');
      expect(formatBirikenPercent(0, 10000), '%0,0');
    });

    test('null without Gelen', () {
      expect(formatBirikenPercent(-500, 0), isNull);
    });
  });

  testWidgets('a 25 % month without regret answers is Bereketli, İsabet "—"', (
    t,
  ) async {
    final db = await openTestDb(t, seed: _seed());
    await pumpMeskApp(t, db, '/kese');
    await pushRoute(t, '/kese/karne/2026-10-15');
    expect(find.text('EKİM KARNESİ'), findsOneWidget);
    expect(find.text('15 Eki – 13 Kas'), findsOneWidget);
    expect(find.text('Bereketli ay'), findsOneWidget);
    expect(_text(t, 'karne-isabet'), '—');
    expect(_text(t, 'karne-biriken'), '10.000 ₺');
    expect(_text(t, 'karne-biriken-percent'), '%25,0');
    expect(_text(t, 'karne-split'), 'hedeflere 2.000 ₺ · artan 8.000 ₺');
    expect(_text(t, 'karne-yastik'), '1,2 ay · Kese');
    expect(_text(t, 'karne-kurtarilan'), '3.500 ₺');
    expect(find.text('1 aydır biriktiriyorsun'), findsOneWidget);
    expect(find.text('Olur; yastık bunun için var.'), findsNothing);
  });

  testWidgets('a Zor ay shows its note and no Seri', (t) async {
    final db = await openTestDb(t, seed: _seed(hardMonth: true));
    await pumpMeskApp(t, db, '/kese');
    await pushRoute(t, '/kese/karne/2026-10-15');
    expect(find.text('Zor ay'), findsOneWidget);
    expect(find.text('Olur; yastık bunun için var.'), findsOneWidget);
    expect(_text(t, 'karne-biriken'), '−5.000 ₺');
    expect(_text(t, 'karne-biriken-percent'), '%−12,5');
    expect(_text(t, 'karne-split'), 'hedeflere 2.000 ₺ · artan −7.000 ₺');
    expect(find.textContaining('aydır biriktiriyorsun'), findsNothing);
  });

  testWidgets('İsabet comes from the answered purchases', (t) async {
    final db = await openTestDb(t, seed: _seed(answered: true));
    await pumpMeskApp(t, db, '/kese');
    await pushRoute(t, '/kese/karne/2026-10-15');
    expect(_text(t, 'karne-isabet'), '%100');
    expect(find.text('Bereketli ay'), findsOneWidget);
  });

  testWidgets('opening a karne marks it seen', (t) async {
    final db = await openTestDb(t, seed: _seed());
    await pumpMeskApp(t, db, '/kese');
    await pushRoute(t, '/kese/karne/2026-10-15');
    await _settleDb(t);
    final meta = (await t.runAsync(() => MoneyMetaRepo(db).meta()))!;
    expect(meta.seenKarnes, {'2026-10-15'});
  });

  testWidgets('Önceki dönemler opens the period, and it the karne', (t) async {
    final db = await openTestDb(t, seed: _seed());
    await pumpMeskApp(t, db, '/kese');
    await pushRoute(t, '/kese/donemler');
    await tapVisible(t, find.text('15 Eki – 13 Kas'));
    await tapVisible(t, find.text('Ay Karnesi'));
    expect(find.text('EKİM KARNESİ'), findsOneWidget);
  });

  testWidgets('an unknown or open period has no karne', (t) async {
    final db = await openTestDb(t, seed: _seed());
    await pumpMeskApp(t, db, '/kese');
    for (final start in ['2026-11-14', '2026-01-01', 'abc']) {
      await pushRoute(t, '/kese/karne/$start');
      expect(find.text('Bu dönemin karnesi yok.'), findsOneWidget);
      Navigator.of(t.element(find.byType(KarneScreen))).pop();
      await t.pumpAndSettle();
    }
    final meta = (await t.runAsync(() => MoneyMetaRepo(db).meta()))!;
    expect(meta.seenKarnes, isEmpty);
  });

  testWidgets('the setup period (opened by a Devir) has no karne', (t) async {
    final db = await openTestDb(t, seed: _seed(devir: true));
    await pumpMeskApp(t, db, '/kese');
    await pushRoute(t, '/kese/karne/2026-10-15');
    expect(find.text('Bu dönemin karnesi yok.'), findsOneWidget);
    expect(find.text('EKİM KARNESİ'), findsNothing);
    final meta = (await t.runAsync(() => MoneyMetaRepo(db).meta()))!;
    expect(meta.seenKarnes, isEmpty);
  });

  testWidgets('a load error shows a calm line, not "no karne"', (t) async {
    final db = await openTestDb(t, seed: _seed());
    await pumpMeskApp(
      t,
      db,
      '/kese',
      overrides: [
        periodsProvider.overrideWithValue(
          const AsyncError(FormatException('x'), StackTrace.empty),
        ),
      ],
    );
    await pushRoute(t, '/kese/karne/2026-10-15');
    expect(find.text('Karne şu an açılamadı.'), findsOneWidget);
    expect(find.text('Bu dönemin karnesi yok.'), findsNothing);
    final meta = (await t.runAsync(() => MoneyMetaRepo(db).meta()))!;
    expect(meta.seenKarnes, isEmpty);
  });

  testWidgets('text scale 1.3 on 390 px: no overflow', (t) async {
    t.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    final db = await openTestDb(t, seed: _seed(hardMonth: true));
    await pumpMeskApp(t, db, '/kese');
    await pushRoute(t, '/kese/karne/2026-10-15');
    expect(t.takeException(), isNull);
    await t.drag(find.byType(Scrollable).first, const Offset(0, -2000));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });

  testWidgets('karne', (t) async {
    final db = await openTestDb(t, seed: _seed(answered: true));
    await pumpPhone(
      t,
      const KarneScreen(start: '2026-10-15'),
      overrides: appOverrides(db, demoClock()),
    );
    await _settleDb(t);
    await expectGolden(t, 'karne');
  }, tags: 'golden');
}
