import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mesk/app/router.dart';
import 'package:mesk/data/db.dart';
import 'package:mesk/data/money_repos.dart';
import 'package:mesk/domain/day.dart';
import 'package:mesk/domain/finance/money.dart';
import 'package:mesk/domain/finance/periods.dart';
import 'package:mesk/features/kese/kese_providers.dart';
import 'package:mesk/features/kese/kese_today_card.dart';
import 'package:mesk/features/settings/kese_settings.dart';
import 'package:mesk/ui/theme.dart';

import '../support/app_harness.dart';
import '../support/demo_data.dart';
import '../support/golden.dart';

const _sep23 = LocalDay(2026, 9, 23);
const _oct23 = LocalDay(2026, 10, 23);
const _today = LocalDay(2026, 11, 21);

MoneyRecord _rec(
  String id,
  MoneyKind kind,
  int kurus,
  LocalDay day, {
  String? note,
  IncomeCategory? income,
  ExpenseCategory? expense,
  String? goalId,
  String? teraziItemId,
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
  teraziItemId: teraziItemId,
  regret: regret,
  createdAt: DateTime.utc(day.year, day.month, day.day, 9),
);

/// Demo data and Kese set up on 23 Sep (payday 23, salary 45.000 ₺):
/// - the first period 23 Sep – 22 Oct, opened by a 10.000 ₺ Maaş on the
///   setup day (so it has a karne), its karne seen, with a 2.400 ₺
///   Kulaklık bought on 10 Oct (its regret check is due);
/// - the salary on 23 Oct opens the current period, which expects the next
///   one on Mon 23 Nov, so on the demo day (Sat 21 Nov) "Maaş yattı mı?" is
///   due;
/// - Yastık (2.000 ₺ a month) and Bilgisayar (3.000 ₺ a month, 10.000 of
///   60.000 ₺);
/// - [snoozed]: the salary card was put off until tomorrow;
/// - [waiting]: a Kahve makinesi whose 48 hours are over.
Future<void> Function(MeskDb) _seed({
  bool snoozed = false,
  bool waiting = false,
  bool karneSeen = true,
}) => (db) async {
  await seedDemo(db);
  final meta = MoneyMetaRepo(db);
  await meta.putSettings(
    const KeseSettings(netSalaryKurus: 4500000, payday: 23, setupDay: _sep23),
  );
  await meta.putMeta(
    KeseMeta(
      seenKarnes: {if (karneSeen) _sep23.toIso()},
      // Bisiklet was celebrated when it was reached.
      celebrated: const {'goal:bisiklet'},
      salarySnoozedUntil: snoozed ? _today.addDays(1) : null,
    ),
  );
  final goals = MoneyGoalsRepo(db);
  await goals.put(
    const MoneyGoal(
      id: 'yastik',
      name: 'Yastık',
      isYastik: true,
      monthlyKurus: 200000,
      createdDay: _sep23,
    ),
  );
  await goals.put(
    const MoneyGoal(
      id: 'pc',
      name: 'Bilgisayar',
      targetKurus: 6000000,
      monthlyKurus: 300000,
      createdDay: _sep23,
    ),
  );
  // Reached (and partly spent since): offers no allocation.
  await goals.put(
    const MoneyGoal(
      id: 'bisiklet',
      name: 'Bisiklet',
      targetKurus: 500000,
      monthlyKurus: 100000,
      createdDay: _sep23,
    ),
  );
  final records = MoneyRecordsRepo(db);
  for (final r in [
    _rec(
      'maas-eyl',
      MoneyKind.income,
      1000000,
      _sep23,
      income: IncomeCategory.maas,
    ),
    _rec('pc-open', MoneyKind.goalOpening, 1000000, _sep23, goalId: 'pc'),
    _rec(
      'bisiklet-open',
      MoneyKind.goalOpening,
      500000,
      _sep23,
      goalId: 'bisiklet',
    ),
    // Reached on 23 Sep, then 900 ₺ of it spent (below the regret
    // threshold): it stays reached.
    _rec(
      'bisiklet-zil',
      MoneyKind.expense,
      90000,
      const LocalDay(2026, 10, 2),
      note: 'Zil',
      expense: ExpenseCategory.ihtiyac,
      goalId: 'bisiklet',
    ),
    _rec(
      'kira-eyl',
      MoneyKind.expense,
      800000,
      const LocalDay(2026, 9, 24),
      note: 'Kira',
      expense: ExpenseCategory.sabit,
    ),
    _rec(
      'kulaklik',
      MoneyKind.expense,
      240000,
      const LocalDay(2026, 10, 10),
      note: 'Kulaklık',
      expense: ExpenseCategory.keyif,
    ),
    _rec(
      'maas-eki',
      MoneyKind.income,
      4500000,
      _oct23,
      income: IncomeCategory.maas,
    ),
    _rec('kenara', MoneyKind.toGoal, 200000, _oct23, goalId: 'yastik'),
    _rec(
      'kira-eki',
      MoneyKind.expense,
      1500000,
      const LocalDay(2026, 10, 24),
      note: 'Kira',
      expense: ExpenseCategory.sabit,
    ),
    _rec(
      'market',
      MoneyKind.expense,
      300000,
      const LocalDay(2026, 11, 1),
      note: 'Market',
      expense: ExpenseCategory.ihtiyac,
    ),
  ]) {
    await records.put(r);
  }
  if (waiting) {
    await TeraziRepo(db).put(
      TeraziItem(
        id: 'kahve',
        name: 'Kahve makinesi',
        priceKurus: 450000,
        need: TeraziNeed.isterim,
        frequency: TeraziFrequency.herGun,
        benefit: 4,
        status: TeraziStatus.waiting,
        decidedAt: DateTime.utc(2026, 11, 18, 9),
        waitUntil: DateTime.utc(2026, 11, 20, 9),
      ),
    );
  }
};

Future<List<MoneyRecord>> _records(WidgetTester t, MeskDb db) async =>
    (await t.runAsync(() => MoneyRecordsRepo(db).all()))!;

/// Lets the database's streams deliver (sembast yields on real timers).
Future<void> _settleDb(WidgetTester t) async {
  await t.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 50)),
  );
  await t.pumpAndSettle();
}

/// Moves the clock and lets the minute timers re-read it.
Future<void> _advance(WidgetTester t, FixedClock clock, Duration d) async {
  clock.advance(d);
  await t.pump(const Duration(minutes: 1));
  await _settleDb(t);
}

void main() {
  group('priority and the salary card', () {
    testWidgets('with a due salary card and a due regret check only "Maaş '
        'yattı mı?" shows; after Yattı the allocations, after "Bu ay değil" '
        'the karne', (t) async {
      final db = await openTestDb(t, seed: _seed());
      await pumpMeskApp(t, db, '/bugun');
      expect(find.text('Maaş yattı mı?'), findsOneWidget);
      expect(find.textContaining('fayda verdi mi?'), findsNothing);
      // The salary, editable.
      expect(find.text('45.000'), findsOneWidget);

      await tapVisible(t, find.byKey(const ValueKey('kese-salary-paid')));
      await _settleDb(t);
      expect(find.text('Maaş yattı mı?'), findsNothing);
      // Active goals with an allocation; Bisiklet, reached and partly spent
      // since, is left out.
      expect(
        find.text('Bu ay hedeflere: Bilgisayar 3.000 ₺ · Yastık 2.000 ₺'),
        findsOneWidget,
      );
      expect(find.textContaining('karnen hazır'), findsNothing);
      final maas = (await _records(t, db)).where(
        (r) => r.incomeCategory == IncomeCategory.maas && r.day == _today,
      );
      expect(maas.single.amountKurus, 4500000);

      await tapVisible(t, find.byKey(const ValueKey('kese-allocate-skip')));
      await _settleDb(t);
      expect(find.textContaining('Bu ay hedeflere'), findsNothing);
      // The period from 23 Oct closed today.
      expect(find.text('Ekim karnen hazır'), findsOneWidget);
      expect(
        (await _records(
          t,
          db,
        )).where((r) => r.kind == MoneyKind.toGoal && r.day == _today),
        isEmpty,
      );
    });

    testWidgets('an edited amount is recorded; Kenara koy records the '
        'allocations', (t) async {
      final db = await openTestDb(t, seed: _seed());
      await pumpMeskApp(t, db, '/bugun');
      await t.enterText(
        find.byKey(const ValueKey('kese-salary-amount')),
        '46.250,50',
      );
      await t.pump();
      await tapVisible(t, find.byKey(const ValueKey('kese-salary-paid')));
      await _settleDb(t);
      await tapVisible(t, find.byKey(const ValueKey('kese-allocate')));
      await _settleDb(t);
      expect(find.textContaining('Bu ay hedeflere'), findsNothing);

      final records = await _records(t, db);
      expect(
        records
            .singleWhere(
              (r) => r.incomeCategory == IncomeCategory.maas && r.day == _today,
            )
            .amountKurus,
        4625050,
      );
      final put = {
        for (final r in records)
          if (r.kind == MoneyKind.toGoal && r.day == _today)
            r.goalId: r.amountKurus,
      };
      expect(put, {'pc': 300000, 'yastik': 200000});
    });

    testWidgets('an amount that does not parse keeps Yattı disabled', (
      t,
    ) async {
      final db = await openTestDb(t, seed: _seed());
      await pumpMeskApp(t, db, '/bugun');
      await t.enterText(find.byKey(const ValueKey('kese-salary-amount')), '0');
      await t.pump();
      final yatti = t.widget<FilledButton>(
        find.descendant(
          of: find.byKey(const ValueKey('kese-salary-paid')),
          matching: find.byType(FilledButton),
        ),
      );
      expect(yatti.onPressed, isNull);
    });

    testWidgets("Yattı starts a new period: Kese's header range starts "
        'today', (t) async {
      final db = await openTestDb(t, seed: _seed());
      await pumpMeskApp(t, db, '/bugun');
      await tapVisible(t, find.byKey(const ValueKey('kese-salary-paid')));
      await _settleDb(t);
      t.container().read(routerProvider).go('/kese');
      await t.pumpAndSettle();
      // Paid on 21 Nov: the nominal payday is 23 Nov, the next 23 Dec.
      expect(find.text('21 Kas – 22 Ara'), findsOneWidget);
      expect(find.text('32 gün kaldı'), findsOneWidget);
    });

    testWidgets('"Henüz değil" hides the card until tomorrow', (t) async {
      final clock = demoClock();
      final db = await openTestDb(t, seed: _seed());
      await pumpMeskApp(t, db, '/bugun', clock: clock);
      await tapVisible(t, find.byKey(const ValueKey('kese-salary-later')));
      await _settleDb(t);
      expect(find.text('Maaş yattı mı?'), findsNothing);
      expect(
        (await _records(t, db)).where((r) => r.day == _today),
        isEmpty,
        reason: 'no Maaş recorded',
      );

      // 23:00 the same evening: still hidden.
      await _advance(t, clock, const Duration(hours: 2));
      expect(find.text('Maaş yattı mı?'), findsNothing);

      // The next morning it asks again.
      await _advance(t, clock, const Duration(hours: 10));
      expect(t.container().read(keseTodayCardProvider), isA<SalaryCard>());
      expect(find.text('Maaş yattı mı?'), findsOneWidget);
    });
  });

  group('other cards', () {
    testWidgets('the karne card opens the karne and is not shown again', (
      t,
    ) async {
      final db = await openTestDb(
        t,
        seed: _seed(snoozed: true, karneSeen: false),
      );
      await pumpMeskApp(t, db, '/bugun');
      expect(find.text('Eylül karnen hazır'), findsOneWidget);
      await tapVisible(t, find.text('Eylül karnen hazır'));
      await _settleDb(t);
      expect(currentLocation(t), '/kese/karne/2026-09-23');
      expect(find.text('EYLÜL KARNESİ'), findsOneWidget);
      final meta = (await t.runAsync(() => MoneyMetaRepo(db).meta()))!;
      expect(meta.seenKarnes, contains('2026-09-23'));

      t.container().read(routerProvider).go('/bugun');
      await _settleDb(t);
      expect(find.textContaining('karnen hazır'), findsNothing);
    });

    testWidgets('closing the karne card marks it seen', (t) async {
      final db = await openTestDb(
        t,
        seed: _seed(snoozed: true, karneSeen: false),
      );
      await pumpMeskApp(t, db, '/bugun');
      await tapVisible(t, find.byKey(const ValueKey('kese-karne-close')));
      await _settleDb(t);
      expect(find.textContaining('karnen hazır'), findsNothing);
      expect(currentLocation(t), '/bugun');
      final meta = (await t.runAsync(() => MoneyMetaRepo(db).meta()))!;
      expect(meta.seenKarnes, contains('2026-09-23'));
    });

    testWidgets('a waiting item: "Biraz daha bekle" puts it off 48 hours; '
        '"Al" records the purchase', (t) async {
      final db = await openTestDb(t, seed: _seed(snoozed: true, waiting: true));
      await pumpMeskApp(t, db, '/bugun');
      expect(find.text('Kahve makinesi hâlâ istiyor musun?'), findsOneWidget);
      expect(find.textContaining('fayda verdi mi?'), findsNothing);
      await tapVisible(t, find.text('Biraz daha bekle'));
      await _settleDb(t);
      expect(find.text('Kahve makinesi hâlâ istiyor musun?'), findsNothing);
      final item = (await t.runAsync(() => TeraziRepo(db).get('kahve')))!;
      expect(item.waitUntil, DateTime.utc(2026, 11, 23, 18));
      expect(item.status, TeraziStatus.waiting);
    });

    testWidgets('a waiting item bought from Bugün becomes a Keyif expense', (
      t,
    ) async {
      final db = await openTestDb(t, seed: _seed(snoozed: true, waiting: true));
      await pumpMeskApp(t, db, '/bugun');
      await tapVisible(t, find.text('Al'));
      await _settleDb(t);
      expect(find.text('Kahve makinesi hâlâ istiyor musun?'), findsNothing);
      final bought = (await _records(
        t,
        db,
      )).singleWhere((r) => r.teraziItemId == 'kahve');
      expect(bought.amountKurus, 450000);
      expect(bought.expenseCategory, ExpenseCategory.keyif);
      expect(bought.day, _today);
    });

    testWidgets('a waiting item given up from Bugün counts as saved', (
      t,
    ) async {
      final db = await openTestDb(t, seed: _seed(snoozed: true, waiting: true));
      await pumpMeskApp(t, db, '/bugun');
      await tapVisible(t, find.text('Vazgeç'));
      await _settleDb(t);
      final item = (await t.runAsync(() => TeraziRepo(db).get('kahve')))!;
      expect(item.status, TeraziStatus.givenUp);
    });

    testWidgets("regret: answering Hayır updates the closed period's karne "
        'İsabet', (t) async {
      final db = await openTestDb(t, seed: _seed(snoozed: true));
      await pumpMeskApp(t, db, '/bugun');
      expect(find.text('Kulaklık: fayda verdi mi?'), findsOneWidget);

      await pushRoute(t, '/kese/karne/2026-09-23');
      expect(
        t.widget<Text>(find.byKey(const ValueKey('karne-isabet'))).data,
        '—',
      );
      t.container().read(routerProvider).go('/bugun');
      await _settleDb(t);

      await tapVisible(t, find.text('Hayır'));
      await _settleDb(t);
      expect(find.textContaining('fayda verdi mi?'), findsNothing);
      final answered = (await _records(
        t,
        db,
      )).singleWhere((r) => r.id == 'kulaklik');
      expect(answered.regret, RegretAnswer.hayir);

      await pushRoute(t, '/kese/karne/2026-09-23');
      expect(
        t.widget<Text>(find.byKey(const ValueKey('karne-isabet'))).data,
        '%0',
      );
    });

    testWidgets('a dismissed regret check is not asked again', (t) async {
      final db = await openTestDb(t, seed: _seed(snoozed: true));
      await pumpMeskApp(t, db, '/bugun');
      await tapVisible(t, find.byKey(const ValueKey('kese-regret-close')));
      await _settleDb(t);
      expect(find.textContaining('fayda verdi mi?'), findsNothing);
      final r = (await _records(t, db)).singleWhere((r) => r.id == 'kulaklik');
      expect(r.regretDismissed, isTrue);
      expect(r.regret, isNull);
    });

    testWidgets('without Kese no finance card shows', (t) async {
      final db = await openTestDb(t);
      await pumpMeskApp(t, db, '/bugun');
      expect(find.byType(KeseTodayCardSlot), findsNothing);
    });
  });

  group('Ayarlar → Kese', () {
    testWidgets('changing the payday changes "gün kaldı"', (t) async {
      final db = await openTestDb(t, seed: _seed(snoozed: true));
      await pumpMeskApp(t, db, '/kese');
      // Paid on 23 Oct: the next salary is expected on 23 Nov.
      expect(find.text('2 gün kaldı'), findsOneWidget);

      await pushRoute(t, '/ayarlar');
      await tapVisible(t, find.byKey(const ValueKey('settings-kese')));
      expect(find.text('45.000'), findsOneWidget);
      await t.enterText(
        find.byKey(const ValueKey('kese-settings-payday')),
        '28',
      );
      await t.pump();
      await tapVisible(t, find.byKey(const ValueKey('kese-settings-save')));
      await _settleDb(t);
      expect(find.text('Maaş günü: her ayın 28. günü'), findsOneWidget);

      t.container().read(routerProvider).go('/kese');
      await _settleDb(t);
      // Paid on 23 Oct with payday 28: the nominal payday is 28 Oct, the
      // next 28 Nov.
      expect(find.text('7 gün kaldı'), findsOneWidget);
    });

    testWidgets('every setting is saved; the essentials estimate may be '
        'cleared', (t) async {
      final db = await openTestDb(t, seed: _seed(snoozed: true));
      await pumpMeskApp(t, db, '/ayarlar');
      await tapVisible(t, find.byKey(const ValueKey('settings-kese')));
      Future<void> enter(String key, String text) async {
        await t.enterText(find.byKey(ValueKey('kese-settings-$key')), text);
        await t.pump();
      }

      await enter('salary', '50.000');
      await enter('hours', '180');
      await enter('essentials', '20.000');
      await enter('regret', '1.500');
      await tapVisible(t, find.byKey(const ValueKey('kese-settings-save')));
      await _settleDb(t);
      final s = (await t.runAsync(() => MoneyMetaRepo(db).settings()))!;
      expect(s.netSalaryKurus, 5000000);
      expect(s.payday, 23);
      expect(s.monthlyHours, 180);
      expect(s.essentialsEstimateKurus, 2000000);
      expect(s.regretThresholdKurus, 150000);
      expect(s.setupDay, _sep23);

      await tapVisible(t, find.byKey(const ValueKey('settings-kese')));
      await enter('essentials', '');
      await tapVisible(t, find.byKey(const ValueKey('kese-settings-save')));
      await _settleDb(t);
      final cleared = (await t.runAsync(() => MoneyMetaRepo(db).settings()))!;
      expect(cleared.essentialsEstimateKurus, isNull);
    });

    testWidgets('an invalid value keeps Kaydet disabled', (t) async {
      final db = await openTestDb(t, seed: _seed(snoozed: true));
      await pumpMeskApp(t, db, '/ayarlar');
      await tapVisible(t, find.byKey(const ValueKey('settings-kese')));
      FilledButton save() => t.widget<FilledButton>(
        find.descendant(
          of: find.byKey(const ValueKey('kese-settings-save')),
          matching: find.byType(FilledButton),
        ),
      );
      for (final (key, bad) in [
        ('salary', 'abc'),
        ('payday', '32'),
        ('payday', '0'),
        ('hours', '0'),
        ('essentials', '2,345'),
        ('regret', ''),
      ]) {
        await t.enterText(find.byKey(ValueKey('kese-settings-$key')), bad);
        await t.pump();
        expect(save().onPressed, isNull, reason: '$key "$bad"');
        Navigator.of(t.element(find.byType(KeseSettingsSheet))).pop();
        await t.pumpAndSettle();
        await tapVisible(t, find.byKey(const ValueKey('settings-kese')));
      }
    });

    testWidgets('payday and hours errors are muted, never the theme red', (
      t,
    ) async {
      final db = await openTestDb(t, seed: _seed(snoozed: true));
      await pumpMeskApp(t, db, '/ayarlar');
      final red = Theme.of(t.element(find.byType(Scaffold).last))
          .colorScheme
          .error;
      await tapVisible(t, find.byKey(const ValueKey('settings-kese')));
      for (final (key, bad) in [('payday', '32'), ('hours', '0')]) {
        final field = find.byKey(ValueKey('kese-settings-$key'));
        await t.enterText(field, bad);
        await t.pump();
        final decorator = find.descendant(
          of: field,
          matching: find.byType(InputDecorator),
        );
        final decoration = t.widget<InputDecorator>(decorator).decoration;
        expect(decoration.errorText, isNotNull, reason: key);
        final border = decoration.errorBorder! as UnderlineInputBorder;
        expect(border.borderSide.color, MeskColors.muted, reason: key);
        // The label and underline follow the theme's error color.
        final error = Theme.of(t.element(decorator)).colorScheme.error;
        expect(error, MeskColors.muted, reason: key);
        expect(error, isNot(red), reason: key);
      }
      // An emptied field is not an error yet, as in the setup.
      await t.enterText(find.byKey(const ValueKey('kese-settings-payday')), '');
      await t.pump();
      expect(
        t
            .widget<InputDecorator>(
              find.descendant(
                of: find.byKey(const ValueKey('kese-settings-payday')),
                matching: find.byType(InputDecorator),
              ),
            )
            .decoration
            .errorText,
        isNull,
      );
    });

    testWidgets('no Kese section before the setup', (t) async {
      final db = await openTestDb(t);
      await pumpMeskApp(t, db, '/ayarlar');
      expect(
        find.byKey(const ValueKey('settings-kese'), skipOffstage: false),
        findsNothing,
      );
    });
  });

  testWidgets('Kenara koy closes the step even when the card goes away '
      'while saving', (t) async {
    final db = await openTestDb(t, seed: _seed());
    final container = ProviderContainer(
      overrides: appOverrides(db, demoClock()),
    );
    addTearDown(container.dispose);
    container.read(salaryAllocationProvider.notifier).offer([
      (goalId: 'pc', name: 'Bilgisayar', kurus: 300000),
    ]);
    setPhoneView(t);
    await t.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Scaffold(
            body: AllocationCardView(container.read(salaryAllocationProvider)!),
          ),
        ),
      ),
    );
    await t.tap(find.byKey(const ValueKey('kese-allocate')));
    await t.pump();
    // The card is gone before the save completes.
    await t.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: SizedBox()),
      ),
    );
    await _settleDb(t);
    expect(
      (await _records(
        t,
        db,
      )).where((r) => r.kind == MoneyKind.toGoal && r.day == _today),
      hasLength(1),
    );
    expect(container.read(salaryAllocationProvider), isNull);
  });

  testWidgets('text scale 1.3 on 390 px: no overflow', (t) async {
    t.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    final db = await openTestDb(t, seed: _seed());
    await pumpMeskApp(t, db, '/bugun');
    expect(t.takeException(), isNull);
    await tapVisible(t, find.byKey(const ValueKey('kese-salary-paid')));
    await _settleDb(t);
    expect(t.takeException(), isNull);
    await tapVisible(t, find.byKey(const ValueKey('kese-allocate-skip')));
    await _settleDb(t);
    expect(t.takeException(), isNull);

    final regret = await openTestDb(
      t,
      seed: _seed(snoozed: true, waiting: true),
    );
    await pumpMeskApp(t, regret, '/bugun');
    expect(t.takeException(), isNull);
    await pushRoute(t, '/ayarlar');
    await tapVisible(t, find.byKey(const ValueKey('settings-kese')));
    expect(t.takeException(), isNull);
  });

  testWidgets('kese_today_card', (t) async {
    final db = await openTestDb(t, seed: _seed(waiting: true));
    final records = (await t.runAsync(() => MoneyRecordsRepo(db).all()))!;
    final items = (await t.runAsync(() => TeraziRepo(db).all()))!;
    await pumpPhone(
      t,
      Scaffold(
        body: ListView(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
          children: [
            const KeseCardView(SalaryCard(LocalDay(2026, 11, 23))),
            const SizedBox(height: 10),
            const AllocationCardView([
              (goalId: 'pc', name: 'Bilgisayar', kurus: 300000),
              (goalId: 'yastik', name: 'Yastık', kurus: 200000),
            ]),
            const SizedBox(height: 10),
            KeseCardView(KarneCard(_setupPeriod())),
            const SizedBox(height: 10),
            KeseCardView(WaitingCard(items.single)),
            const SizedBox(height: 10),
            KeseCardView(
              RegretCard(records.singleWhere((r) => r.id == 'kulaklik')),
            ),
          ],
        ),
      ),
      overrides: appOverrides(db, demoClock()),
      height: 1100,
    );
    await _settleDb(t);
    await expectGolden(t, 'kese_today_card');
  }, tags: 'golden');
}

/// The setup period, for the karne card of the golden.
Period _setupPeriod() => const Period(
  start: _sep23,
  end: LocalDay(2026, 10, 22),
  expectedEnd: LocalDay(2026, 10, 22),
  carryInKurus: 0,
  gelenKurus: 0,
  gidenKurus: 0,
  gidenByCategory: {},
  toGoalNetKurus: 0,
  records: [],
);
