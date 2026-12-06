import 'package:flutter_test/flutter_test.dart';
import 'package:mesk/domain/day.dart';
import 'package:mesk/domain/finance/goals_money.dart';
import 'package:mesk/domain/finance/money.dart';
import 'package:mesk/domain/finance/periods.dart';

const int tl = 100; // kuruş per lira

var _seq = 0;

MoneyRecord rec(
  MoneyKind kind,
  int kurus, {
  LocalDay day = const LocalDay(2026, 12, 1),
  String? goalId,
  IncomeCategory? income,
  ExpenseCategory? expense,
}) => MoneyRecord(
  id: 'r${_seq++}',
  kind: kind,
  amountKurus: kurus,
  day: day,
  goalId: goalId,
  incomeCategory: income,
  expenseCategory: expense,
  createdAt: DateTime.utc(2026, 1, 1),
);

MoneyGoal goal({
  int? target = 40000 * tl,
  LocalDay? deadline,
  bool isYastik = false,
  bool archived = false,
}) => MoneyGoal(
  id: 'g',
  name: 'Bilgisayar',
  targetKurus: target,
  deadline: deadline,
  isYastik: isYastik,
  archived: archived,
  createdDay: const LocalDay(2026, 11, 1),
);

void main() {
  const dec5 = LocalDay(2026, 12, 5);

  group('goalBalanceKurus', () {
    test('goalOpening 10.000 + toGoal 3.000 − fromGoal 1.000 − a goal-funded '
        'expense of 2.000 → 10.000 ₺', () {
      final records = [
        rec(MoneyKind.goalOpening, 10000 * tl, goalId: 'g'),
        rec(MoneyKind.toGoal, 3000 * tl, goalId: 'g'),
        rec(MoneyKind.fromGoal, 1000 * tl, goalId: 'g'),
        rec(
          MoneyKind.expense,
          2000 * tl,
          goalId: 'g',
          expense: ExpenseCategory.keyif,
        ),
        // Other goals and plain records do not count.
        rec(MoneyKind.toGoal, 500 * tl, goalId: 'other'),
        rec(MoneyKind.expense, 700 * tl, expense: ExpenseCategory.ihtiyac),
        rec(MoneyKind.income, 45000 * tl, income: IncomeCategory.maas),
      ];
      expect(goalBalanceKurus('g', records), 10000 * tl);
    });
  });

  group('reached and active goals (Y19)', () {
    test('goalReachedDay is the first day the running balance met the '
        'target; null when it never did', () {
      final records = [
        rec(MoneyKind.goalOpening, 30000 * tl, goalId: 'g'),
        rec(
          MoneyKind.toGoal,
          10000 * tl,
          goalId: 'g',
          day: const LocalDay(2026, 12, 3),
        ),
        rec(
          MoneyKind.fromGoal,
          40000 * tl,
          goalId: 'g',
          day: const LocalDay(2026, 12, 4),
        ),
      ];
      expect(goalReachedDay(goal(), records), const LocalDay(2026, 12, 3));
      expect(goalReachedDay(goal(), records.take(1).toList()), isNull);
      expect(goalReachedDay(goal(target: null), records), isNull);
    });

    test('a goal stays reached after its money is spent; reached and '
        'archived goals are not active', () {
      final spent = [
        rec(MoneyKind.goalOpening, 40000 * tl, goalId: 'g'),
        rec(
          MoneyKind.expense,
          40000 * tl,
          goalId: 'g',
          expense: ExpenseCategory.ihtiyac,
          day: const LocalDay(2026, 12, 2),
        ),
      ];
      expect(goalBalanceKurus('g', spent), 0);
      expect(isReachedGoal(goal(), spent), isTrue);
      expect(isActiveGoal(goal(), spent), isFalse);
      final below = [rec(MoneyKind.goalOpening, 39999 * tl, goalId: 'g')];
      expect(isReachedGoal(goal(), below), isFalse);
      expect(isActiveGoal(goal(), below), isTrue);
      expect(isActiveGoal(goal(archived: true), below), isFalse);
    });

    test('Yastık is never reached and active until archived', () {
      final y = goal(target: null, isYastik: true);
      final records = [rec(MoneyKind.goalOpening, 1000000 * tl, goalId: 'g')];
      expect(isReachedGoal(y, records), isFalse);
      expect(isActiveGoal(y, records), isTrue);
    });
  });

  group('overdrawsGoal (Y20)', () {
    final opening = rec(MoneyKind.goalOpening, 10000 * tl, goalId: 'g');
    final out = rec(MoneyKind.fromGoal, 4000 * tl, goalId: 'g');

    test('a change that takes a goal below 0 overdraws it', () {
      final more = out.copyWith(amountKurus: 12000 * tl);
      expect(overdrawsGoal([opening, out], [opening, more]), isTrue);
      expect(overdrawsGoal([opening, out], [opening, out]), isFalse);
      // Deleting the deposit the withdrawal came from.
      expect(overdrawsGoal([opening, out], [out]), isTrue);
    });

    test('a goal already below 0 may move up, not further down', () {
      final legacy = [rec(MoneyKind.fromGoal, 5000 * tl, goalId: 'g')];
      final better = [...legacy, rec(MoneyKind.toGoal, 1000 * tl, goalId: 'g')];
      expect(overdrawsGoal(legacy, better), isFalse);
      expect(overdrawsGoal(better, legacy), isTrue);
    });
  });

  group('monthlyNeedKurus', () {
    const dec15 = LocalDay(2026, 12, 15); // the open period's next payday

    test('target 40.000 ₺, balance 18.000 ₺, deadline five paydays away → '
        '4.400 ₺', () {
      // Paydays 15 Dec, 15 Jan, 15 Feb, 15 Mar, 15 Apr.
      final g = goal(deadline: const LocalDay(2027, 4, 30));
      expect(monthlyNeedKurus(g, 18000 * tl, dec5, dec15), 4400 * tl);
    });

    test('rounds up to 10 ₺', () {
      // 10.001 ₺ over 3 paydays = 3.333,67 ₺ → 3.340 ₺.
      final g = goal(target: 10001 * tl, deadline: const LocalDay(2027, 2, 15));
      expect(monthlyNeedKurus(g, 0, dec5, dec15), 3340 * tl);
    });

    test('counts from the expected next payday, not the calendar: after an '
        'early salary on 13 Dec, 15 Dec is not another payday', () {
      final g = goal(target: 20000 * tl, deadline: const LocalDay(2027, 2, 15));
      // Paydays 15 Jan and 15 Feb → 10.000 ₺ (not 3 months).
      expect(
        monthlyNeedKurus(
          g,
          0,
          const LocalDay(2026, 12, 14),
          const LocalDay(2027, 1, 15),
        ),
        10000 * tl,
      );
    });

    test('a payday on the deadline counts; a past deadline counts as one '
        'month', () {
      final g = goal(deadline: dec15);
      expect(monthlyNeedKurus(g, 0, dec5, dec15), 40000 * tl);
      final late = goal(deadline: const LocalDay(2026, 11, 1));
      expect(monthlyNeedKurus(late, 30000 * tl, dec5, dec15), 10000 * tl);
    });

    test('undated goals → null; a reached goal needs 0', () {
      expect(monthlyNeedKurus(goal(), 0, dec5, dec15), isNull);
      final g = goal(deadline: const LocalDay(2027, 4, 30));
      expect(monthlyNeedKurus(g, 40000 * tl, dec5, dec15), 0);
    });
  });

  group('projectedGoalDate', () {
    test('remaining 22.000 ₺ at 3.000 ₺ a month from 5 Dec 2026 → '
        '5 Aug 2027 (8 months)', () {
      expect(
        projectedGoalDate(22000 * tl, 3000 * tl, dec5),
        const LocalDay(2027, 8, 5),
      );
    });

    test(
      'null when the monthly allocation is 0; today when nothing is left',
      () {
        expect(projectedGoalDate(22000 * tl, 0, dec5), isNull);
        expect(projectedGoalDate(0, 3000 * tl, dec5), dec5);
      },
    );

    test('null beyond 1200 months; 1200 months still has a date', () {
      expect(projectedGoalDate(1201 * tl, 1 * tl, dec5), isNull);
      expect(
        projectedGoalDate(1200 * tl, 1 * tl, dec5),
        const LocalDay(2126, 12, 5),
      );
    });

    test('clamps to the end of a shorter month', () {
      expect(
        projectedGoalDate(1000 * tl, 1000 * tl, const LocalDay(2027, 1, 31)),
        const LocalDay(2027, 2, 28),
      );
    });
  });

  group('averageEssentialsKurus', () {
    const s = KeseSettings(
      netSalaryKurus: 45000 * tl,
      payday: 15,
      essentialsEstimateKurus: 25000 * tl,
      setupDay: LocalDay(2026, 8, 15),
    );

    test('averages Sabit + İhtiyaç over the last 3 closed periods', () {
      MoneyRecord maas(LocalDay d) => rec(
        MoneyKind.income,
        45000 * tl,
        day: d,
        income: IncomeCategory.maas,
      );
      MoneyRecord gider(int lira, LocalDay d, ExpenseCategory c, [String? g]) =>
          rec(MoneyKind.expense, lira * tl, day: d, expense: c, goalId: g);
      final periods = derivePeriods(
        [
          maas(const LocalDay(2026, 8, 15)),
          gider(100, const LocalDay(2026, 8, 20), ExpenseCategory.sabit),
          maas(const LocalDay(2026, 9, 15)),
          gider(200, const LocalDay(2026, 9, 20), ExpenseCategory.sabit),
          maas(const LocalDay(2026, 10, 15)),
          gider(300, const LocalDay(2026, 10, 20), ExpenseCategory.ihtiyac),
          maas(const LocalDay(2026, 11, 15)),
          gider(150, const LocalDay(2026, 11, 20), ExpenseCategory.sabit),
          gider(250, const LocalDay(2026, 11, 21), ExpenseCategory.ihtiyac),
          gider(999, const LocalDay(2026, 11, 22), ExpenseCategory.keyif),
          gider(
            5000,
            const LocalDay(2026, 11, 23),
            ExpenseCategory.ihtiyac,
            'g',
          ),
          maas(const LocalDay(2026, 12, 15)),
          gider(7000, const LocalDay(2026, 12, 16), ExpenseCategory.sabit),
        ],
        s,
        const LocalDay(2026, 12, 20),
      );
      expect(periods.where((p) => !p.isOpen), hasLength(4));
      // Sep 200, Oct 300, Nov 400 → 300.
      expect(averageEssentialsKurus(periods, s), 300 * tl);
    });

    test('ignores a closed setup period that did not start with a Maaş', () {
      const setup = KeseSettings(
        netSalaryKurus: 45000 * tl,
        payday: 15,
        essentialsEstimateKurus: 25000 * tl,
        setupDay: LocalDay(2026, 12, 10),
      );
      final periods = derivePeriods(
        [
          rec(
            MoneyKind.expense,
            900 * tl,
            day: const LocalDay(2026, 12, 11),
            expense: ExpenseCategory.ihtiyac,
          ),
          rec(
            MoneyKind.income,
            45000 * tl,
            day: const LocalDay(2026, 12, 15),
            income: IncomeCategory.maas,
          ),
        ],
        setup,
        const LocalDay(2026, 12, 20),
      );
      expect(periods.first.isOpen, isFalse);
      expect(periods.first.end, const LocalDay(2026, 12, 14));
      expect(averageEssentialsKurus(periods, setup), 25000 * tl);
    });

    test('falls back to the estimate, then to 60 % of the salary', () {
      final open = derivePeriods(const [], s, const LocalDay(2026, 8, 20));
      expect(averageEssentialsKurus(open, s), 25000 * tl);
      final noEstimate = s.copyWith(essentialsEstimateKurus: null);
      expect(averageEssentialsKurus(open, noEstimate), 27000 * tl);
      expect(averageEssentialsKurus(const [], noEstimate), 27000 * tl);
    });
  });

  group('Yastık', () {
    test('yastikMonths divides the balance by essentials', () {
      expect(yastikMonths(54000 * tl, 30000 * tl), closeTo(1.8, 1e-9));
      expect(yastikMonths(0, 30000 * tl), 0);
    });

    test(
      'yastikMertebe: 0.99 → bos, 1.0 → kese, 3.0 → sandik, 6.0 → hazine',
      () {
        expect(yastikMertebe(-0.5), YastikMertebe.bos);
        expect(yastikMertebe(double.nan), YastikMertebe.bos);
        expect(yastikMertebe(0), YastikMertebe.bos);
        expect(yastikMertebe(0.99), YastikMertebe.bos);
        expect(yastikMertebe(1.0), YastikMertebe.kese);
        expect(yastikMertebe(2.99), YastikMertebe.kese);
        expect(yastikMertebe(3.0), YastikMertebe.sandik);
        expect(yastikMertebe(5.99), YastikMertebe.sandik);
        expect(yastikMertebe(6.0), YastikMertebe.hazine);
        expect(yastikMertebe(40), YastikMertebe.hazine);
      },
    );

    test('mertebe names', () {
      expect(YastikMertebe.values.map((m) => m.label), [
        'Boş kese',
        'Kese',
        'Sandık',
        'Hazine',
      ]);
    });

    test('nextMertebe: balance 54.000 ₺ with essentials 30.000 ₺ (1,8 months) '
        '→ next Sandık, left 36.000 ₺', () {
      final n = nextMertebe(54000 * tl, 30000 * tl);
      expect(n?.next, YastikMertebe.sandik);
      expect(n?.leftKurus, 36000 * tl);
    });

    test('nextMertebe from empty → Kese; exactly on a threshold → the one '
        'after; null at Hazine', () {
      expect(nextMertebe(0, 30000 * tl), (
        next: YastikMertebe.kese,
        leftKurus: 30000 * tl,
      ));
      expect(nextMertebe(90000 * tl, 30000 * tl), (
        next: YastikMertebe.hazine,
        leftKurus: 90000 * tl,
      ));
      expect(nextMertebe(180000 * tl, 30000 * tl), isNull);
    });
  });
}
