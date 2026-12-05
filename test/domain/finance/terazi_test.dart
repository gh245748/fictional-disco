import 'package:flutter_test/flutter_test.dart';
import 'package:mesk/domain/day.dart';
import 'package:mesk/domain/finance/money.dart';
import 'package:mesk/domain/finance/terazi.dart';

const int tl = 100; // kuruş per lira

const keseSettings = KeseSettings(
  netSalaryKurus: 45000 * tl,
  payday: 15,
  monthlyHours: 225,
  regretThresholdKurus: 1000 * tl,
  setupDay: LocalDay(2026, 11, 15),
);

TeraziResult weighIt({
  String name = 'Kablosuz kulaklık',
  int priceKurus = 2400 * tl,
  TeraziNeed need = TeraziNeed.isterim,
  TeraziFrequency frequency = TeraziFrequency.ayda,
  int benefit = 3,
  List<int> seen = const [],
  KeseSettings? settings,
  List<TeraziItem> history = const [],
  ({String name, int monthlyKurus})? nearestGoal,
}) => weigh(
  name: name,
  priceKurus: priceKurus,
  need: need,
  frequency: frequency,
  benefit: benefit,
  seenPricesKurus: seen,
  settings: settings,
  history: history,
  nearestGoal: nearestGoal,
);

TeraziItem item(
  String id, {
  String name = 'Kulaklık',
  int priceKurus = 1000 * tl,
  TeraziStatus status = TeraziStatus.waiting,
  required DateTime decidedAt,
  DateTime? waitUntil,
}) => TeraziItem(
  id: id,
  name: name,
  priceKurus: priceKurus,
  need: TeraziNeed.isterim,
  frequency: TeraziFrequency.haftada,
  benefit: 3,
  status: status,
  decidedAt: decidedAt,
  waitUntil: waitUntil,
);

var _seq = 0;

MoneyRecord gider(
  int kurus,
  LocalDay day, {
  ExpenseCategory category = ExpenseCategory.keyif,
  String? goalId,
  String? teraziItemId,
  String? recurringId,
  RegretAnswer? regret,
  bool regretDismissed = false,
  String? id,
}) => MoneyRecord(
  id: id ?? 'r${_seq++}',
  kind: MoneyKind.expense,
  amountKurus: kurus,
  day: day,
  expenseCategory: category,
  goalId: goalId,
  teraziItemId: teraziItemId,
  recurringId: recurringId,
  regret: regret,
  regretDismissed: regretDismissed,
  createdAt: DateTime.utc(2026, 1, 1),
);

void main() {
  group('verdict', () {
    test('1. heves → Bekle, "Hevesler 48 saat bekler." (even when needed '
        'often and loved)', () {
      final r = weighIt(
        need: TeraziNeed.heves,
        frequency: TeraziFrequency.herGun,
        benefit: 5,
        seen: [1000 * tl],
      );
      expect(r.verdict, TeraziVerdict.bekle);
      expect(r.reason, 'Hevesler 48 saat bekler.');
    });

    test('2. overPercent 15 → Düşün, "Daha ucuzunu görmüştün." even for '
        'İhtiyaç; overPercent 14 falls through to İhtiyaç → Değer', () {
      final at15 = weighIt(
        need: TeraziNeed.ihtiyac,
        priceKurus: 1150 * tl,
        seen: [1000 * tl],
      );
      expect(at15.overPercent, 15);
      expect(at15.verdict, TeraziVerdict.dusun);
      expect(at15.reason, 'Daha ucuzunu görmüştün.');

      final at14 = weighIt(
        need: TeraziNeed.ihtiyac,
        priceKurus: 1140 * tl,
        seen: [1000 * tl],
      );
      expect(at14.overPercent, 14);
      expect(at14.verdict, TeraziVerdict.deger);
    });

    test('3. ihtiyac → Değer, "İhtiyacın var ve fiyatı makul." (whatever the '
        'benefit or frequency)', () {
      final r = weighIt(
        need: TeraziNeed.ihtiyac,
        frequency: TeraziFrequency.nadiren,
        benefit: 1,
      );
      expect(r.verdict, TeraziVerdict.deger);
      expect(r.reason, 'İhtiyacın var ve fiyatı makul.');
    });

    test('4. isterim, benefit 4, haftada → Değer, "Sık kullanacağın ve '
        'sevdiğin bir şey."; herGun too', () {
      for (final f in [TeraziFrequency.haftada, TeraziFrequency.herGun]) {
        final r = weighIt(frequency: f, benefit: 4);
        expect(r.verdict, TeraziVerdict.deger, reason: f.name);
        expect(r.reason, 'Sık kullanacağın ve sevdiğin bir şey.');
      }
    });

    test('4. boundaries: benefit 3 with haftada, and benefit 4 with ayda, '
        'are not Değer', () {
      final benefit3 = weighIt(frequency: TeraziFrequency.haftada, benefit: 3);
      expect(benefit3.verdict, TeraziVerdict.dusun);
      final ayda = weighIt(frequency: TeraziFrequency.ayda, benefit: 4);
      expect(ayda.verdict, TeraziVerdict.dusun);
    });

    test('5. isterim, benefit 2 → Bekle, "Pek fayda vermeyecek gibi; biraz '
        'bekle."; benefit 3 does not', () {
      final r = weighIt(frequency: TeraziFrequency.herGun, benefit: 2);
      expect(r.verdict, TeraziVerdict.bekle);
      expect(r.reason, 'Pek fayda vermeyecek gibi; biraz bekle.');
      expect(weighIt(benefit: 3).verdict, TeraziVerdict.dusun);
    });

    test('6. otherwise → Düşün, "Kararsız bir kefe; bir daha düşün."', () {
      final r = weighIt(frequency: TeraziFrequency.ayda, benefit: 3);
      expect(r.verdict, TeraziVerdict.dusun);
      expect(r.reason, 'Kararsız bir kefe; bir daha düşün.');
    });

    test('verdict labels are Değer, Düşün, Bekle', () {
      expect(TeraziVerdict.deger.label, 'Değer');
      expect(TeraziVerdict.dusun.label, 'Düşün');
      expect(TeraziVerdict.bekle.label, 'Bekle');
    });
  });

  group('results', () {
    test('laborHours: 2.400 ₺ with salary 45.000 ₺ and 225 hours → 12.0; '
        'null without settings', () {
      expect(weighIt(settings: keseSettings).laborHours, 12.0);
      expect(weighIt().laborHours, isNull);
    });

    test('perUse: herGun 2.400 ₺ → 658 kuruş', () {
      expect(weighIt(frequency: TeraziFrequency.herGun).perUseKurus, 658);
    });

    test('overPercent: 2.400 ₺ against seen 1.950 ₺ → 23', () {
      final r = weighIt(seen: [2100 * tl, 1950 * tl]);
      expect(r.cheapestSeenKurus, 1950 * tl);
      expect(r.overPercent, 23);
      expect(r.isCheapest, isFalse);
    });

    test('overPercent: 2.400 ₺ against seen 2.350 ₺ → null (below 5 %)', () {
      final r = weighIt(seen: [2350 * tl]);
      expect(r.overPercent, isNull);
      expect(r.isCheapest, isFalse);
    });

    test('overPercent: 2.400 ₺ against seen 2.500 ₺ → isCheapest true', () {
      final r = weighIt(seen: [2500 * tl]);
      expect(r.overPercent, isNull);
      expect(r.isCheapest, isTrue);
    });

    test('no seen prices → no cheapest, no overPercent, not isCheapest', () {
      final r = weighIt();
      expect(r.cheapestSeenKurus, isNull);
      expect(r.overPercent, isNull);
      expect(r.isCheapest, isFalse);
    });

    test('lastPaidKurus comes from the newest bought history item named '
        '"kablosuz Kulaklık" when the input is "Kablosuz kulaklık"', () {
      final r = weighIt(
        name: 'Kablosuz kulaklık',
        history: [
          item(
            'old',
            name: 'kablosuz Kulaklık',
            priceKurus: 1800 * tl,
            status: TeraziStatus.bought,
            decidedAt: DateTime.utc(2026, 3, 1),
          ),
          item(
            'new',
            name: '  kablosuz   Kulaklık ',
            priceKurus: 2100 * tl,
            status: TeraziStatus.bought,
            decidedAt: DateTime.utc(2026, 6, 1),
          ),
          // Not bought, or another name: ignored.
          item(
            'given',
            name: 'Kablosuz kulaklık',
            priceKurus: 900 * tl,
            status: TeraziStatus.givenUp,
            decidedAt: DateTime.utc(2026, 9, 1),
          ),
          item(
            'other',
            name: 'Kulaklık',
            priceKurus: 500 * tl,
            status: TeraziStatus.bought,
            decidedAt: DateTime.utc(2026, 10, 1),
          ),
        ],
      );
      expect(r.lastPaidKurus, 2100 * tl);
      expect(weighIt().lastPaidKurus, isNull);
    });

    test('goalDelayWeeks: 6.000 ₺ at 3.000 ₺ a month → 9', () {
      final r = weighIt(
        priceKurus: 6000 * tl,
        nearestGoal: (name: 'Bilgisayar', monthlyKurus: 3000 * tl),
      );
      expect(r.goalDelayWeeks, 9);
      expect(r.goalName, 'Bilgisayar');
    });

    test('goalDelayWeeks is null without a goal or a monthly allocation', () {
      expect(weighIt().goalDelayWeeks, isNull);
      expect(weighIt().goalName, isNull);
      final zero = weighIt(nearestGoal: (name: 'Bilgisayar', monthlyKurus: 0));
      expect(zero.goalDelayWeeks, isNull);
      expect(zero.goalName, isNull);
    });
  });

  group('sameItemName', () {
    test('ignores Turkish case, surrounding and repeated spaces', () {
      expect(sameItemName('Kablosuz kulaklık', 'kablosuz Kulaklık'), isTrue);
      expect(sameItemName(' IŞIK  lamba', 'ışık lamba'), isTrue);
      expect(sameItemName('İpek', 'ipek'), isTrue);
      expect(sameItemName('Kulaklık', 'Kulaklıklar'), isFalse);
    });
  });

  group('nextWaitingDue', () {
    final now = DateTime.utc(2026, 12, 5, 12);

    test('returns the oldest due item', () {
      final items = [
        item(
          'newer',
          decidedAt: DateTime.utc(2026, 12, 2),
          waitUntil: DateTime.utc(2026, 12, 4),
        ),
        item(
          'oldest',
          decidedAt: DateTime.utc(2026, 12, 1),
          waitUntil: DateTime.utc(2026, 12, 3),
        ),
        // Older but not yet due.
        item(
          'notDue',
          decidedAt: DateTime.utc(2026, 11, 20),
          waitUntil: DateTime.utc(2026, 12, 6),
        ),
        // Older and past, but no longer waiting.
        item(
          'bought',
          status: TeraziStatus.bought,
          decidedAt: DateTime.utc(2026, 11, 1),
          waitUntil: DateTime.utc(2026, 11, 3),
        ),
      ];
      expect(nextWaitingDue(items, now)?.id, 'oldest');
    });

    test('an item is due exactly at waitUntil; none due → null', () {
      final exactly = item(
        'a',
        decidedAt: DateTime.utc(2026, 12, 3, 12),
        waitUntil: now,
      );
      expect(nextWaitingDue([exactly], now)?.id, 'a');
      expect(
        nextWaitingDue([exactly], now.subtract(const Duration(seconds: 1))),
        isNull,
      );
      expect(nextWaitingDue(const [], now), isNull);
    });
  });

  group('nextRegretDue', () {
    const today = LocalDay(2026, 12, 5);
    const old = LocalDay(2026, 11, 1); // 34 days ago

    test('ignores sabit expenses, expenses under the threshold without '
        'Terazi, answered and dismissed records, and records younger than '
        '30 days', () {
      final records = [
        gider(5000 * tl, old, category: ExpenseCategory.sabit),
        gider(999 * tl, old),
        gider(2000 * tl, old, regret: RegretAnswer.evet),
        gider(2000 * tl, old, regretDismissed: true),
        gider(2000 * tl, today.addDays(-29)),
        MoneyRecord(
          id: 'income',
          kind: MoneyKind.income,
          amountKurus: 45000 * tl,
          day: old,
          incomeCategory: IncomeCategory.maas,
          createdAt: DateTime.utc(2026, 1, 1),
        ),
      ];
      expect(nextRegretDue(records, keseSettings, today), isNull);
    });

    test('includes a Terazi purchase under the threshold, an İhtiyaç '
        'expense at the threshold, one exactly 30 days old; oldest first', () {
      final terazi = gider(
        200 * tl,
        today.addDays(-30),
        teraziItemId: 't1',
        id: 'terazi',
      );
      final atThreshold = gider(
        1000 * tl,
        today.addDays(-40),
        category: ExpenseCategory.ihtiyac,
        id: 'ihtiyac',
      );
      expect(nextRegretDue([terazi], keseSettings, today)?.id, 'terazi');
      expect(
        nextRegretDue([terazi, atThreshold], keseSettings, today)?.id,
        'ihtiyac',
      );
    });

    test('a 1.200 ₺ Keyif record with recurringId, 31 days old, is not due; '
        'the same without recurringId is', () {
      final subscription = gider(
        1200 * tl,
        today.addDays(-31),
        recurringId: 'spotify',
        id: 'sub',
      );
      final purchase = gider(1200 * tl, today.addDays(-31), id: 'buy');
      expect(nextRegretDue([subscription], keseSettings, today), isNull);
      expect(nextRegretDue([purchase], keseSettings, today)?.id, 'buy');
    });

    test('includes a goal-funded expense', () {
      final r = gider(30000 * tl, old, goalId: 'g', id: 'laptop');
      expect(nextRegretDue([r], keseSettings, today)?.id, 'laptop');
    });
  });
}
