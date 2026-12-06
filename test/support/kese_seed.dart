import 'package:mesk/data/db.dart';
import 'package:mesk/data/money_repos.dart';
import 'package:mesk/domain/day.dart';
import 'package:mesk/domain/finance/money.dart';
import 'package:mesk/features/kese/kese_controller.dart';

import 'demo_data.dart';

const LocalDay keseSeedDay = LocalDay(2026, 11, 21);

MoneyRecord keseRecord(
  String id,
  MoneyKind kind,
  int kurus, {
  LocalDay day = keseSeedDay,
  String? goalId,
  ExpenseCategory? expense,
  String? note,
}) => MoneyRecord(
  id: id,
  kind: kind,
  amountKurus: kurus,
  day: day,
  goalId: goalId,
  expenseCategory: expense,
  note: note,
  createdAt: DateTime.utc(day.year, day.month, day.day, 9),
);

/// Demo data and Kese set up on the demo day (Sat 21 Nov 2026): salary
/// 45.000 ₺ on the 15th, a 12.000 ₺ Devir and a 30.000 ₺ Yastık (1,1 months
/// of the 27.000 ₺ estimate: Kese, already celebrated). The open period
/// runs to 14 Dec, so the next payday is 15 Dec.
///
/// Goals:
/// - Bilgisayar: 18.000 of 40.000 ₺, due 30 Apr 2027, no allocation
///   ([pcMonthlyKurus] to set one): "Ayda 4.400 ₺ gerekir".
/// - Tatil: 12.000 of 20.000 ₺, undated, 2.000 ₺ a month (→ Mart 2027).
/// - Bisiklet ([withReached]): 15.000 of 15.000 ₺, reached and celebrated.
/// - [withBought]: a bought Terazi item "kablosuz Kulaklık" at 2.100 ₺.
Future<void> Function(MeskDb) seedKeseGoals({
  int pcMonthlyKurus = 0,
  bool withReached = false,
  bool withBought = false,
}) => (db) async {
  await seedDemo(db);
  await KeseController(db, demoClock(), onCelebrate: (_) {}).completeSetup(
    netSalaryKurus: 4500000,
    payday: 15,
    spendableKurus: 1200000,
    cushionKurus: 3000000,
  );
  final goals = MoneyGoalsRepo(db);
  final records = MoneyRecordsRepo(db);
  await goals.put(
    MoneyGoal(
      id: 'pc',
      name: 'Bilgisayar',
      targetKurus: 4000000,
      deadline: const LocalDay(2027, 4, 30),
      monthlyKurus: pcMonthlyKurus,
      createdDay: const LocalDay(2026, 10, 1),
    ),
  );
  await records.put(
    keseRecord('pc-open', MoneyKind.goalOpening, 1800000, goalId: 'pc'),
  );
  await goals.put(
    const MoneyGoal(
      id: 'tatil',
      name: 'Tatil',
      targetKurus: 2000000,
      monthlyKurus: 200000,
      createdDay: keseSeedDay,
    ),
  );
  await records.put(
    keseRecord('tatil-open', MoneyKind.goalOpening, 1200000, goalId: 'tatil'),
  );
  if (withReached) {
    await goals.put(
      const MoneyGoal(
        id: 'bisiklet',
        name: 'Bisiklet',
        targetKurus: 1500000,
        createdDay: LocalDay(2026, 9, 1),
      ),
    );
    await records.put(
      keseRecord(
        'bisiklet-open',
        MoneyKind.goalOpening,
        1000000,
        goalId: 'bisiklet',
        day: const LocalDay(2026, 9, 1),
      ),
    );
    await records.put(
      keseRecord(
        'bisiklet-koy',
        MoneyKind.toGoal,
        500000,
        goalId: 'bisiklet',
        day: const LocalDay(2026, 11, 21),
      ),
    );
    final meta = MoneyMetaRepo(db);
    final m = await meta.meta();
    await meta.putMeta(
      m.copyWith(celebrated: {...m.celebrated, 'goal:bisiklet'}),
    );
  }
  if (withBought) {
    await TeraziRepo(db).put(
      TeraziItem(
        id: 'eski',
        name: 'kablosuz Kulaklık',
        priceKurus: 210000,
        need: TeraziNeed.isterim,
        frequency: TeraziFrequency.haftada,
        benefit: 4,
        status: TeraziStatus.bought,
        decidedAt: DateTime.utc(2025, 3, 1, 9),
      ),
    );
  }
};
