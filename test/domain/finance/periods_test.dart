import 'package:flutter_test/flutter_test.dart';
import 'package:mesk/domain/day.dart';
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
}) => MoneyRecord(
  id: 'r${_seq++}',
  kind: kind,
  amountKurus: kurus,
  day: day,
  incomeCategory: income,
  expenseCategory: expense,
  goalId: goalId,
  createdAt: DateTime.utc(2026, 1, 1).add(Duration(minutes: _seq)),
);

MoneyRecord maas(int kurus, LocalDay day) =>
    rec(MoneyKind.income, kurus, day, income: IncomeCategory.maas);
MoneyRecord devir(int kurus, LocalDay day) =>
    rec(MoneyKind.income, kurus, day, income: IncomeCategory.devir);
MoneyRecord gider(
  int kurus,
  LocalDay day, [
  ExpenseCategory c = ExpenseCategory.ihtiyac,
  String? goalId,
]) => rec(MoneyKind.expense, kurus, day, expense: c, goalId: goalId);

KeseSettings settings({required LocalDay setup, int payday = 15}) =>
    KeseSettings(netSalaryKurus: 45000 * tl, payday: payday, setupDay: setup);

void main() {
  group('clampedDay', () {
    test('clamps 31 to the end of February, leap years included', () {
      expect(clampedDay(2027, 2, 31), const LocalDay(2027, 2, 28));
      expect(clampedDay(2028, 2, 31), const LocalDay(2028, 2, 29));
      expect(clampedDay(2026, 4, 31), const LocalDay(2026, 4, 30));
      expect(clampedDay(2026, 12, 15), const LocalDay(2026, 12, 15));
    });
  });

  group('nominalPayday', () {
    test('picks the closest of the previous, this and next month', () {
      expect(
        nominalPayday(const LocalDay(2026, 12, 13), 15),
        const LocalDay(2026, 12, 15),
      );
      expect(
        nominalPayday(const LocalDay(2026, 11, 20), 15),
        const LocalDay(2026, 11, 15),
      );
      expect(
        nominalPayday(const LocalDay(2027, 3, 2), 31),
        const LocalDay(2027, 2, 28),
      );
      expect(
        nominalPayday(const LocalDay(2027, 1, 2), 31),
        const LocalDay(2026, 12, 31),
      );
    });

    test('a tie goes to the later payday', () {
      // 15 Nov and 15 Dec are both 15 days from 30 Nov.
      expect(
        nominalPayday(const LocalDay(2026, 11, 30), 15),
        const LocalDay(2026, 12, 15),
      );
    });
  });

  group('expectedNextPayday', () {
    test('start 13 Dec 2026 with payday 15 → 15 Jan 2027', () {
      expect(
        expectedNextPayday(const LocalDay(2026, 12, 13), 15),
        const LocalDay(2027, 1, 15),
      );
    });

    // The plan's example "start 15 Jan with payday 31 → 28 Feb" contradicts
    // the nearest-payday rule: 31 Dec is 15 days away and 31 Jan 16. This
    // pins the rule; the next test covers the February clamp.
    test('start 15 Jan with payday 31 → 31 Jan (31 Dec is nearer)', () {
      expect(
        expectedNextPayday(const LocalDay(2027, 1, 15), 31),
        const LocalDay(2027, 1, 31),
      );
    });

    test('early salary on Fri 29 Jan with payday 31 → 28 Feb 2027', () {
      expect(
        expectedNextPayday(const LocalDay(2027, 1, 29), 31),
        const LocalDay(2027, 2, 28),
      );
      expect(
        expectedNextPayday(const LocalDay(2027, 1, 16), 31),
        const LocalDay(2027, 2, 28),
      );
    });

    test('start 2 Mar with payday 31 → 31 Mar', () {
      expect(
        expectedNextPayday(const LocalDay(2027, 3, 2), 31),
        const LocalDay(2027, 3, 31),
      );
    });

    test('start 1 Dec with payday 1 → 1 Jan', () {
      expect(
        expectedNextPayday(const LocalDay(2026, 12, 1), 1),
        const LocalDay(2027, 1, 1),
      );
    });
  });

  group('derivePeriods', () {
    const nov15 = LocalDay(2026, 11, 15);
    const dec13 = LocalDay(2026, 12, 13);
    const today = LocalDay(2026, 12, 20);

    test('two Maaş records on 15 Nov and 13 Dec → two periods; the first '
        'ends 12 Dec, the second is open with expectedEnd 14 Jan', () {
      final ps = derivePeriods(
        [maas(45000 * tl, nov15), maas(45000 * tl, dec13)],
        settings(setup: nov15),
        today,
      );
      expect(ps, hasLength(2));
      expect(ps[0].start, nov15);
      expect(ps[0].end, const LocalDay(2026, 12, 12));
      expect(ps[0].expectedEnd, const LocalDay(2026, 12, 12));
      expect(ps[0].isOpen, isFalse);
      expect(ps[1].start, dec13);
      expect(ps[1].end, isNull);
      expect(ps[1].isOpen, isTrue);
      expect(ps[1].expectedEnd, const LocalDay(2027, 1, 14));
    });

    test('Devir 10.000 on setup day 20 Nov, an expense of 2.000, then a Maaş '
        'of 45.000 on 15 Dec → carry-in 8.000 and Kalan 53.000', () {
      const nov20 = LocalDay(2026, 11, 20);
      final ps = derivePeriods(
        [
          devir(10000 * tl, nov20),
          gider(2000 * tl, const LocalDay(2026, 11, 25)),
          maas(45000 * tl, const LocalDay(2026, 12, 15)),
        ],
        settings(setup: nov20),
        today,
      );
      expect(ps, hasLength(2));
      expect(ps[0].carryInKurus, 0);
      expect(ps[0].gelenKurus, 10000 * tl);
      expect(ps[0].gidenKurus, 2000 * tl);
      expect(ps[0].kalanKurus, 8000 * tl);
      expect(ps[1].carryInKurus, 8000 * tl);
      expect(ps[1].gelenKurus, 45000 * tl);
      expect(ps[1].kalanKurus, 53000 * tl);
    });

    test('a negative Kalan carries in as negative', () {
      final ps = derivePeriods(
        [
          devir(1000 * tl, nov15),
          gider(1500 * tl, const LocalDay(2026, 11, 20)),
          maas(45000 * tl, dec13),
        ],
        settings(setup: nov15),
        today,
      );
      expect(ps[0].kalanKurus, -500 * tl);
      expect(ps[1].carryInKurus, -500 * tl);
      expect(ps[1].kalanKurus, 44500 * tl);
    });

    test('toGoal 3.000 lowers Kalan by 3.000 and leaves Biriken unchanged; '
        'fromGoal offsets it', () {
      final base = [maas(45000 * tl, nov15), gider(5000 * tl, nov15)];
      final before = derivePeriods(base, settings(setup: nov15), today).last;
      final after = derivePeriods(
        [...base, rec(MoneyKind.toGoal, 3000 * tl, nov15, goalId: 'g')],
        settings(setup: nov15),
        today,
      ).last;
      expect(after.toGoalNetKurus, 3000 * tl);
      expect(after.kalanKurus, before.kalanKurus - 3000 * tl);
      expect(after.birikenKurus, before.birikenKurus);
      expect(after.gelenKurus, before.gelenKurus);
      expect(after.gidenKurus, before.gidenKurus);

      final back = derivePeriods(
        [
          ...base,
          rec(MoneyKind.toGoal, 3000 * tl, nov15, goalId: 'g'),
          rec(MoneyKind.fromGoal, 1000 * tl, nov15, goalId: 'g'),
        ],
        settings(setup: nov15),
        today,
      ).last;
      expect(back.toGoalNetKurus, 2000 * tl);
      expect(back.kalanKurus, before.kalanKurus - 2000 * tl);
    });

    test('a goal-funded expense changes neither Kalan nor Giden', () {
      final base = [maas(45000 * tl, nov15)];
      final before = derivePeriods(base, settings(setup: nov15), today).last;
      final after = derivePeriods(
        [...base, gider(20000 * tl, nov15, ExpenseCategory.keyif, 'laptop')],
        settings(setup: nov15),
        today,
      ).last;
      expect(after.kalanKurus, before.kalanKurus);
      expect(after.gidenKurus, 0);
      expect(after.gidenByCategory[ExpenseCategory.keyif], 0);
      expect(after.records, hasLength(2));
    });

    test('goalOpening counts as neither Gelen nor Giden and leaves Kalan', () {
      final ps = derivePeriods(
        [
          maas(45000 * tl, nov15),
          rec(MoneyKind.goalOpening, 10000 * tl, nov15, goalId: 'yastik'),
        ],
        settings(setup: nov15),
        today,
      );
      expect(ps.single.gelenKurus, 45000 * tl);
      expect(ps.single.gidenKurus, 0);
      expect(ps.single.toGoalNetKurus, 0);
      expect(ps.single.kalanKurus, 45000 * tl);
    });

    test('two Maaş records on the same day → one period start', () {
      final ps = derivePeriods(
        [maas(45000 * tl, dec13), maas(1000 * tl, dec13)],
        settings(setup: dec13),
        today,
      );
      expect(ps, hasLength(1));
      expect(ps.single.gelenKurus, 46000 * tl);
    });

    test('splits Giden by category and lists records newest first', () {
      final a = gider(100 * tl, const LocalDay(2026, 11, 16));
      final b = gider(
        200 * tl,
        const LocalDay(2026, 11, 18),
        ExpenseCategory.sabit,
      );
      final c = gider(
        300 * tl,
        const LocalDay(2026, 11, 17),
        ExpenseCategory.keyif,
      );
      final m = maas(45000 * tl, nov15);
      final p = derivePeriods(
        [a, m, b, c],
        settings(setup: nov15),
        today,
      ).single;
      expect(p.gidenByCategory, {
        ExpenseCategory.sabit: 200 * tl,
        ExpenseCategory.ihtiyac: 100 * tl,
        ExpenseCategory.keyif: 300 * tl,
      });
      expect(p.gidenKurus, 600 * tl);
      expect(p.records.map((r) => r.id), [b.id, c.id, a.id, m.id]);
    });

    test('records dated before the first start belong to the first period', () {
      final early = gider(500 * tl, const LocalDay(2026, 11, 10));
      final ps = derivePeriods(
        [maas(45000 * tl, nov15), early],
        settings(setup: nov15),
        today,
      );
      expect(ps.single.records, contains(early));
      expect(ps.single.gidenKurus, 500 * tl);
    });

    test('the setup day starts a period even before any Maaş', () {
      const nov20 = LocalDay(2026, 11, 20);
      final ps = derivePeriods(const [], settings(setup: nov20), today);
      expect(ps.single.start, nov20);
      expect(ps.single.isOpen, isTrue);
      expect(ps.single.expectedEnd, const LocalDay(2026, 12, 14));
      expect(ps.single.kalanKurus, 0);
    });

    group('a setup period without a Maaş expects the first payday after '
        'the setup day', () {
      LocalDay expectedEndFor(LocalDay setup) => derivePeriods(
        const [],
        settings(setup: setup),
        setup,
      ).single.expectedEnd;

      test('setup 1 Dec, payday 15 → 15 Dec (not 15 Jan)', () {
        expect(
          expectedEndFor(const LocalDay(2026, 12, 1)),
          const LocalDay(2026, 12, 14),
        );
      });

      test('setup 30 Nov, payday 15 → 15 Dec', () {
        expect(
          expectedEndFor(const LocalDay(2026, 11, 30)),
          const LocalDay(2026, 12, 14),
        );
      });

      test('setup 16 Dec, payday 15 → 15 Jan', () {
        expect(
          expectedEndFor(const LocalDay(2026, 12, 16)),
          const LocalDay(2027, 1, 14),
        );
      });

      test('setup on payday itself → the next month; payday 31 clamps', () {
        expect(
          expectedEndFor(const LocalDay(2026, 12, 15)),
          const LocalDay(2027, 1, 14),
        );
        final feb = derivePeriods(
          const [],
          settings(setup: const LocalDay(2027, 2, 1), payday: 31),
          const LocalDay(2027, 2, 1),
        ).single;
        expect(feb.expectedEnd, const LocalDay(2027, 2, 27));
      });

      test('a Maaş on the setup day keeps the nearest-payday rule', () {
        final p = derivePeriods(
          [maas(45000 * tl, dec13)],
          settings(setup: dec13),
          dec13,
        ).single;
        expect(p.expectedEnd, const LocalDay(2027, 1, 14));
      });
    });

    test('a Maaş dated before the setup day does not start a period; it '
        'belongs to the first period', () {
      const nov20 = LocalDay(2026, 11, 20);
      final early = maas(45000 * tl, nov15);
      final ps = derivePeriods(
        [early, devir(10000 * tl, nov20)],
        settings(setup: nov20),
        today,
      );
      expect(ps, hasLength(1));
      expect(ps.single.start, nov20);
      expect(ps.single.carryInKurus, 0);
      expect(ps.single.records, contains(early));
      expect(ps.single.gelenKurus, 55000 * tl);
    });

    test('a Maaş dated after today does not start a period yet', () {
      final future = maas(45000 * tl, const LocalDay(2026, 12, 22));
      final ps = derivePeriods(
        [maas(45000 * tl, dec13), future],
        settings(setup: dec13),
        today,
      );
      expect(ps.single.start, dec13);
      expect(ps.single.records, contains(future));
    });
  });

  group('dailyFreeKurus', () {
    const start = LocalDay(2026, 12, 13); // expectedEnd 14 Jan
    final s = settings(setup: start);
    const twelveLeft = LocalDay(2027, 1, 3); // 3..14 Jan = 12 days

    Period openWith(int kalanKurus) =>
        derivePeriods([maas(kalanKurus, start)], s, start).single;

    test('Kalan 13.200 ₺ with 12 days left → 1.100 ₺', () {
      expect(dailyFreeKurus(openWith(13200 * tl), twelveLeft), 1100 * tl);
    });

    test('Kalan 1.234,56 ₺ with 10 days left → 120 ₺', () {
      expect(
        dailyFreeKurus(openWith(123456), const LocalDay(2027, 1, 5)),
        120 * tl,
      );
    });

    test('Kalan 0 → null; negative Kalan → null', () {
      final empty = derivePeriods(const [], s, start).single;
      expect(dailyFreeKurus(empty, twelveLeft), isNull);
      final over = derivePeriods([gider(10 * tl, start)], s, start).single;
      expect(dailyFreeKurus(over, twelveLeft), isNull);
    });

    test('on the expected end → the whole Kalan; past it (salary late) → '
        'null', () {
      expect(
        dailyFreeKurus(openWith(5000 * tl), const LocalDay(2027, 1, 14)),
        5000 * tl,
      );
      expect(
        dailyFreeKurus(openWith(5000 * tl), const LocalDay(2027, 1, 15)),
        isNull,
      );
    });
  });

  group('salaryCardDue', () {
    const nov15 = LocalDay(2026, 11, 15);
    final s = settings(setup: nov15);
    final open = derivePeriods([maas(45000 * tl, nov15)], s, nov15).single;

    test('payday 15, today 12 Dec → true', () {
      expect(salaryCardDue(open, s, const LocalDay(2026, 12, 12)), isTrue);
    });

    test('payday 15, today 11 Dec → false', () {
      expect(salaryCardDue(open, s, const LocalDay(2026, 12, 11)), isFalse);
    });

    test('setup 1 Dec without a Maaş, payday 15 → true on 12 Dec', () {
      const dec1 = LocalDay(2026, 12, 1);
      final setup = settings(setup: dec1);
      final first = derivePeriods(const [], setup, dec1).single;
      expect(
        salaryCardDue(first, setup, const LocalDay(2026, 12, 11)),
        isFalse,
      );
      expect(salaryCardDue(first, setup, const LocalDay(2026, 12, 12)), isTrue);
    });
  });
}
