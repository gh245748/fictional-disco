import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:flutter_test/flutter_test.dart';
import 'package:mesk/app/providers.dart';
import 'package:mesk/data/db.dart';
import 'package:mesk/data/money_repos.dart';
import 'package:mesk/domain/day.dart';
import 'package:mesk/domain/finance/money.dart';
import 'package:mesk/domain/level_events.dart';
import 'package:mesk/features/kese/kese_controller.dart';
import 'package:mesk/features/kese/kese_providers.dart';

const int tl = 100;

/// 5 Dec 2026, 12:00 in Istanbul.
FixedClock _clock([LocalDay day = const LocalDay(2026, 12, 5)]) =>
    FixedClock(DateTime.utc(day.year, day.month, day.day, 9));

const _today = LocalDay(2026, 12, 5);

void main() {
  late MeskDb db;
  late FixedClock clock;
  late List<Celebration> celebrated;
  late KeseController kese;

  KeseController controller() => KeseController(
    db,
    clock,
    onCelebrate: (cards) => celebrated.addAll(cards),
  );

  setUp(() async {
    db = await MeskDb.openMemory();
    clock = _clock();
    celebrated = [];
    kese = controller();
  });
  tearDown(() => db.close());

  Future<List<MoneyRecord>> records() => MoneyRecordsRepo(db).all();

  Future<MoneyGoal> yastik() async =>
      (await MoneyGoalsRepo(db).all()).singleWhere((g) => g.isYastik);

  /// Salary 50.000 ₺, essentials estimate 30.000 ₺, a 27.000 ₺ cushion
  /// (0,9 months).
  Future<void> setUpKese() => kese.completeSetup(
    netSalaryKurus: 50000 * tl,
    payday: 15,
    spendableKurus: 10000 * tl,
    essentialsEstimateKurus: 30000 * tl,
    cushionKurus: 27000 * tl,
  );

  group('completeSetup', () {
    test('"Bu ayın maaşı yattı mı?" Evet is kept only within 3 days before '
        'the payday', () async {
      // 5 Dec, payday 15: outside the window, so the answer is not stored.
      await kese.completeSetup(
        netSalaryKurus: 50000 * tl,
        payday: 15,
        spendableKurus: 10000 * tl,
        setupSalaryReceived: true,
      );
      expect(
        (await MoneyMetaRepo(db).settings())!.setupSalaryReceived,
        isFalse,
      );

      final other = await MeskDb.openMemory('dec13');
      addTearDown(other.close);
      await KeseController(
        other,
        _clock(const LocalDay(2026, 12, 13)),
        onCelebrate: (_) {},
      ).completeSetup(
        netSalaryKurus: 50000 * tl,
        payday: 15,
        spendableKurus: 10000 * tl,
        setupSalaryReceived: true,
      );
      expect(
        (await MoneyMetaRepo(other).settings())!.setupSalaryReceived,
        isTrue,
      );
    });

    test(
      'creates the settings, one Devir and one Yastık with its opening',
      () async {
        await setUpKese();

        expect(
          await MoneyMetaRepo(db).settings(),
          const KeseSettings(
            netSalaryKurus: 50000 * tl,
            payday: 15,
            essentialsEstimateKurus: 30000 * tl,
            setupDay: _today,
          ),
        );
        final all = await records();
        final devir = all.where(
          (r) => r.incomeCategory == IncomeCategory.devir,
        );
        expect(devir, hasLength(1));
        expect(devir.single.amountKurus, 10000 * tl);
        expect(devir.single.day, _today);
        final goals = await MoneyGoalsRepo(db).all();
        expect(goals, hasLength(1));
        expect(goals.single.isYastik, isTrue);
        expect(goals.single.name, 'Yastık');
        final opening = all.singleWhere((r) => r.kind == MoneyKind.goalOpening);
        expect(opening.goalId, goals.single.id);
        expect(opening.amountKurus, 27000 * tl);
        expect(all, hasLength(2));
        // 0,9 months: Boş kese is never celebrated.
        expect(celebrated, isEmpty);
      },
    );

    test('without a cushion there is no goalOpening', () async {
      await kese.completeSetup(
        netSalaryKurus: 50000 * tl,
        payday: 15,
        spendableKurus: 10000 * tl,
      );
      final all = await records();
      expect(all.where((r) => r.kind == MoneyKind.goalOpening), isEmpty);
      expect(all, hasLength(1));
      expect(await MoneyGoalsRepo(db).all(), hasLength(1));
    });

    test('a second call changes nothing', () async {
      await setUpKese();
      await setUpKese();
      expect(await records(), hasLength(2));
      expect(await MoneyGoalsRepo(db).all(), hasLength(1));
    });
  });

  group('recurring', () {
    RecurringPayment kira({LocalDay created = const LocalDay(2026, 11, 20)}) =>
        RecurringPayment(
          id: 'kira',
          name: 'Kira',
          amountKurus: 15000 * tl,
          category: ExpenseCategory.sabit,
          dayOfMonth: 1,
          createdDay: created,
        );

    test('materializeRecurring twice creates the records once', () async {
      await setUpKese();
      await RecurringRepo(db).put(kira(created: const LocalDay(2026, 10, 20)));

      expect(await kese.materializeRecurring(), 2);
      expect(await kese.materializeRecurring(), 0);
      final generated = (await records()).where((r) => r.recurringId != null);
      expect(
        generated.map((r) => r.id),
        unorderedEquals(['kira:2026-11', 'kira:2026-12']),
      );
    });

    test('putRecurring creates what is already due', () async {
      await setUpKese();
      await kese.putRecurring(kira());
      final generated = (await records()).where((r) => r.recurringId != null);
      expect(generated.single.id, 'kira:2026-12');
      expect(generated.single.day, const LocalDay(2026, 12, 1));
    });

    test('a deleted generated record is not recreated', () async {
      await setUpKese();
      await kese.putRecurring(kira());
      final generated = (await records()).singleWhere(
        (r) => r.recurringId != null,
      );

      await kese.deleteRecord(generated);
      expect(await kese.materializeRecurring(), 0);

      expect((await records()).where((r) => r.recurringId != null), isEmpty);
      expect((await RecurringRepo(db).get('kira'))!.deletedMonths, {'2026-12'});
    });
  });

  group('celebrations', () {
    test('Yastık mertebeler are celebrated once ever', () async {
      await setUpKese();
      final id = (await yastik()).id;

      // 27.000 + 69.000 = 96.000 ₺ = 3,2 months of 30.000 ₺.
      await kese.allocate({id: 69000 * tl});
      expect(celebrated.map((c) => c.kind), [
        CelebrationKind.yastikMertebe,
        CelebrationKind.yastikMertebe,
      ]);
      expect(celebrated.map((c) => c.title), [
        'Yastık: Kese',
        'Yastık: Sandık',
      ]);
      expect(celebrated.last.detail, '3,2 aylık zorunlu giderin kenarda.');
      expect((await MoneyMetaRepo(db).meta()).celebrated, {
        'yastik:kese',
        'yastik:sandik',
      });

      // Below Sandık and back again: nothing new.
      celebrated.clear();
      await kese.withdraw(id, 10000 * tl);
      await kese.allocate({id: 10000 * tl});
      expect(celebrated, isEmpty);

      // A restart (a new controller on the same data): nothing new.
      kese = controller();
      await kese.allocate({id: 1000 * tl});
      expect(celebrated, isEmpty);
    });

    test('allocate records toGoal transfers dated today', () async {
      await setUpKese();
      await kese.putGoal(
        const MoneyGoal(
          id: 'pc',
          name: 'Bilgisayar',
          targetKurus: 40000 * tl,
          createdDay: _today,
        ),
      );
      await kese.allocate({'pc': 3000 * tl, (await yastik()).id: 0});
      final transfers = (await records()).where(
        (r) => r.kind == MoneyKind.toGoal,
      );
      expect(transfers.single.goalId, 'pc');
      expect(transfers.single.amountKurus, 3000 * tl);
      expect(transfers.single.day, _today);
    });

    test('a reached goal is celebrated once', () async {
      await setUpKese();
      await kese.putGoal(
        const MoneyGoal(
          id: 'pc',
          name: 'Bilgisayar',
          targetKurus: 10000 * tl,
          createdDay: _today,
        ),
      );
      await kese.allocate({'pc': 10000 * tl});
      final card = celebrated.single;
      expect(card.kind, CelebrationKind.moneyGoal);
      expect(card.goalId, 'pc');
      expect(card.title, 'Muradına erdin');
      expect(card.detail, 'Bilgisayar · 10.000 ₺');

      celebrated.clear();
      await kese.payFromGoal('pc', 2000 * tl, ExpenseCategory.keyif, 'Laptop');
      await kese.allocate({'pc': 2000 * tl});
      expect(celebrated, isEmpty);
    });

    test('nothing is celebrated before setup', () async {
      await kese.addRecord(
        MoneyRecord(
          id: 'x',
          kind: MoneyKind.goalOpening,
          amountKurus: 100000 * tl,
          day: _today,
          goalId: 'g',
          createdAt: clock.nowUtc(),
        ),
      );
      expect(celebrated, isEmpty);
    });
  });

  group('goals', () {
    const pc = MoneyGoal(
      id: 'pc',
      name: 'Bilgisayar',
      targetKurus: 40000 * tl,
      createdDay: _today,
    );

    test('a goal with records cannot be deleted, only archived', () async {
      await setUpKese();
      await kese.putGoal(pc);
      await kese.allocate({'pc': 1000 * tl});

      await expectLater(kese.deleteGoal('pc'), throwsStateError);
      expect(await MoneyGoalsRepo(db).get('pc'), isNotNull);

      await kese.archiveGoal('pc');
      expect((await MoneyGoalsRepo(db).get('pc'))!.archived, isTrue);
    });

    test('a goal without records is deleted', () async {
      await setUpKese();
      await kese.putGoal(pc);
      await kese.deleteGoal('pc');
      expect(await MoneyGoalsRepo(db).get('pc'), isNull);
    });

    test('Yastık is never deleted or archived', () async {
      await kese.completeSetup(
        netSalaryKurus: 50000 * tl,
        payday: 15,
        spendableKurus: 10000 * tl,
      );
      final id = (await yastik()).id;
      await expectLater(kese.deleteGoal(id), throwsStateError);
      await expectLater(kese.archiveGoal(id), throwsStateError);
      expect((await yastik()).archived, isFalse);
    });

    test('withdraw and payFromGoal lower the balance', () async {
      await setUpKese();
      await kese.putGoal(pc);
      await kese.allocate({'pc': 5000 * tl});
      await kese.withdraw('pc', 1000 * tl);
      await kese.payFromGoal('pc', 2000 * tl, ExpenseCategory.ihtiyac, null);
      final mine = (await records()).where((r) => r.goalId == 'pc').toList();
      expect(
        mine.map((r) => r.kind),
        unorderedEquals([
          MoneyKind.toGoal,
          MoneyKind.fromGoal,
          MoneyKind.expense,
        ]),
      );
      final paid = mine.singleWhere((r) => r.kind == MoneyKind.expense);
      expect(paid.expenseCategory, ExpenseCategory.ihtiyac);
      expect(paid.amountKurus, 2000 * tl);
    });

    test('createGoal stores the goal and its starting balance (Y18)', () async {
      await setUpKese();
      await kese.createGoal(pc, openingKurus: 6000 * tl);
      expect(await MoneyGoalsRepo(db).get('pc'), pc);
      final opening = (await records()).singleWhere((r) => r.goalId == 'pc');
      expect(opening.kind, MoneyKind.goalOpening);
      expect(opening.amountKurus, 6000 * tl);
      expect(opening.day, _today);

      // Without one, no record.
      await kese.createGoal(
        const MoneyGoal(
          id: 'ev',
          name: 'Ev',
          targetKurus: 1,
          createdDay: _today,
        ),
      );
      expect((await records()).where((r) => r.goalId == 'ev'), isEmpty);
    });

    test('createGoal reaching the target at once is celebrated', () async {
      await setUpKese();
      celebrated.clear();
      await kese.createGoal(pc, openingKurus: 40000 * tl);
      expect(celebrated.map((c) => c.kind), [CelebrationKind.moneyGoal]);
    });
  });

  group('goal balances never go below 0 (Y20)', () {
    const pc = MoneyGoal(
      id: 'pc',
      name: 'Bilgisayar',
      targetKurus: 40000 * tl,
      createdDay: _today,
    );

    Future<List<MoneyRecord>> pcRecords() async =>
        (await records()).where((r) => r.goalId == 'pc').toList();

    setUp(() async {
      await setUpKese();
      await kese.putGoal(pc);
      await kese.allocate({'pc': 5000 * tl});
    });

    test('withdraw and payFromGoal beyond the balance are refused', () async {
      await expectLater(kese.withdraw('pc', 5001 * tl), throwsStateError);
      await expectLater(
        kese.payFromGoal('pc', 6000 * tl, ExpenseCategory.keyif, null),
        throwsStateError,
      );
      expect(await pcRecords(), hasLength(1));
      // All of it is fine.
      await kese.withdraw('pc', 5000 * tl);
      expect(await pcRecords(), hasLength(2));
    });

    test('raising a withdrawal beyond the balance is refused', () async {
      await kese.withdraw('pc', 2000 * tl);
      final out = (await pcRecords()).singleWhere(
        (r) => r.kind == MoneyKind.fromGoal,
      );
      await expectLater(
        kese.updateRecord(out.copyWith(amountKurus: 20000 * tl)),
        throwsA(isA<GoalOverdrawnError>()),
      );
      expect((await MoneyRecordsRepo(db).get(out.id))!.amountKurus, 2000 * tl);
      await kese.updateRecord(out.copyWith(amountKurus: 5000 * tl));
      expect((await MoneyRecordsRepo(db).get(out.id))!.amountKurus, 5000 * tl);
    });

    test('lowering or deleting the deposit a payment came from is '
        'refused', () async {
      await kese.payFromGoal('pc', 3000 * tl, ExpenseCategory.ihtiyac, null);
      final deposit = (await pcRecords()).singleWhere(
        (r) => r.kind == MoneyKind.toGoal,
      );
      await expectLater(
        kese.updateRecord(deposit.copyWith(amountKurus: 2000 * tl)),
        throwsStateError,
      );
      await expectLater(kese.deleteRecord(deposit), throwsStateError);
      expect(await MoneyRecordsRepo(db).get(deposit.id), deposit);
      // Down to exactly the payment is fine.
      await kese.updateRecord(deposit.copyWith(amountKurus: 3000 * tl));
    });

    test('moving a goal expense to another goal checks that goal', () async {
      await kese.putGoal(
        const MoneyGoal(
          id: 'tatil',
          name: 'Tatil',
          targetKurus: 20000 * tl,
          createdDay: _today,
        ),
      );
      await kese.payFromGoal('pc', 1000 * tl, ExpenseCategory.keyif, null);
      final paid = (await pcRecords()).singleWhere(
        (r) => r.kind == MoneyKind.expense,
      );
      await expectLater(
        kese.updateRecord(paid.copyWith(goalId: 'tatil')),
        throwsStateError,
      );
    });
  });

  group('Terazi', () {
    TeraziItem draft(TeraziNeed need) => TeraziItem(
      id: 'item',
      name: 'Kulaklık',
      priceKurus: 2400 * tl,
      need: need,
      frequency: TeraziFrequency.haftada,
      benefit: 4,
      status: TeraziStatus.waiting,
      decidedAt: DateTime.utc(2026, 12, 1),
    );

    test('teraziBuy links the item and the record', () async {
      await setUpKese();
      final item = await kese.teraziBuy(draft(TeraziNeed.isterim));

      expect(item.status, TeraziStatus.bought);
      expect(item.decidedAt, clock.nowUtc());
      expect(await TeraziRepo(db).get('item'), item);
      final record = (await records()).singleWhere(
        (r) => r.id == item.recordId,
      );
      expect(record.teraziItemId, 'item');
      expect(record.kind, MoneyKind.expense);
      expect(record.expenseCategory, ExpenseCategory.keyif);
      expect(record.amountKurus, 2400 * tl);
      expect(record.note, 'Kulaklık');
      expect(record.day, _today);
    });

    test('an İhtiyaç purchase is an İhtiyaç expense', () async {
      await setUpKese();
      final item = await kese.teraziBuy(draft(TeraziNeed.ihtiyac));
      final record = (await records()).singleWhere(
        (r) => r.id == item.recordId,
      );
      expect(record.expenseCategory, ExpenseCategory.ihtiyac);
    });

    test('wait, wait more and give up', () async {
      await setUpKese();
      final waiting = await kese.teraziWait(draft(TeraziNeed.heves));
      expect(waiting.status, TeraziStatus.waiting);
      expect(waiting.waitUntil, clock.nowUtc().add(const Duration(hours: 48)));

      clock.advance(const Duration(hours: 50));
      await kese.waitMore('item');
      final more = (await TeraziRepo(db).get('item'))!;
      expect(more.waitUntil, clock.nowUtc().add(const Duration(hours: 48)));
      expect(more.decidedAt, waiting.decidedAt);

      await kese.teraziGiveUp(more);
      final given = (await TeraziRepo(db).get('item'))!;
      expect(given.status, TeraziStatus.givenUp);
      expect(given.waitUntil, isNull);
      expect(await records(), hasLength(2)); // Devir and opening only.
    });
  });

  group('records and meta', () {
    test('regret answers and dismissals are stored', () async {
      await setUpKese();
      final r = MoneyRecord(
        id: 'r',
        kind: MoneyKind.expense,
        amountKurus: 2000 * tl,
        day: _today,
        expenseCategory: ExpenseCategory.keyif,
        createdAt: clock.nowUtc(),
      );
      await kese.addRecord(r);
      await kese.answerRegret('r', RegretAnswer.kismen);
      expect(
        (await MoneyRecordsRepo(db).get('r'))!.regret,
        RegretAnswer.kismen,
      );
      await kese.dismissRegret('r');
      expect((await MoneyRecordsRepo(db).get('r'))!.regretDismissed, isTrue);
      await kese.updateRecord(r.copyWith(amountKurus: 2500 * tl));
      expect((await MoneyRecordsRepo(db).get('r'))!.amountKurus, 2500 * tl);
    });

    test('confirmSalary records a Maaş today', () async {
      await setUpKese();
      await kese.confirmSalary(51000 * tl);
      final maas = (await records()).singleWhere(
        (r) => r.incomeCategory == IncomeCategory.maas,
      );
      expect(maas.amountKurus, 51000 * tl);
      expect(maas.day, _today);
      expect(maas.kind, MoneyKind.income);
    });

    test('snoozeSalaryCard hides it until tomorrow', () async {
      await setUpKese();
      await kese.snoozeSalaryCard();
      expect(
        (await MoneyMetaRepo(db).meta()).salarySnoozedUntil,
        _today.addDays(1),
      );
    });

    test('markKarneSeen and updateSettings', () async {
      await setUpKese();
      await kese.markKarneSeen(const LocalDay(2026, 11, 15));
      expect((await MoneyMetaRepo(db).meta()).seenKarnes, {'2026-11-15'});
      final s = (await MoneyMetaRepo(db).settings())!.copyWith(payday: 1);
      await kese.updateSettings(s);
      expect((await MoneyMetaRepo(db).settings())!.payday, 1);
    });
  });

  group('double taps and links (Y14)', () {
    TeraziItem draft() => TeraziItem(
      id: 'item',
      name: 'Kulaklık',
      priceKurus: 2400 * tl,
      need: TeraziNeed.isterim,
      frequency: TeraziFrequency.haftada,
      benefit: 4,
      status: TeraziStatus.waiting,
      decidedAt: DateTime.utc(2026, 12, 1),
    );

    Future<List<MoneyRecord>> expenses() async => [
      for (final r in await records())
        if (r.kind == MoneyKind.expense) r,
    ];

    test('confirmSalary twice on one day writes one Maaş', () async {
      await setUpKese();
      await kese.confirmSalary(50000 * tl);
      await kese.confirmSalary(50000 * tl);
      final maas = (await records()).where(
        (r) => r.incomeCategory == IncomeCategory.maas,
      );
      expect(maas, hasLength(1));
    });

    test('confirmSalary the next day writes another Maaş', () async {
      await setUpKese();
      await kese.confirmSalary(50000 * tl);
      clock.advance(const Duration(days: 1));
      await kese.confirmSalary(50000 * tl);
      final maas = (await records()).where(
        (r) => r.incomeCategory == IncomeCategory.maas,
      );
      expect(maas, hasLength(2));
    });

    test('teraziBuy twice writes one expense', () async {
      await setUpKese();
      final first = await kese.teraziBuy(draft());
      final second = await kese.teraziBuy(draft());
      expect(await expenses(), hasLength(1));
      expect(second, first);
      expect(await TeraziRepo(db).all(), [first]);
    });

    test('buying a waiting item still works, once', () async {
      await setUpKese();
      final waiting = await kese.teraziWait(draft());
      final bought = await kese.teraziBuy(waiting);
      await kese.teraziBuy(waiting);
      expect(bought.status, TeraziStatus.bought);
      expect((await expenses()).single.id, bought.recordId);
    });

    test('teraziWait twice keeps the first wait', () async {
      await setUpKese();
      final first = await kese.teraziWait(draft());
      clock.advance(const Duration(hours: 1));
      final second = await kese.teraziWait(draft());
      expect(second, first);
      expect(await TeraziRepo(db).all(), [first]);
    });

    test('teraziGiveUp twice keeps the first decision', () async {
      await setUpKese();
      await kese.teraziGiveUp(draft());
      final first = (await TeraziRepo(db).get('item'))!;
      clock.advance(const Duration(hours: 1));
      await kese.teraziGiveUp(draft());
      expect(await TeraziRepo(db).all(), [first]);
      expect(first.status, TeraziStatus.givenUp);
    });

    test('a bought item is not given up afterwards', () async {
      await setUpKese();
      final bought = await kese.teraziBuy(draft());
      await kese.teraziGiveUp(draft());
      expect(await TeraziRepo(db).get('item'), bought);
    });

    test('deleting a Terazi purchase deletes its item', () async {
      await setUpKese();
      final bought = await kese.teraziBuy(draft());
      final record = (await expenses()).single;
      expect(record.id, bought.recordId);

      await kese.deleteRecord(record);

      expect(await expenses(), isEmpty);
      expect(await TeraziRepo(db).get('item'), isNull);
    });

    test('waitMore and archiveGoal still update', () async {
      await setUpKese();
      await kese.teraziWait(draft());
      clock.advance(const Duration(hours: 50));
      await kese.waitMore('item');
      expect(
        (await TeraziRepo(db).get('item'))!.waitUntil,
        clock.nowUtc().add(const Duration(hours: 48)),
      );
      await kese.putGoal(
        const MoneyGoal(
          id: 'pc',
          name: 'Bilgisayar',
          targetKurus: 40000 * tl,
          createdDay: _today,
        ),
      );
      await kese.archiveGoal('pc');
      expect((await MoneyGoalsRepo(db).get('pc'))!.archived, isTrue);
    });
  });

  test('formatMonths floors to one decimal with a comma', () {
    expect(formatMonths(3.2), '3,2');
    expect(formatMonths(2.97), '2,9');
    expect(formatMonths(6), '6,0');
    expect(formatMonths(0), '0,0');
  });

  group('providers', () {
    late ProviderContainer container;

    ProviderContainer open(FixedClock c) {
      final made = ProviderContainer(
        overrides: [
          dbProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(c),
        ],
      );
      addTearDown(made.dispose);
      return made;
    }

    /// Waits until every input of the Bugün card has loaded.
    Future<KeseTodayCard?> card(ProviderContainer c) async {
      Future<T> load<T>(ProviderListenable<Future<T>> p) =>
          c.listen(p, (_, _) {}).read();
      await load(moneyRecordsProvider.future);
      await load(keseSettingsProvider.future);
      await load(keseMetaProvider.future);
      await load(teraziItemsProvider.future);
      await load(todayProvider.future);
      final sub = c.listen(keseTodayCardProvider, (_, _) {});
      await pumpEventQueue();
      expect(c.read(periodsProvider).hasValue, isTrue);
      return sub.read();
    }

    /// Setup on 20 Nov (no Maaş), payday 15: the salary is expected 15 Dec.
    Future<void> seed() async {
      await MoneyMetaRepo(db).putSettings(
        const KeseSettings(
          netSalaryKurus: 50000 * tl,
          payday: 15,
          setupDay: LocalDay(2026, 11, 20),
        ),
      );
    }

    MoneyRecord maas(LocalDay day) => MoneyRecord(
      id: 'maas-${day.toIso()}',
      kind: MoneyKind.income,
      amountKurus: 50000 * tl,
      day: day,
      incomeCategory: IncomeCategory.maas,
      createdAt: DateTime.utc(2026, 11, 1),
    );

    test('no card before setup', () async {
      container = open(_clock());
      expect(await card(container), isNull);
      expect(container.read(periodsProvider).value, isEmpty);
    });

    test('the salary card shows from 3 days before payday', () async {
      await seed();
      expect(await card(open(_clock(const LocalDay(2026, 12, 11)))), isNull);
      final due = await card(open(_clock(const LocalDay(2026, 12, 12))));
      expect(due, isA<SalaryCard>());
      expect((due! as SalaryCard).expectedPayday, const LocalDay(2026, 12, 15));
    });

    test('a snoozed salary card returns tomorrow', () async {
      await seed();
      await MoneyMetaRepo(db)
          .putMeta(const KeseMeta(salarySnoozedUntil: LocalDay(2026, 12, 14)));
      expect(await card(open(_clock(const LocalDay(2026, 12, 13)))), isNull);
      expect(
        await card(open(_clock(const LocalDay(2026, 12, 14)))),
        isA<SalaryCard>(),
      );
    });

    test('set up on 13 Dec with this month\'s salary in hand ("Evet"): no '
        'salary card for 15 Dec; it comes for 15 Jan', () async {
      Future<void> setUp({required bool received}) =>
          MoneyMetaRepo(db).putSettings(
            KeseSettings(
              netSalaryKurus: 50000 * tl,
              payday: 15,
              setupDay: const LocalDay(2026, 12, 13),
              setupSalaryReceived: received,
            ),
          );
      await setUp(received: true);
      for (final day in [
        const LocalDay(2026, 12, 13),
        const LocalDay(2026, 12, 15),
        const LocalDay(2026, 12, 28),
      ]) {
        expect(await card(open(_clock(day))), isNull, reason: '$day');
      }
      final due = await card(open(_clock(const LocalDay(2027, 1, 12))));
      expect((due! as SalaryCard).expectedPayday, const LocalDay(2027, 1, 15));

      // "Hayır": the card asks about 15 Dec right away.
      await setUp(received: false);
      final hayir = await card(open(_clock(const LocalDay(2026, 12, 13))));
      expect(
        (hayir! as SalaryCard).expectedPayday,
        const LocalDay(2026, 12, 15),
      );
    });

    test('a Maaş dated from payday − 10 days answers the card', () async {
      await seed();
      // Entered ahead of time: future-dated, so it starts no period yet.
      await MoneyRecordsRepo(db).put(maas(const LocalDay(2026, 12, 16)));
      expect(await card(open(_clock(const LocalDay(2026, 12, 13)))), isNull);
    });

    test('priority: salary, karne, waiting, regret', () async {
      await MoneyMetaRepo(db).putSettings(
        const KeseSettings(
          netSalaryKurus: 50000 * tl,
          payday: 15,
          setupDay: LocalDay(2026, 10, 20),
        ),
      );
      // A salary on the setup day gives the first period a karne; the one
      // on 15 Nov closes it, so a karne is due. The open period started
      // 15 Nov expects 15 Dec, so the salary card is due on 13 Dec.
      await MoneyRecordsRepo(db).put(maas(const LocalDay(2026, 10, 20)));
      await MoneyRecordsRepo(db).put(maas(const LocalDay(2026, 11, 15)));
      await MoneyRecordsRepo(db).put(
        MoneyRecord(
          id: 'big',
          kind: MoneyKind.expense,
          amountKurus: 3000 * tl,
          day: const LocalDay(2026, 11, 1),
          expenseCategory: ExpenseCategory.keyif,
          createdAt: DateTime.utc(2026, 11, 1),
        ),
      );
      await TeraziRepo(db).put(
        TeraziItem(
          id: 'wait',
          name: 'Saat',
          priceKurus: 5000 * tl,
          need: TeraziNeed.heves,
          frequency: TeraziFrequency.nadiren,
          benefit: 2,
          status: TeraziStatus.waiting,
          decidedAt: DateTime.utc(2026, 12, 1),
          waitUntil: DateTime.utc(2026, 12, 3),
        ),
      );
      final day = _clock(const LocalDay(2026, 12, 13));

      expect(await card(open(day)), isA<SalaryCard>());

      await MoneyMetaRepo(db)
          .putMeta(const KeseMeta(salarySnoozedUntil: LocalDay(2026, 12, 14)));
      final karne = await card(open(day));
      expect((karne! as KarneCard).period.start, const LocalDay(2026, 10, 20));

      await MoneyMetaRepo(db).putMeta(
        const KeseMeta(
          salarySnoozedUntil: LocalDay(2026, 12, 14),
          seenKarnes: {'2026-10-20'},
        ),
      );
      expect(((await card(open(day)))! as WaitingCard).item.id, 'wait');

      await TeraziRepo(db).delete('wait');
      expect(((await card(open(day)))! as RegretCard).record.id, 'big');
    });

    test('the controller provider queues its celebrations', () async {
      container = open(_clock());
      await container
          .read(keseControllerProvider)
          .completeSetup(
            netSalaryKurus: 50000 * tl,
            payday: 15,
            spendableKurus: 0,
            essentialsEstimateKurus: 10000 * tl,
            cushionKurus: 10000 * tl,
          );
      expect(container.read(celebrationQueueProvider).map((c) => c.title), [
        'Yastık: Kese',
      ]);
    });
  });
}
