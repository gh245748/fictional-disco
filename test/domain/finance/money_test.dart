import 'package:flutter_test/flutter_test.dart';
import 'package:mesk/domain/day.dart';
import 'package:mesk/domain/finance/money.dart';

void main() {
  const day = LocalDay(2026, 12, 5);
  final t = DateTime.utc(2026, 12, 5, 10, 30);

  group('formatMoney', () {
    test('formats whole lira, kuruş, small and negative amounts', () {
      expect(formatMoney(4500000), '45.000 ₺');
      expect(formatMoney(1250), '12,50 ₺');
      expect(formatMoney(5), '0,05 ₺');
      expect(formatMoney(-120000), '−1.200 ₺');
      expect(formatMoney(0), '0 ₺');
    });

    test('groups millions and keeps a zero-padded kuruş digit', () {
      expect(formatMoney(123456789), '1.234.567,89 ₺');
      expect(formatMoney(100050), '1.000,50 ₺');
      expect(formatMoney(-5), '−0,05 ₺');
    });
  });

  group('parseMoney', () {
    test('accepts Turkish and plain inputs', () {
      expect(parseMoney('2.400'), 240000);
      expect(parseMoney('2400'), 240000);
      expect(parseMoney('2400,50'), 240050);
      expect(parseMoney('2.400,5'), 240050);
      expect(parseMoney(' 45.000 '), 4500000);
      expect(parseMoney('100.000.000'), 10000000000);
    });

    test('rejects invalid, zero and oversized inputs', () {
      expect(parseMoney(''), isNull);
      expect(parseMoney('0'), isNull);
      expect(parseMoney('0,00'), isNull);
      expect(parseMoney('abc'), isNull);
      expect(parseMoney('1,234'), isNull);
      expect(parseMoney('-5'), isNull);
      expect(parseMoney('1,2,3'), isNull);
      expect(parseMoney('100.000.001'), isNull);
    });

    test('accepts "." only as a thousands separator', () {
      for (final bad in ['2.4', '12.5', '2.40', '1.2.3', '.5', '2400.50']) {
        expect(parseMoney(bad), isNull, reason: bad);
      }
      expect(parseMoney('5,'), isNull);
      expect(parseMoney(',5'), isNull);
      expect(parseMoney('1.234.567,89'), 123456789);
    });
  });

  group('JSON', () {
    void roundTrip<T>(
      T x,
      T Function(Map<String, Object?>) from,
      Map<String, Object?> Function(T) to,
    ) {
      expect(from(to(x)), x);
    }

    test('MoneyRecord round-trips, full and minimal', () {
      roundTrip(
        MoneyRecord(
          id: 'r1',
          kind: MoneyKind.expense,
          amountKurus: 1250,
          day: day,
          note: 'simit',
          expenseCategory: ExpenseCategory.keyif,
          goalId: 'g1',
          recurringId: 'rec1',
          teraziItemId: 't1',
          regret: RegretAnswer.kismen,
          regretDismissed: true,
          createdAt: t,
        ),
        MoneyRecord.fromJson,
        (x) => x.toJson(),
      );
      roundTrip(
        MoneyRecord(
          id: 'r2',
          kind: MoneyKind.income,
          amountKurus: 100,
          day: day,
          incomeCategory: IncomeCategory.maas,
          createdAt: t,
        ),
        MoneyRecord.fromJson,
        (x) => x.toJson(),
      );
    });

    test('MoneyRecord.fromJson tolerates missing optional keys', () {
      final r = MoneyRecord.fromJson({
        'id': 'r',
        'kind': 'toGoal',
        'amountKurus': 500,
        'day': '2026-12-05',
        'createdAt': t.toIso8601String(),
      });
      expect(r.regret, isNull);
      expect(r.note, isNull);
      expect(r.regretDismissed, isFalse);
      expect(r.day, day);
    });

    test('MoneyRecord.toJson stores enums by name and day as ISO', () {
      final j = MoneyRecord(
        id: 'r',
        kind: MoneyKind.goalOpening,
        amountKurus: 1,
        day: day,
        createdAt: t,
      ).toJson();
      expect(j['kind'], 'goalOpening');
      expect(j['day'], '2026-12-05');
      expect(j['createdAt'], '2026-12-05T10:30:00.000Z');
    });

    test('MoneyRecord.copyWith can clear nullable fields', () {
      final r = MoneyRecord(
        id: 'r',
        kind: MoneyKind.expense,
        amountKurus: 1,
        day: day,
        note: 'n',
        regret: RegretAnswer.evet,
        createdAt: t,
      );
      expect(r.copyWith(regret: null).regret, isNull);
      expect(r.copyWith(note: null).note, isNull);
      expect(r.copyWith(amountKurus: 2).note, 'n');
    });

    test('RecurringPayment round-trips', () {
      roundTrip(
        const RecurringPayment(
          id: 'p',
          name: 'Kira',
          amountKurus: 1500000,
          category: ExpenseCategory.sabit,
          dayOfMonth: 31,
          createdDay: day,
          deletedMonths: {'2026-10', '2026-11'},
          archived: true,
        ),
        RecurringPayment.fromJson,
        (x) => x.toJson(),
      );
      final p = RecurringPayment.fromJson({
        'id': 'p',
        'name': 'x',
        'amountKurus': 1,
        'category': 'ihtiyac',
        'dayOfMonth': 1,
        'createdDay': '2026-12-05',
      });
      expect(p.deletedMonths, isEmpty);
      expect(p.archived, isFalse);
    });

    test('MoneyGoal round-trips, with and without target', () {
      roundTrip(
        const MoneyGoal(
          id: 'g',
          name: 'Tatil',
          icon: 'beach',
          targetKurus: 5000000,
          deadline: LocalDay(2027, 6, 1),
          monthlyKurus: 200000,
          archived: true,
          createdDay: day,
        ),
        MoneyGoal.fromJson,
        (x) => x.toJson(),
      );
      roundTrip(
        const MoneyGoal(
          id: 'y',
          name: 'Yastık',
          isYastik: true,
          createdDay: day,
        ),
        MoneyGoal.fromJson,
        (x) => x.toJson(),
      );
    });

    test('TeraziItem round-trips', () {
      roundTrip(
        TeraziItem(
          id: 'i',
          name: 'Kulaklık',
          priceKurus: 250000,
          need: TeraziNeed.heves,
          frequency: TeraziFrequency.haftada,
          benefit: 4,
          seenPricesKurus: const [260000, 250000],
          status: TeraziStatus.waiting,
          decidedAt: t,
          waitUntil: t.add(const Duration(days: 7)),
          recordId: 'r',
        ),
        TeraziItem.fromJson,
        (x) => x.toJson(),
      );
      final i = TeraziItem.fromJson({
        'id': 'i',
        'name': 'n',
        'priceKurus': 1,
        'need': 'ihtiyac',
        'frequency': 'herGun',
        'benefit': 1,
        'status': 'bought',
        'decidedAt': t.toIso8601String(),
      });
      expect(i.seenPricesKurus, isEmpty);
      expect(i.waitUntil, isNull);
    });

    test('TeraziFrequency exposes uses per year', () {
      expect(TeraziFrequency.herGun.usesPerYear, 365);
      expect(TeraziFrequency.haftada.usesPerYear, 52);
      expect(TeraziFrequency.ayda.usesPerYear, 12);
      expect(TeraziFrequency.nadiren.usesPerYear, 4);
    });

    test('KeseSettings round-trips and defaults', () {
      roundTrip(
        const KeseSettings(
          netSalaryKurus: 4500000,
          payday: 15,
          monthlyHours: 200,
          essentialsEstimateKurus: 2000000,
          regretThresholdKurus: 50000,
          setupDay: day,
        ),
        KeseSettings.fromJson,
        (x) => x.toJson(),
      );
      final s = KeseSettings.fromJson({
        'netSalaryKurus': 1,
        'payday': 1,
        'setupDay': '2026-12-05',
      });
      expect(s.monthlyHours, 225);
      expect(s.regretThresholdKurus, 100000);
      expect(s.essentialsEstimateKurus, isNull);
      // Settings saved before the setup salary question load as "Hayır".
      expect(s.setupSalaryReceived, isFalse);
      roundTrip(
        const KeseSettings(
          netSalaryKurus: 4500000,
          payday: 15,
          setupDay: day,
          setupSalaryReceived: true,
        ),
        KeseSettings.fromJson,
        (x) => x.toJson(),
      );
      // An edit in Ayarlar → Kese keeps the answer.
      const answered = KeseSettings(
        netSalaryKurus: 1,
        payday: 15,
        setupDay: day,
        setupSalaryReceived: true,
      );
      expect(answered.copyWith(payday: 14).setupSalaryReceived, isTrue);
      expect(answered == answered.copyWith(), isTrue);
      expect(
        answered ==
            const KeseSettings(netSalaryKurus: 1, payday: 15, setupDay: day),
        isFalse,
      );
    });

    test('KeseMeta round-trips and tolerates empty json', () {
      roundTrip(
        const KeseMeta(seenKarnes: {'2026-11-15'}, celebrated: {'sandik'}),
        KeseMeta.fromJson,
        (x) => x.toJson(),
      );
      final m = KeseMeta.fromJson({});
      expect(m.seenKarnes, isEmpty);
      expect(m.celebrated, isEmpty);
    });
  });

  test('category labels are Turkish', () {
    expect(IncomeCategory.maas.label, 'Maaş');
    expect(IncomeCategory.ekGelir.label, 'Ek gelir');
    expect(IncomeCategory.devir.label, 'Devir');
    expect(ExpenseCategory.sabit.label, 'Sabit');
    expect(ExpenseCategory.ihtiyac.label, 'İhtiyaç');
    expect(ExpenseCategory.keyif.label, 'Keyif');
  });
}
