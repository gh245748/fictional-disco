import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mesk/app/providers.dart';
import 'package:mesk/app/router.dart';
import 'package:mesk/data/db.dart';
import 'package:mesk/data/money_repos.dart';
import 'package:mesk/domain/day.dart';
import 'package:mesk/domain/finance/money.dart';
import 'package:mesk/features/kese/kese_controller.dart';
import 'package:mesk/features/kese/kese_providers.dart';
import 'package:mesk/features/kese/kese_screen.dart';
import 'package:mesk/features/kese/kese_setup.dart';
import 'package:mesk/features/kese/money_entry_sheet.dart';
import 'package:mesk/ui/theme.dart';

import '../support/app_harness.dart';
import '../support/demo_data.dart';
import '../support/golden.dart';

const _setupSave = ValueKey('kese-setup-save');

/// Demo data, Kese set up today (21 Nov) with [spendable] ₺ as Devir.
Future<void> Function(MeskDb) _setUp({int spendable = 1200000}) => (db) async {
  await seedDemo(db);
  await KeseController(db, demoClock(), onCelebrate: (_) {}).completeSetup(
    netSalaryKurus: 4500000,
    payday: 15,
    spendableKurus: spendable,
  );
};

MoneyRecord _rec(
  String id,
  MoneyKind kind,
  int kurus,
  LocalDay day, {
  String? note,
  IncomeCategory? income,
  ExpenseCategory? expense,
  String? goalId,
}) => MoneyRecord(
  id: id,
  kind: kind,
  amountKurus: kurus,
  day: day,
  note: note,
  incomeCategory: income,
  expenseCategory: expense,
  goalId: goalId,
  createdAt: DateTime.utc(day.year, day.month, day.day, 9),
);

/// A month of Kese: set up on 15 Oct, the day a 12.000 ₺ Maaş came (so the
/// first period has a karne and counts for the Seri), a closed first
/// period that saved (Seri 1, 2.500 ₺ carried in), the salary on Fri 14 Nov
/// and this period's records, a goal-funded purchase and a waiting item.
Future<void> seedKeseMonth(MeskDb db) async {
  await seedDemo(db);
  await MoneyMetaRepo(db).putSettings(
    const KeseSettings(
      netSalaryKurus: 4500000,
      payday: 15,
      setupDay: LocalDay(2026, 10, 15),
    ),
  );
  final goals = MoneyGoalsRepo(db);
  await goals.put(
    const MoneyGoal(
      id: 'yastik',
      name: 'Yastık',
      isYastik: true,
      createdDay: LocalDay(2026, 10, 15),
    ),
  );
  await goals.put(
    const MoneyGoal(
      id: 'bilgisayar',
      name: 'Bilgisayar',
      targetKurus: 6000000,
      monthlyKurus: 300000,
      createdDay: LocalDay(2026, 10, 15),
    ),
  );
  const oct15 = LocalDay(2026, 10, 15);
  final records = MoneyRecordsRepo(db);
  for (final r in [
    _rec(
      'maas-eki',
      MoneyKind.income,
      1200000,
      oct15,
      income: IncomeCategory.maas,
    ),
    _rec(
      'pc-open',
      MoneyKind.goalOpening,
      1000000,
      oct15,
      goalId: 'bilgisayar',
    ),
    _rec(
      'ekim-kira',
      MoneyKind.expense,
      800000,
      const LocalDay(2026, 10, 16),
      note: 'Kira',
      expense: ExpenseCategory.sabit,
    ),
    _rec(
      'ekim-market',
      MoneyKind.expense,
      150000,
      const LocalDay(2026, 10, 20),
      note: 'Market',
      expense: ExpenseCategory.ihtiyac,
    ),
    _rec(
      'maas',
      MoneyKind.income,
      4500000,
      const LocalDay(2026, 11, 14),
      income: IncomeCategory.maas,
    ),
    _rec(
      'kenara',
      MoneyKind.toGoal,
      200000,
      const LocalDay(2026, 11, 14),
      goalId: 'yastik',
    ),
    _rec(
      'kira',
      MoneyKind.expense,
      1500000,
      const LocalDay(2026, 11, 15),
      note: 'Kira',
      expense: ExpenseCategory.sabit,
    ),
    _rec(
      'market',
      MoneyKind.expense,
      235000,
      const LocalDay(2026, 11, 17),
      note: 'Market',
      expense: ExpenseCategory.ihtiyac,
    ),
    _rec(
      'kulaklik',
      MoneyKind.expense,
      240000,
      const LocalDay(2026, 11, 19),
      note: 'Kulaklık',
      expense: ExpenseCategory.keyif,
      goalId: 'bilgisayar',
    ),
    _rec(
      'kitap',
      MoneyKind.expense,
      64000,
      const LocalDay(2026, 11, 20),
      note: 'Kitap',
      expense: ExpenseCategory.keyif,
    ),
    _rec(
      'eczane',
      MoneyKind.expense,
      18550,
      const LocalDay(2026, 11, 21),
      note: 'Eczane',
      expense: ExpenseCategory.ihtiyac,
    ),
  ]) {
    await records.put(r);
  }
  await TeraziRepo(db).put(
    TeraziItem(
      id: 'kahve',
      name: 'Kahve makinesi',
      priceKurus: 450000,
      need: TeraziNeed.isterim,
      frequency: TeraziFrequency.herGun,
      benefit: 4,
      status: TeraziStatus.waiting,
      decidedAt: DateTime.utc(2026, 11, 21, 9),
      waitUntil: DateTime.utc(2026, 11, 23, 9),
    ),
  );
}

/// Lets the database's streams deliver (sembast yields on real timers).
Future<void> _settleDb(WidgetTester t) async {
  await t.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 50)),
  );
  await t.pumpAndSettle();
}

String _text(WidgetTester t, String key) =>
    t.widget<Text>(find.byKey(ValueKey(key))).data!;

Future<void> _enter(WidgetTester t, String key, String text) async {
  final f = find.byKey(ValueKey(key));
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.enterText(f, text);
  await t.pump();
}

FilledButton _saveButton(WidgetTester t) => t.widget<FilledButton>(
  find.descendant(
    of: find.byKey(const ValueKey('money-save')),
    matching: find.byType(FilledButton),
  ),
);

void main() {
  testWidgets('without settings Kese shows the setup; completing it shows '
      'the main view with the Devir in Gelen', (t) async {
    final db = await openTestDb(t);
    await pumpMeskApp(t, db, '/kese');
    await _settleDb(t);
    expect(find.byType(KeseSetup), findsOneWidget);
    expect(find.byKey(const ValueKey('kese-gelen')), findsNothing);

    // Salary and payday are required.
    await _enter(t, 'kese-setup-spendable', '12.000');
    expect(
      t
          .widget<FilledButton>(
            find.descendant(
              of: find.byKey(_setupSave),
              matching: find.byType(FilledButton),
            ),
          )
          .onPressed,
      isNull,
    );
    await _enter(t, 'kese-setup-salary', '45.000');
    await _enter(t, 'kese-setup-payday', '15');
    await tapVisible(t, find.byKey(_setupSave));

    expect(find.byType(KeseSetup), findsNothing);
    expect(_text(t, 'kese-gelen'), '12.000 ₺');
    expect(_text(t, 'kese-giden'), '0 ₺');
    expect(_text(t, 'kese-kalan'), '12.000 ₺');
    expect(find.text('Devir'), findsOneWidget);
    final settings = (await t.runAsync(() => MoneyMetaRepo(db).settings()))!;
    expect(settings.netSalaryKurus, 4500000);
    expect(settings.payday, 15);
    expect(settings.monthlyHours, 225);
    // Set up on 21 Nov: the period runs to the day before 15 Dec.
    expect(find.text('21 Kas – 14 Ara'), findsOneWidget);
    expect(find.text('24 gün kaldı'), findsOneWidget);
  });

  testWidgets('setup asks "Bu ayın maaşı yattı mı?" only within 3 days '
      'before the payday; Evet runs the first period to the next payday', (
    t,
  ) async {
    const question = 'Bu ayın maaşı yattı mı?';
    final db = await openTestDb(t);
    await pumpMeskApp(t, db, '/kese');
    await _settleDb(t);
    await _enter(t, 'kese-setup-salary', '45.000');
    await _enter(t, 'kese-setup-spendable', '45.000');
    // The demo day is Sat 21 Nov.
    for (final (payday, asked) in [
      ('15', false),
      ('25', false),
      ('24', true),
      ('22', true),
      ('21', false),
      ('23', true),
    ]) {
      await _enter(t, 'kese-setup-payday', payday);
      expect(
        find.text(question),
        asked ? findsOneWidget : findsNothing,
        reason: 'payday $payday',
      );
    }
    // Hayır by default, both 44 px targets.
    ChoiceChip chip(String key) => t.widget<ChoiceChip>(
      find.descendant(
        of: find.byKey(ValueKey(key)),
        matching: find.byType(ChoiceChip),
      ),
    );
    expect(chip('kese-setup-salary-no').selected, isTrue);
    expect(chip('kese-setup-salary-yes').selected, isFalse);
    for (final key in ['kese-setup-salary-no', 'kese-setup-salary-yes']) {
      expect(
        t.getSize(find.byKey(ValueKey(key))).height,
        greaterThanOrEqualTo(44),
      );
    }
    await tapVisible(t, find.byKey(const ValueKey('kese-setup-salary-yes')));
    expect(chip('kese-setup-salary-yes').selected, isTrue);
    await tapVisible(t, find.byKey(_setupSave));

    final settings = (await t.runAsync(() => MoneyMetaRepo(db).settings()))!;
    expect(settings.setupSalaryReceived, isTrue);
    // 23 Nov's salary is in hand: the period runs to the day before 23 Dec.
    expect(find.text('21 Kas – 22 Ara'), findsOneWidget);
    expect(find.text('günlük ~1.400 ₺ serbest'), findsOneWidget);
  });

  testWidgets('setup: Hayır (the default) keeps this payday', (t) async {
    final db = await openTestDb(t);
    await pumpMeskApp(t, db, '/kese');
    await _settleDb(t);
    await _enter(t, 'kese-setup-salary', '45.000');
    await _enter(t, 'kese-setup-payday', '23');
    await tapVisible(t, find.byKey(_setupSave));
    final settings = (await t.runAsync(() => MoneyMetaRepo(db).settings()))!;
    expect(settings.setupSalaryReceived, isFalse);
    expect(find.text('21 Kas – 22 Kas'), findsOneWidget);
  });

  testWidgets('setup: an invalid optional amount keeps the button disabled', (
    t,
  ) async {
    final db = await openTestDb(t);
    await pumpMeskApp(t, db, '/kese');
    await _settleDb(t);
    await _enter(t, 'kese-setup-salary', '45.000');
    await _enter(t, 'kese-setup-payday', '32');
    FilledButton save() => t.widget<FilledButton>(
      find.descendant(
        of: find.byKey(_setupSave),
        matching: find.byType(FilledButton),
      ),
    );
    expect(save().onPressed, isNull, reason: 'payday 32');
    // Noted in a muted tone, never the theme's red. (The helper and the
    // error line carry the same text.)
    final colors = [
      for (final text in t.widgetList<Text>(
        find.text(
          'Ayın kaçında yatar (1–31). Kısa aylarda ayın son günü sayılır.',
        ),
      ))
        text.style?.color,
    ];
    expect(colors, contains(MeskColors.muted));
    expect(colors, isNot(contains(const Color(0xFFCF6679))));
    expect(
      t
          .widget<TextField>(find.byKey(const ValueKey('kese-setup-payday')))
          .decoration!
          .errorBorder
          ?.borderSide
          .color,
      MeskColors.muted,
    );
    await _enter(t, 'kese-setup-payday', '31');
    expect(save().onPressed, isNotNull);
    await _enter(t, 'kese-setup-cushion', '2,345');
    expect(save().onPressed, isNull, reason: 'three decimals');
    await _enter(t, 'kese-setup-cushion', '');
    await _enter(t, 'kese-setup-hours', '0');
    expect(save().onPressed, isNull, reason: 'zero hours');
  });

  testWidgets('setup at text scale 1.3 in a short view keeps its inputs '
      'while scrolling', (t) async {
    t.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    final db = await openTestDb(t);
    await pumpMeskApp(t, db, '/kese');
    await _settleDb(t);
    // A 390x600 view, as with the keyboard up.
    setPhoneView(t, height: 600);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    await _enter(t, 'kese-setup-salary', '45.000');
    // Payday 23 on Sat 21 Nov: the salary question shows too.
    await _enter(t, 'kese-setup-payday', '23');
    expect(find.text('Bu ayın maaşı yattı mı?'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.drag(find.byType(Scrollable).first, const Offset(0, -3000));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    await t.drag(find.byType(Scrollable).first, const Offset(0, 3000));
    await t.pumpAndSettle();
    expect(find.text('45.000'), findsOneWidget);
  });

  group('main view', () {
    testWidgets('header, carry-in, Seri, records and links', (t) async {
      final db = await openTestDb(t, seed: seedKeseMonth);
      await pumpMeskApp(t, db, '/kese');
      await _settleDb(t);
      expect(find.text('14 Kas – 14 Ara'), findsOneWidget);
      expect(find.text('24 gün kaldı'), findsOneWidget);
      expect(_text(t, 'kese-gelen'), '45.000 ₺');
      // Kira + Market + Kitap + Eczane; Kulaklık was paid from a goal.
      expect(_text(t, 'kese-giden'), '18.175,50 ₺');
      // 2.500 + 45.000 − 18.175,50 − 2.000 put aside.
      expect(_text(t, 'kese-kalan'), '27.324,50 ₺');
      expect(find.text('Önceki dönemden'), findsOneWidget);
      expect(_text(t, 'kese-carry-in'), '2.500 ₺');
      // 27.324,50 ÷ 24 days = 1.138,52, rounded down to 10 ₺.
      expect(find.text('günlük ~1.130 ₺ serbest'), findsOneWidget);
      expect(find.text('1 aydır biriktiriyorsun'), findsOneWidget);
      expect(find.text('hedeften'), findsOneWidget);

      // Newest first.
      final notes = [
        for (final n in ['Eczane', 'Kitap', 'Kulaklık', 'Market', 'Kira'])
          t.getTopLeft(find.text(n)).dy,
      ];
      expect([...notes]..sort(), notes);

      await t.scrollUntilVisible(
        find.text('Kahve makinesi'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Bekleme listesi'), findsOneWidget);
      expect(find.text('Hedefler'), findsOneWidget);
      expect(find.text('Düzenli ödemeler'), findsOneWidget);
      expect(find.text('Önceki dönemler'), findsOneWidget);

      await tapVisible(t, find.text('Düzenli ödemeler'));
      expect(currentLocation(t), '/kese/duzenli');
    });

    testWidgets('no carry-in line, no Seri and no waiting list when there '
        'is none', (t) async {
      final db = await openTestDb(t, seed: _setUp());
      await pumpMeskApp(t, db, '/kese');
      await _settleDb(t);
      expect(find.text('Önceki dönemden'), findsNothing);
      expect(find.textContaining('aydır biriktiriyorsun'), findsNothing);
      expect(find.text('Bekleme listesi'), findsNothing);
      // 12.000 ÷ 24 = 500.
      expect(find.text('günlük ~500 ₺ serbest'), findsOneWidget);
    });

    testWidgets('an over-budget period says so calmly', (t) async {
      final db = await openTestDb(
        t,
        seed: (db) async {
          await _setUp(spendable: 100000)(db);
          await MoneyRecordsRepo(db).put(
            _rec(
              'fazla',
              MoneyKind.expense,
              200000,
              const LocalDay(2026, 11, 21),
              expense: ExpenseCategory.ihtiyac,
            ),
          );
        },
      );
      await pumpMeskApp(t, db, '/kese');
      await _settleDb(t);
      expect(_text(t, 'kese-kalan'), '−1.000 ₺');
      expect(
        find.text('Bu dönem bütçe aşıldı; yastık bunun için var.'),
        findsOneWidget,
      );
      expect(find.textContaining('serbest'), findsNothing);
    });

    testWidgets('Terazi, Hedefler and Önceki dönemler open their pages', (
      t,
    ) async {
      final db = await openTestDb(t, seed: seedKeseMonth);
      await pumpMeskApp(t, db, '/kese');
      await _settleDb(t);
      await tapVisible(t, find.byKey(const ValueKey('kese-terazi')));
      expect(currentLocation(t), '/kese/terazi');
      t.container().read(routerProvider).go('/kese');
      await t.pumpAndSettle();
      await tapVisible(t, find.text('Hedefler'));
      expect(currentLocation(t), '/kese/hedefler');
      t.container().read(routerProvider).go('/kese');
      await t.pumpAndSettle();
      await tapVisible(t, find.text('Önceki dönemler'));
      expect(currentLocation(t), '/kese/donemler');
      expect(find.text('15 Eki – 13 Kas'), findsOneWidget);
    });
  });

  group('Önceki dönemler', () {
    testWidgets('a closed period lists its records; editing one changes '
        "the current period's carry-in", (t) async {
      final db = await openTestDb(t, seed: seedKeseMonth);
      await pumpMeskApp(t, db, '/kese');
      await _settleDb(t);
      expect(_text(t, 'kese-carry-in'), '2.500 ₺');

      await tapVisible(t, find.text('Önceki dönemler'));
      await tapVisible(t, find.text('15 Eki – 13 Kas'));
      expect(currentLocation(t), '/kese/donem/2026-10-15');
      // Its records, newest first; the goal's Açılış is not listed.
      expect(find.text('Kira'), findsOneWidget);
      expect(find.text('Market'), findsOneWidget);
      expect(find.text('Maaş'), findsOneWidget);
      expect(find.text('Açılış'), findsNothing);
      expect(find.text('Kitap'), findsNothing);

      // 8.000 → 7.000 ₺: 1.000 ₺ more is carried into this period.
      await tapVisible(t, find.text('Kira'));
      expect(find.byType(MoneyEntrySheet), findsOneWidget);
      await t.enterText(find.byKey(const ValueKey('money-amount')), '7.000');
      await t.pump();
      await t.tap(find.byKey(const ValueKey('money-save')));
      await t.pumpAndSettle();
      expect(find.byType(MoneyEntrySheet), findsNothing);
      expect(
        (await t.runAsync(() => MoneyRecordsRepo(db).get('ekim-kira')))!
            .amountKurus,
        700000,
      );

      // Deleting Market carries its 1.500 ₺ in as well.
      await tapVisible(t, find.text('Market'));
      await t.tap(find.text('Sil'));
      await t.pumpAndSettle();
      await t.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Sil'),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('Market'), findsNothing);

      t.container().read(routerProvider).go('/kese');
      await _settleDb(t);
      expect(_text(t, 'kese-carry-in'), '5.000 ₺');
    });

    testWidgets('a period with a karne links to it', (t) async {
      final db = await openTestDb(t, seed: seedKeseMonth);
      await pumpMeskApp(t, db, '/kese');
      await _settleDb(t);
      await pushRoute(t, '/kese/donem/2026-10-15');
      await tapVisible(t, find.text('Ay Karnesi'));
      expect(currentLocation(t), '/kese/karne/2026-10-15');
    });

    testWidgets('the setup period lists its records but has no karne link', (
      t,
    ) async {
      const nov1 = LocalDay(2026, 11, 1);
      final db = await openTestDb(
        t,
        seed: (db) async {
          await seedDemo(db);
          await MoneyMetaRepo(db).putSettings(
            const KeseSettings(
              netSalaryKurus: 4500000,
              payday: 15,
              setupDay: nov1,
            ),
          );
          final records = MoneyRecordsRepo(db);
          await records.put(
            _rec(
              'devir',
              MoneyKind.income,
              1200000,
              nov1,
              income: IncomeCategory.devir,
            ),
          );
          await records.put(
            _rec(
              'maas',
              MoneyKind.income,
              4500000,
              const LocalDay(2026, 11, 15),
              income: IncomeCategory.maas,
            ),
          );
        },
      );
      await pumpMeskApp(t, db, '/kese');
      await _settleDb(t);
      await pushRoute(t, '/kese/donemler');
      await tapVisible(t, find.text('1 Kas – 14 Kas'));
      expect(currentLocation(t), '/kese/donem/2026-11-01');
      expect(find.text('Devir'), findsOneWidget);
      expect(find.text('Ay Karnesi'), findsNothing);
    });

    testWidgets('an unknown or open period says so calmly', (t) async {
      final db = await openTestDb(t, seed: seedKeseMonth);
      await pumpMeskApp(t, db, '/kese');
      await _settleDb(t);
      for (final start in ['2026-11-14', '2026-01-01', 'abc']) {
        await pushRoute(t, '/kese/donem/$start');
        expect(find.text('Bu dönem bulunamadı.'), findsOneWidget);
        t.container().read(routerProvider).pop();
        await t.pumpAndSettle();
      }
    });
  });

  group('entry sheet', () {
    testWidgets('"2.400" + Keyif + Kaydet adds 2.400 ₺ to Giden', (t) async {
      final db = await openTestDb(t, seed: _setUp());
      await pumpMeskApp(t, db, '/kese');
      await _settleDb(t);
      await tapVisible(t, find.byKey(const ValueKey('kese-add-expense')));
      expect(find.byType(MoneyEntrySheet), findsOneWidget);
      await t.enterText(find.byKey(const ValueKey('money-amount')), '2.400');
      await t.pump();
      await t.tap(find.widgetWithText(ChoiceChip, 'Keyif'));
      await t.pump();
      await t.tap(find.byKey(const ValueKey('money-save')));
      await t.pumpAndSettle();

      expect(find.byType(MoneyEntrySheet), findsNothing);
      expect(_text(t, 'kese-giden'), '2.400 ₺');
      expect(_text(t, 'kese-kalan'), '9.600 ₺');
      final saved = (await t.runAsync(() => MoneyRecordsRepo(db).all()))!
          .where((r) => r.kind == MoneyKind.expense)
          .single;
      expect(saved.amountKurus, 240000);
      expect(saved.expenseCategory, ExpenseCategory.keyif);
      expect(saved.day, const LocalDay(2026, 11, 21));
      expect(saved.note, isNull);
    });

    testWidgets('Kaydet stays disabled until the amount parses', (t) async {
      final db = await openTestDb(t, seed: _setUp());
      await pumpMeskApp(t, db, '/kese');
      await _settleDb(t);
      await tapVisible(t, find.byKey(const ValueKey('kese-add-expense')));
      expect(_saveButton(t).onPressed, isNull);
      for (final bad in ['abc', '0', '2.4', '100.000.001']) {
        await t.enterText(find.byKey(const ValueKey('money-amount')), bad);
        await t.pump();
        expect(_saveButton(t).onPressed, isNull, reason: bad);
      }
      await t.enterText(find.byKey(const ValueKey('money-amount')), '2400,5');
      await t.pump();
      expect(_saveButton(t).onPressed, isNotNull);
    });

    testWidgets('+ Gelir offers Maaş and Ek gelir; a note is kept', (t) async {
      final db = await openTestDb(t, seed: _setUp());
      await pumpMeskApp(t, db, '/kese');
      await _settleDb(t);
      await tapVisible(t, find.byKey(const ValueKey('kese-add-income')));
      expect(find.widgetWithText(ChoiceChip, 'Maaş'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, 'Ek gelir'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, 'Keyif'), findsNothing);
      await t.enterText(find.byKey(const ValueKey('money-amount')), '1.500');
      await t.enterText(find.byKey(const ValueKey('money-note')), 'Çeviri');
      await t.pump();
      await t.tap(find.byKey(const ValueKey('money-save')));
      await t.pumpAndSettle();
      expect(_text(t, 'kese-gelen'), '13.500 ₺');
      expect(find.text('Çeviri'), findsOneWidget);
    });

    testWidgets('tapping a record edits it; Sil deletes it', (t) async {
      final db = await openTestDb(t, seed: seedKeseMonth);
      await pumpMeskApp(t, db, '/kese');
      await _settleDb(t);
      await tapVisible(t, find.text('Kitap'));
      expect(find.byType(MoneyEntrySheet), findsOneWidget);
      expect(find.text('640'), findsOneWidget);
      await t.enterText(find.byKey(const ValueKey('money-amount')), '740');
      await t.pump();
      await t.tap(find.byKey(const ValueKey('money-save')));
      await t.pumpAndSettle();
      expect(_text(t, 'kese-giden'), '18.275,50 ₺');

      // Sil asks first; Vazgeç keeps the record.
      await tapVisible(t, find.text('Kitap'));
      await t.tap(find.text('Sil'));
      await t.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text('Kaydı sil?'), findsOneWidget);
      expect(find.text('Bu kayıt silinir.'), findsOneWidget);
      await t.tap(find.text('Vazgeç'));
      await t.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(MoneyEntrySheet), findsOneWidget);
      expect(
        (await t.runAsync(() => MoneyRecordsRepo(db).get('kitap'))),
        isNotNull,
      );

      // Sil, then Sil in the dialog, deletes it.
      await t.tap(find.text('Sil'));
      await t.pumpAndSettle();
      await t.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Sil'),
        ),
      );
      await t.pumpAndSettle();
      expect(find.byType(MoneyEntrySheet), findsNothing);
      expect(find.text('Kitap'), findsNothing);
      expect(_text(t, 'kese-giden'), '17.535,50 ₺');
      expect(
        (await t.runAsync(() => MoneyRecordsRepo(db).get('kitap'))),
        isNull,
      );
    });

    testWidgets('deleting a Maaş says the period boundary changes too', (
      t,
    ) async {
      final db = await openTestDb(t, seed: seedKeseMonth);
      await pumpMeskApp(t, db, '/kese');
      await _settleDb(t);
      await tapVisible(t, find.text('Maaş'));
      await t.tap(find.text('Sil'));
      await t.pumpAndSettle();
      expect(find.text('Kaydı sil?'), findsOneWidget);
      expect(find.text('Dönem sınırı da değişir.'), findsOneWidget);
    });

    testWidgets('the date cannot be after today', (t) async {
      final db = await openTestDb(t, seed: _setUp());
      await pumpMeskApp(t, db, '/kese');
      await _settleDb(t);
      await tapVisible(t, find.byKey(const ValueKey('kese-add-income')));
      await t.tap(find.byKey(const ValueKey('money-date')));
      await t.pumpAndSettle();
      final picker = t.widget<DatePickerDialog>(find.byType(DatePickerDialog));
      expect(picker.lastDate, DateTime(2026, 11, 21));
    });

    testWidgets('an amount that does not parse is noted in a muted tone, not '
        'red', (t) async {
      final db = await openTestDb(t, seed: _setUp());
      await pumpMeskApp(t, db, '/kese');
      await _settleDb(t);
      await tapVisible(t, find.byKey(const ValueKey('kese-add-expense')));
      await t.enterText(find.byKey(const ValueKey('money-amount')), '2,345');
      await t.pump();
      final error = t.widget<Text>(find.text('Örnek: 2.400 ya da 2.400,50'));
      expect(error.style?.color, MeskColors.muted);
      final decoration = t
          .widget<TextField>(
            find.descendant(
              of: find.byKey(const ValueKey('money-amount')),
              matching: find.byType(TextField),
            ),
          )
          .decoration!;
      expect(decoration.errorBorder?.borderSide.color, MeskColors.muted);
      expect(decoration.focusedErrorBorder?.borderSide.color, MeskColors.muted);
    });
  });

  testWidgets('recurring payments: adding one lists it and books this '
      "month's record", (t) async {
    final db = await openTestDb(t, seed: _setUp());
    await pumpMeskApp(t, db, '/kese');
    await _settleDb(t);
    await pushRoute(t, '/kese/duzenli');
    expect(find.text('Henüz düzenli ödemen yok.'), findsOneWidget);
    await tapVisible(t, find.byKey(const ValueKey('recurring-add')));
    await t.enterText(find.byKey(const ValueKey('recurring-name')), 'İnternet');
    await t.enterText(find.byKey(const ValueKey('recurring-amount')), '450');
    // Due on the 21st: today, so it is booked at once.
    await t.enterText(find.byKey(const ValueKey('recurring-day')), '21');
    await t.pump();
    await t.tap(find.byKey(const ValueKey('recurring-save')));
    await t.pumpAndSettle();
    expect(find.text('İnternet'), findsOneWidget);
    expect(find.text('Her ayın 21. günü · Sabit'), findsOneWidget);

    t.container().read(routerProvider).go('/kese');
    await t.pumpAndSettle();
    expect(_text(t, 'kese-giden'), '450 ₺');
  });

  testWidgets('Durdur asks first; confirming stops the payment', (t) async {
    final db = await openTestDb(
      t,
      seed: (db) async {
        await _setUp()(db);
        await RecurringRepo(db).put(
          const RecurringPayment(
            id: 'kira',
            name: 'Kira',
            amountKurus: 1500000,
            category: ExpenseCategory.sabit,
            dayOfMonth: 1,
            createdDay: LocalDay(2026, 11, 21),
          ),
        );
      },
    );
    await pumpMeskApp(t, db, '/kese');
    await _settleDb(t);
    await pushRoute(t, '/kese/duzenli');
    await t.tap(find.text('Kira'));
    await t.pumpAndSettle();
    await t.tap(find.text('Durdur'));
    await t.pumpAndSettle();
    expect(find.text('Düzenli ödemeyi durdur?'), findsOneWidget);
    await t.tap(find.text('Vazgeç'));
    await t.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(
      (await t.runAsync(() => RecurringRepo(db).get('kira')))!.archived,
      isFalse,
    );

    await t.tap(find.text('Durdur'));
    await t.pumpAndSettle();
    await t.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Durdur'),
      ),
    );
    await t.pumpAndSettle();
    expect(
      (await t.runAsync(() => RecurringRepo(db).get('kira')))!.archived,
      isTrue,
    );
    expect(find.text('Henüz düzenli ödemen yok.'), findsOneWidget);
  });

  group('a Kese provider error shows a calm line', () {
    testWidgets('settings', (t) async {
      final db = await openTestDb(t);
      await pumpMeskApp(
        t,
        db,
        '/kese',
        overrides: [
          keseSettingsProvider.overrideWith(
            (ref) => Stream<KeseSettings?>.error(const FormatException('x')),
          ),
        ],
      );
      expect(find.text('Kese şu an açılamadı.'), findsOneWidget);
      expect(find.byType(KeseSetup), findsNothing);
    });

    testWidgets('periods', (t) async {
      final db = await openTestDb(t, seed: _setUp());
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
      expect(find.text('Kese şu an açılamadı.'), findsOneWidget);
    });
  });

  testWidgets('text scale 1.3 on 390 px: no overflow', (t) async {
    t.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    final db = await openTestDb(t);
    await pumpMeskApp(t, db, '/kese');
    await _settleDb(t);
    expect(t.takeException(), isNull);

    final month = await openTestDb(t, seed: seedKeseMonth);
    await pumpMeskApp(t, month, '/kese');
    await _settleDb(t);
    expect(t.takeException(), isNull);
    await t.drag(find.byType(Scrollable).first, const Offset(0, -3000));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    await t.drag(find.byType(Scrollable).first, const Offset(0, 3000));
    await t.pumpAndSettle();
    await tapVisible(t, find.byKey(const ValueKey('kese-add-expense')));
    expect(t.takeException(), isNull);
    // The chips and buttons keep 44 px targets.
    for (final label in ['Sabit', 'İhtiyaç', 'Keyif']) {
      expect(
        t.getSize(find.widgetWithText(ChoiceChip, label)).height,
        greaterThanOrEqualTo(44),
      );
    }
    Navigator.of(t.element(find.byType(MoneyEntrySheet))).pop();
    await t.pumpAndSettle();

    await pushRoute(t, '/kese/duzenli');
    expect(t.takeException(), isNull);
    await pushRoute(t, '/kese/donemler');
    expect(t.takeException(), isNull);
    await pushRoute(t, '/kese/donem/2026-10-15');
    expect(t.takeException(), isNull);
    await t.drag(find.byType(Scrollable).first, const Offset(0, -2000));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });

  group('goldens', () {
    testWidgets('kese_setup', (t) async {
      final db = await openTestDb(t);
      await pumpPhone(
        t,
        const KeseScreen(),
        overrides: appOverrides(db, demoClock()),
      );
      await _settleDb(t);
      await expectGolden(t, 'kese_setup');
    }, tags: 'golden');

    testWidgets('kese_main', (t) async {
      final db = await openTestDb(t, seed: seedKeseMonth);
      await pumpPhone(
        t,
        const KeseScreen(),
        overrides: appOverrides(db, demoClock()),
        height: 1500,
      );
      await _settleDb(t);
      await expectGolden(t, 'kese_main');
    }, tags: 'golden');

    testWidgets('kese_entry_sheet', (t) async {
      final db = await openTestDb(t, seed: seedKeseMonth);
      await pumpPhone(
        t,
        const KeseScreen(),
        overrides: appOverrides(db, demoClock()),
      );
      await _settleDb(t);
      await t.tap(find.byKey(const ValueKey('kese-add-expense')));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const ValueKey('money-amount')), '2.400');
      await t.tap(find.widgetWithText(ChoiceChip, 'Keyif'));
      await t.pumpAndSettle();
      await expectGolden(t, 'kese_entry_sheet');
    }, tags: 'golden');
  });
}
