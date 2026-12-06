import 'package:flutter_test/flutter_test.dart';
import 'package:mesk/domain/day.dart';
import 'package:mesk/domain/finance/goals_money.dart';
import 'package:mesk/domain/finance/karne.dart';
import 'package:mesk/domain/finance/money.dart';
import 'package:mesk/domain/finance/periods.dart';

const int tl = 100; // kuruş per lira

var _seq = 0;

MoneyRecord rec(
  MoneyKind kind,
  int kurus,
  LocalDay day, {
  IncomeCategory? income,
  ExpenseCategory? expense,
  String? goalId,
  RegretAnswer? regret,
}) => MoneyRecord(
  id: 'r${_seq++}',
  kind: kind,
  amountKurus: kurus,
  day: day,
  incomeCategory: income,
  expenseCategory: expense,
  goalId: goalId,
  regret: regret,
  createdAt: DateTime.utc(2026, 1, 1),
);

MoneyRecord gider(
  int kurus,
  LocalDay day, {
  ExpenseCategory category = ExpenseCategory.keyif,
  String? goalId,
  RegretAnswer? regret,
}) => rec(
  MoneyKind.expense,
  kurus,
  day,
  expense: category,
  goalId: goalId,
  regret: regret,
);

/// A period with only the totals the seal and the Seri read. It was
/// opened by a Maaş unless [salary] is false (the setup period).
Period period(
  LocalDay start, {
  LocalDay? end,
  required int gelen,
  required int giden,
  bool salary = true,
}) => Period(
  start: start,
  end: end,
  expectedEnd: end ?? start.addDays(30),
  carryInKurus: 0,
  gelenKurus: gelen,
  gidenKurus: giden,
  gidenByCategory: {for (final c in ExpenseCategory.values) c: 0},
  toGoalNetKurus: 0,
  records: [
    if (salary)
      rec(MoneyKind.income, gelen, start, income: IncomeCategory.maas),
  ],
);

TeraziItem item(
  String id,
  TeraziStatus status,
  DateTime decidedAt, {
  int priceKurus = 1000 * tl,
}) => TeraziItem(
  id: id,
  name: id,
  priceKurus: priceKurus,
  need: TeraziNeed.isterim,
  frequency: TeraziFrequency.ayda,
  benefit: 3,
  status: status,
  decidedAt: decidedAt,
);

void main() {
  const sep1 = LocalDay(2026, 9, 15);
  const oct1 = LocalDay(2026, 10, 15);
  const nov1 = LocalDay(2026, 11, 15);
  const dec1 = LocalDay(2026, 12, 13);

  group('isabetPercent', () {
    const day = LocalDay(2026, 11, 20);

    test('[evet, kismen, hayir, evet] → 63', () {
      final records = [
        gider(100 * tl, day, regret: RegretAnswer.evet),
        gider(100 * tl, day, regret: RegretAnswer.kismen),
        gider(100 * tl, day, regret: RegretAnswer.hayir),
        gider(100 * tl, day, regret: RegretAnswer.evet),
        gider(100 * tl, day), // unanswered: not counted
      ];
      expect(isabetPercent(records), 63);
    });

    test('no answers → null', () {
      expect(isabetPercent(const []), isNull);
      expect(
        isabetPercent([
          gider(100 * tl, day),
          rec(MoneyKind.income, 45000 * tl, day, income: IncomeCategory.maas),
        ]),
        isNull,
      );
    });
  });

  group('sealFor', () {
    const gelen = 1000 * tl;

    test('r −2 %, 0.5 %, 25 % with isabet 90, 25 % with isabet 70, and '
        '10 % → zor, denk, bereketli, iyi, iyi', () {
      expect(sealFor(birikenKurus: -20 * tl, gelenKurus: gelen), KarneSeal.zor);
      expect(sealFor(birikenKurus: 5 * tl, gelenKurus: gelen), KarneSeal.denk);
      expect(
        sealFor(birikenKurus: 250 * tl, gelenKurus: gelen, isabetPercent: 90),
        KarneSeal.bereketli,
      );
      expect(
        sealFor(birikenKurus: 250 * tl, gelenKurus: gelen, isabetPercent: 70),
        KarneSeal.iyi,
      );
      expect(sealFor(birikenKurus: 100 * tl, gelenKurus: gelen), KarneSeal.iyi);
    });

    test('boundaries: ±1 % is denk, just past is zor / iyi; 20 % with isabet '
        '80 or none is bereketli, just under is iyi; no Gelen is denk', () {
      expect(
        sealFor(birikenKurus: -10 * tl, gelenKurus: gelen),
        KarneSeal.denk,
      );
      expect(sealFor(birikenKurus: 10 * tl, gelenKurus: gelen), KarneSeal.denk);
      expect(sealFor(birikenKurus: -1001, gelenKurus: gelen), KarneSeal.zor);
      expect(sealFor(birikenKurus: 1001, gelenKurus: gelen), KarneSeal.iyi);
      expect(
        sealFor(birikenKurus: 200 * tl, gelenKurus: gelen, isabetPercent: 80),
        KarneSeal.bereketli,
      );
      expect(
        sealFor(birikenKurus: 200 * tl, gelenKurus: gelen),
        KarneSeal.bereketli,
      );
      expect(
        sealFor(birikenKurus: 200 * tl, gelenKurus: gelen, isabetPercent: 79),
        KarneSeal.iyi,
      );
      expect(sealFor(birikenKurus: 19999, gelenKurus: gelen), KarneSeal.iyi);
      expect(sealFor(birikenKurus: -500 * tl, gelenKurus: 0), KarneSeal.denk);
    });

    test('seal labels', () {
      expect(KarneSeal.bereketli.label, 'Bereketli ay');
      expect(KarneSeal.iyi.label, 'İyi ay');
      expect(KarneSeal.denk.label, 'Denk ay');
      expect(KarneSeal.zor.label, 'Zor ay');
    });
  });

  group('seri', () {
    final closed = [
      period(sep1, end: oct1.addDays(-1), gelen: 1000 * tl, giden: 990 * tl),
      period(oct1, end: nov1.addDays(-1), gelen: 1000 * tl, giden: 950 * tl),
      period(nov1, end: dec1.addDays(-1), gelen: 1000 * tl, giden: 700 * tl),
    ];

    test('three closed periods, the newest two with r > 1 % → 2; an open '
        'period does not count', () {
      // The oldest saves exactly 1 %, which is not more than 1 %.
      expect(seri(closed), 2);
      final saving = period(dec1, gelen: 1000 * tl, giden: 0);
      final losing = period(dec1, gelen: 1000 * tl, giden: 2000 * tl);
      expect(seri([...closed, saving]), 2);
      expect(seri([...closed, losing]), 2);
    });

    test(
      'a newest closed period at r ≤ 1 % or without Gelen ends the Seri',
      () {
        expect(
          seri([
            ...closed,
            period(dec1, end: dec1.addDays(20), gelen: 0, giden: 0),
          ]),
          0,
        );
        expect(seri(const []), 0);
      },
    );

    test('the setup period (not opened by a Maaş) neither counts nor '
        'breaks the Seri', () {
      final setupSaved = period(
        sep1,
        end: oct1.addDays(-1),
        gelen: 1000 * tl,
        giden: 0,
        salary: false,
      );
      final setupLost = period(
        sep1,
        end: oct1.addDays(-1),
        gelen: 1000 * tl,
        giden: 2000 * tl,
        salary: false,
      );
      final saved = [
        period(oct1, end: nov1.addDays(-1), gelen: 1000 * tl, giden: 500 * tl),
        period(nov1, end: dec1.addDays(-1), gelen: 1000 * tl, giden: 500 * tl),
      ];
      expect(seri([setupSaved]), 0);
      expect(seri([setupSaved, period(dec1, gelen: 1, giden: 0)]), 0);
      expect(seri([setupSaved, ...saved]), 2);
      expect(seri([setupLost, ...saved]), 2);
    });
  });

  group('karneDue', () {
    final periods = [
      period(oct1, end: nov1.addDays(-1), gelen: 1, giden: 0),
      period(nov1, end: dec1.addDays(-1), gelen: 1, giden: 0),
      period(dec1, gelen: 1, giden: 0),
    ];

    test('the newest closed period when none is seen; never the open one', () {
      expect(karneDue(periods, const KeseMeta())?.start, nov1);
      expect(karneDue([periods.last], const KeseMeta()), isNull);
    });

    test('never offers the setup period (not opened by a Maaş)', () {
      final setup = period(
        oct1,
        end: nov1.addDays(-1),
        gelen: 1,
        giden: 0,
        salary: false,
      );
      expect(
        karneDue([setup, period(nov1, gelen: 1, giden: 0)], const KeseMeta()),
        isNull,
      );
      expect(
        karneDue([
          setup,
          period(nov1, end: dec1.addDays(-1), gelen: 1, giden: 0),
          period(dec1, gelen: 1, giden: 0),
        ], KeseMeta(seenKarnes: {nov1.toIso()})),
        isNull,
      );
    });

    test('skips seen karnes', () {
      expect(
        karneDue(periods, KeseMeta(seenKarnes: {nov1.toIso()}))?.start,
        oct1,
      );
      expect(
        karneDue(periods, KeseMeta(seenKarnes: {nov1.toIso(), oct1.toIso()})),
        isNull,
      );
    });
  });

  group('karneFor', () {
    const keseSettings = KeseSettings(
      netSalaryKurus: 45000 * tl,
      payday: 15,
      setupDay: nov1,
    );
    final nov20 = nov1.addDays(5);
    final records = [
      rec(MoneyKind.income, 45000 * tl, nov1, income: IncomeCategory.maas),
      rec(MoneyKind.goalOpening, 50000 * tl, nov1, goalId: 'yastik'),
      rec(MoneyKind.toGoal, 5000 * tl, nov20, goalId: 'yastik'),
      rec(MoneyKind.toGoal, 3000 * tl, nov20, goalId: 'pc'),
      rec(MoneyKind.fromGoal, 1000 * tl, nov20, goalId: 'pc'),
      gider(15000 * tl, nov20, category: ExpenseCategory.sabit),
      gider(
        5000 * tl,
        nov20,
        category: ExpenseCategory.ihtiyac,
        regret: RegretAnswer.evet,
      ),
      gider(2000 * tl, nov20, regret: RegretAnswer.hayir),
      // Paid from a goal: outside Giden, but its answer counts for İsabet.
      gider(4000 * tl, nov20, goalId: 'pc', regret: RegretAnswer.kismen),
      // The next period: a Maaş, and a Yastık deposit after the close.
      rec(MoneyKind.income, 45000 * tl, dec1, income: IncomeCategory.maas),
      rec(MoneyKind.toGoal, 9000 * tl, dec1.addDays(1), goalId: 'yastik'),
    ];
    final items = [
      item('in1', TeraziStatus.givenUp, DateTime.utc(2026, 11, 20, 12)),
      item(
        'in2',
        TeraziStatus.givenUp,
        DateTime.utc(2026, 12, 12, 12),
        priceKurus: 1500 * tl,
      ),
      item('before', TeraziStatus.givenUp, DateTime.utc(2026, 11, 14, 12)),
      item('after', TeraziStatus.givenUp, DateTime.utc(2026, 12, 13, 12)),
      item('bought', TeraziStatus.bought, DateTime.utc(2026, 11, 21, 12)),
      item('waiting', TeraziStatus.waiting, DateTime.utc(2026, 11, 22, 12)),
    ];

    test('derives every line from the closed period and its records', () {
      final periods = derivePeriods(
        records,
        keseSettings,
        const LocalDay(2026, 12, 20),
      );
      final k = karneFor(
        periods.first,
        allRecords: records,
        items: items,
        yastikGoalId: 'yastik',
        essentialsKurus: 20000 * tl,
      );
      expect(k.period.start, nov1);
      // Biriken = Gelen 45.000 − Giden 22.000.
      expect(k.birikenKurus, 23000 * tl);
      expect(k.birikenPercent, 51);
      // Hedeflere = toGoal 8.000 − fromGoal 1.000; artan is the rest.
      expect(k.hedeflereKurus, 7000 * tl);
      expect(k.artanKurus, 16000 * tl);
      // (evet + 0.5 kısmen) ÷ 3 answers.
      expect(k.isabetPercent, 50);
      // Yastık at close: 50.000 + 5.000, not the deposit after it.
      expect(k.yastikMonths, 2.75);
      expect(k.mertebe, YastikMertebe.kese);
      expect(k.kurtarilanKurus, 2500 * tl);
      expect(k.seal, KarneSeal.iyi);
    });

    test('no Gelen → birikenPercent null', () {
      final p = period(nov1, end: dec1.addDays(-1), gelen: 0, giden: 100 * tl);
      final k = karneFor(
        p,
        allRecords: const [],
        items: const [],
        yastikGoalId: 'yastik',
        essentialsKurus: 20000 * tl,
      );
      expect(k.birikenKurus, -100 * tl);
      expect(k.birikenPercent, isNull);
      expect(k.isabetPercent, isNull);
      expect(k.kurtarilanKurus, 0);
      expect(k.mertebe, YastikMertebe.bos);
    });
  });
}
