import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sembast/sembast.dart';

import '../../app/providers.dart';
import '../../data/db.dart';
import '../../data/kv_repo.dart';
import '../../data/money_repos.dart';
import '../../domain/day.dart';
import '../../domain/finance/goals_money.dart';
import '../../domain/finance/money.dart';
import '../../domain/finance/periods.dart';
import '../../domain/finance/recurring.dart';
import '../../domain/level_events.dart';
import '../../domain/models.dart' show newId;

/// "3,2": Yastık months, rounded down to one decimal so a mertebe is never
/// shown before it is reached.
String formatMonths(double months) {
  // The epsilon keeps 3.3 (stored as 3.2999…) from flooring to 3,2.
  final tenths = months.isFinite && months > 0
      ? (months * 10 + 1e-9).floor()
      : 0;
  return '${tenths ~/ 10},${tenths % 10}';
}

/// How long a Terazi item waits: "Hevesler 48 saat bekler."
const Duration teraziWaitDuration = Duration(hours: 48);

/// What Kese says when a goal write is refused (Y20).
const String goalShortMessage = 'Hedefte bu kadar para yok.';

/// A write would leave a goal's balance below 0 (Y20): [goalShortMessage].
/// Nothing is written.
class GoalOverdrawnError extends StateError {
  GoalOverdrawnError() : super('A goal balance would go below 0');
}

/// Every Kese write. Kese does not go through the skill LogPipeline; writes
/// that can move a goal balance or the essentials end with [_celebrate],
/// which hands once-ever celebrations to [onCelebrate].
class KeseController {
  KeseController(this.db, this.clock, {required this.onCelebrate})
    : _records = MoneyRecordsRepo(db),
      _recurring = RecurringRepo(db),
      _goals = MoneyGoalsRepo(db),
      _terazi = TeraziRepo(db),
      _meta = MoneyMetaRepo(db);

  final MeskDb db;
  final Clock clock;

  /// Receives the celebrations a write earned (never an empty list).
  final void Function(List<Celebration>) onCelebrate;

  final MoneyRecordsRepo _records;
  final RecurringRepo _recurring;
  final MoneyGoalsRepo _goals;
  final TeraziRepo _terazi;
  final MoneyMetaRepo _meta;

  Database get _db => db.database;

  Future<LocalDay> _today({DatabaseClient? txn}) async =>
      todayOf(clock, (await KvRepo(db).settings(txn: txn)).dayStartHour);

  // -------------------------------------------------------------------------
  // Setup and settings.

  /// Stores the settings, opens the first period with a Devir record of
  /// [spendableKurus] (when positive) and creates the Yastık goal, opened
  /// with [cushionKurus] (when positive). Does nothing once set up, so a
  /// repeated call never adds a second Devir.
  ///
  /// [setupSalaryReceived] is the answer to "Bu ayın maaşı yattı mı?"; it is
  /// stored only when the setup day really lies in that question's window
  /// (the day may have changed since the question was shown).
  Future<void> completeSetup({
    required int netSalaryKurus,
    required int payday,
    int monthlyHours = 225,
    required int spendableKurus,
    int? essentialsEstimateKurus,
    int? cushionKurus,
    bool setupSalaryReceived = false,
  }) async {
    await _db.transaction((txn) async {
      if (await _meta.settings(txn: txn) != null) return;
      final today = await _today(txn: txn);
      final now = clock.nowUtc();
      await _meta.putSettings(
        KeseSettings(
          netSalaryKurus: netSalaryKurus,
          payday: payday,
          monthlyHours: monthlyHours,
          essentialsEstimateKurus: essentialsEstimateKurus,
          setupDay: today,
          setupSalaryReceived:
              setupSalaryReceived && setupSalaryQuestionDue(today, payday),
        ),
        txn: txn,
      );
      if (spendableKurus > 0) {
        await _records.put(
          MoneyRecord(
            id: newId(),
            kind: MoneyKind.income,
            amountKurus: spendableKurus,
            day: today,
            incomeCategory: IncomeCategory.devir,
            createdAt: now,
          ),
          txn: txn,
        );
      }
      var yastik = (await _goals.all(txn: txn))
          .firstWhereOrNull((g) => g.isYastik);
      if (yastik == null) {
        yastik = MoneyGoal(
          id: newId(),
          name: 'Yastık',
          isYastik: true,
          createdDay: today,
        );
        await _goals.put(yastik, txn: txn);
      }
      if (cushionKurus != null && cushionKurus > 0) {
        await _records.put(
          MoneyRecord(
            id: newId(),
            kind: MoneyKind.goalOpening,
            amountKurus: cushionKurus,
            day: today,
            goalId: yastik.id,
            createdAt: now,
          ),
          txn: txn,
        );
      }
    });
    await _celebrate();
  }

  /// The essentials estimate is part of the settings, so Yastık may cross a
  /// mertebe.
  Future<void> updateSettings(KeseSettings s) async {
    await _meta.putSettings(s);
    await _celebrate();
  }

  // -------------------------------------------------------------------------
  // Records.

  /// Stores [r], new or edited. Throws [GoalOverdrawnError] when that
  /// would leave a goal below 0.
  Future<void> addRecord(MoneyRecord r) async {
    await _db.transaction((txn) => _putChecked(r, txn));
    await _celebrate();
  }

  Future<void> updateRecord(MoneyRecord r) => addRecord(r);

  /// Puts [r] (replacing the record with its id) unless the change
  /// overdraws a goal.
  Future<void> _putChecked(MoneyRecord r, Transaction txn) async {
    final before = await _records.all(txn: txn);
    final after = [
      for (final o in before)
        if (o.id != r.id) o,
      r,
    ];
    if (overdrawsGoal(before, after)) throw GoalOverdrawnError();
    await _records.put(r, txn: txn);
  }

  /// Deletes [r]; throws [GoalOverdrawnError] when a goal's money depends on
  /// it. A generated recurring record's month is remembered, so it
  /// is not created again. A Terazi purchase takes its item along, so
  /// "Geçen sefer X ödemiştin" and Kurtarılan never count a removed purchase.
  Future<void> deleteRecord(MoneyRecord r) async {
    await _db.transaction((txn) async {
      final before = await _records.all(txn: txn);
      final after = [
        for (final o in before)
          if (o.id != r.id) o,
      ];
      if (overdrawsGoal(before, after)) throw GoalOverdrawnError();
      await _records.delete(r.id, txn: txn);
      final itemId = r.teraziItemId;
      if (itemId != null) await _terazi.delete(itemId, txn: txn);
      final recurringId = r.recurringId;
      if (recurringId == null) return;
      final def = await _recurring.get(recurringId, txn: txn);
      if (def == null) return;
      await _recurring.put(
        def.copyWith(
          deletedMonths: {...def.deletedMonths, _generatedMonth(r, def.id)},
        ),
        txn: txn,
      );
    });
    await _celebrate();
  }

  /// "Yattı": a Maaş income record dated today, which starts a period.
  /// Does nothing when a Maaş dated today exists (a double tap).
  Future<void> confirmSalary(int amountKurus) async {
    final added = await _db.transaction((txn) async {
      final today = await _today(txn: txn);
      final paid = (await _records.all(txn: txn)).any(
        (r) =>
            r.kind == MoneyKind.income &&
            r.incomeCategory == IncomeCategory.maas &&
            r.day == today,
      );
      if (paid) return false;
      await _records.put(
        MoneyRecord(
          id: newId(),
          kind: MoneyKind.income,
          amountKurus: amountKurus,
          day: today,
          incomeCategory: IncomeCategory.maas,
          createdAt: clock.nowUtc(),
        ),
        txn: txn,
      );
      return true;
    });
    if (added) await _celebrate();
  }

  /// "Henüz değil": hides the salary card until tomorrow.
  Future<void> snoozeSalaryCard() => _db.transaction((txn) async {
    final today = await _today(txn: txn);
    final meta = await _meta.meta(txn: txn);
    await _meta.putMeta(
      meta.copyWith(salarySnoozedUntil: today.addDays(1)),
      txn: txn,
    );
  });

  // -------------------------------------------------------------------------
  // Goals.

  /// "Kenara koy": one toGoal transfer dated today per positive amount.
  Future<void> allocate(Map<String, int> kurusByGoalId) async {
    await _db.transaction((txn) async {
      final today = await _today(txn: txn);
      final now = clock.nowUtc();
      for (final e in kurusByGoalId.entries) {
        if (e.value <= 0) continue;
        await _records.put(
          MoneyRecord(
            id: newId(),
            kind: MoneyKind.toGoal,
            amountKurus: e.value,
            day: today,
            goalId: e.key,
            createdAt: now,
          ),
          txn: txn,
        );
      }
    });
    await _celebrate();
  }

  /// "Hedeften çek": a fromGoal transfer dated today. Throws
  /// [GoalOverdrawnError] beyond the balance.
  Future<void> withdraw(String goalId, int kurus) => _addToday(
    (id, today, now) => MoneyRecord(
      id: id,
      kind: MoneyKind.fromGoal,
      amountKurus: kurus,
      day: today,
      goalId: goalId,
      createdAt: now,
    ),
  );

  /// "Hedeften öde": an expense paid from the goal, dated today. Throws
  /// [GoalOverdrawnError] beyond the balance.
  Future<void> payFromGoal(
    String goalId,
    int kurus,
    ExpenseCategory c,
    String? note,
  ) => _addToday(
    (id, today, now) => MoneyRecord(
      id: id,
      kind: MoneyKind.expense,
      amountKurus: kurus,
      day: today,
      note: note,
      expenseCategory: c,
      goalId: goalId,
      createdAt: now,
    ),
  );

  Future<void> putGoal(MoneyGoal g) async {
    await _goals.put(g);
    await _celebrate();
  }

  /// A new goal with "Elde olan" [openingKurus] as a goalOpening dated
  /// today (when positive); it only fills the goal, never Kalan.
  Future<void> createGoal(MoneyGoal g, {int openingKurus = 0}) async {
    await _db.transaction((txn) async {
      await _goals.put(g, txn: txn);
      if (openingKurus <= 0) return;
      await _records.put(
        MoneyRecord(
          id: newId(),
          kind: MoneyKind.goalOpening,
          amountKurus: openingKurus,
          day: await _today(txn: txn),
          goalId: g.id,
          createdAt: clock.nowUtc(),
        ),
        txn: txn,
      );
    });
    await _celebrate();
  }

  /// Throws [StateError] for Yastık, which is permanent.
  Future<void> archiveGoal(String id) => _db.transaction((txn) async {
    final g = await _goals.get(id, txn: txn);
    if (g == null) return;
    if (g.isYastik) throw StateError('Yastık cannot be archived');
    await _goals.put(g.copyWith(archived: true), txn: txn);
  });

  /// Deletes a goal no record refers to. Throws [StateError] for Yastık and
  /// for a goal with records (archive it instead, so past karnes keep it).
  Future<void> deleteGoal(String id) => _db.transaction((txn) async {
    final g = await _goals.get(id, txn: txn);
    if (g == null) return;
    if (g.isYastik) throw StateError('Yastık cannot be deleted');
    final used = (await _records.all(txn: txn)).any((r) => r.goalId == id);
    if (used) throw StateError('Goal $id has records; archive it');
    await _goals.delete(id, txn: txn);
  });

  // -------------------------------------------------------------------------
  // Recurring payments.

  /// Stores [p] and creates the records it already owes.
  Future<void> putRecurring(RecurringPayment p) async {
    await _recurring.put(p);
    await materializeRecurring();
  }

  /// Creates the recurring records due up to today that do not exist yet,
  /// backfilling missed months. Idempotent; returns how many were created.
  /// Runs at app start and on resume.
  Future<int> materializeRecurring() async {
    final created = await _db.transaction((txn) async {
      final defs = await _recurring.all(txn: txn);
      if (defs.isEmpty) return 0;
      final existing = (await _records.store.findKeys(txn)).toSet();
      final due = dueRecurringRecords(
        defs,
        existing,
        await _today(txn: txn),
        clock.nowUtc(),
      );
      for (final r in due) {
        await _records.put(r, txn: txn);
      }
      return due.length;
    });
    if (created > 0) await _celebrate();
    return created;
  }

  // -------------------------------------------------------------------------
  // Terazi.

  /// "Al": records the expense (İhtiyaç for a need, else Keyif) and keeps
  /// the item, linked both ways, for the regret check. An item already
  /// bought or given up is returned as stored (a double tap writes one
  /// expense); a waiting item can still be bought.
  Future<TeraziItem> teraziBuy(TeraziItem draft) async {
    final now = clock.nowUtc();
    var bought = false;
    final item = await _db.transaction((txn) async {
      final stored = await _terazi.get(draft.id, txn: txn);
      if (stored != null && stored.status != TeraziStatus.waiting) {
        return stored;
      }
      bought = true;
      final record = MoneyRecord(
        id: newId(),
        kind: MoneyKind.expense,
        amountKurus: draft.priceKurus,
        day: await _today(txn: txn),
        note: draft.name,
        expenseCategory: draft.need == TeraziNeed.ihtiyac
            ? ExpenseCategory.ihtiyac
            : ExpenseCategory.keyif,
        teraziItemId: draft.id,
        createdAt: now,
      );
      final item = draft.copyWith(
        status: TeraziStatus.bought,
        decidedAt: now,
        waitUntil: null,
        recordId: record.id,
      );
      await _records.put(record, txn: txn);
      await _terazi.put(item, txn: txn);
      return item;
    });
    if (bought) await _celebrate();
    return item;
  }

  /// "Bekleme listesine koy": waits [teraziWaitDuration]. An item already
  /// stored is returned unchanged (a double tap; [waitMore] extends a wait).
  Future<TeraziItem> teraziWait(TeraziItem draft) =>
      _db.transaction((txn) async {
        final stored = await _terazi.get(draft.id, txn: txn);
        if (stored != null) return stored;
        final now = clock.nowUtc();
        final item = draft.copyWith(
          status: TeraziStatus.waiting,
          decidedAt: now,
          waitUntil: now.add(teraziWaitDuration),
        );
        await _terazi.put(item, txn: txn);
        return item;
      });

  /// "Vazgeç": its price counts toward Kurtarılan of today's period. An item
  /// already bought or given up is left as stored; a waiting one can still
  /// be given up.
  Future<void> teraziGiveUp(TeraziItem draft) => _db.transaction((txn) async {
    final stored = await _terazi.get(draft.id, txn: txn);
    if (stored != null && stored.status != TeraziStatus.waiting) return;
    await _terazi.put(
      draft.copyWith(
        status: TeraziStatus.givenUp,
        decidedAt: clock.nowUtc(),
        waitUntil: null,
      ),
      txn: txn,
    );
  });

  /// "Biraz daha bekle": another [teraziWaitDuration] from now. The item
  /// keeps its place in the queue (ordered by decision time).
  Future<void> waitMore(String itemId) => _db.transaction((txn) async {
    final item = await _terazi.get(itemId, txn: txn);
    if (item == null || item.status != TeraziStatus.waiting) return;
    await _terazi.put(
      item.copyWith(waitUntil: clock.nowUtc().add(teraziWaitDuration)),
      txn: txn,
    );
  });

  // -------------------------------------------------------------------------
  // Bugün cards.

  Future<void> answerRegret(String recordId, RegretAnswer a) =>
      _updateRecord(recordId, (r) => r.copyWith(regret: a));

  Future<void> dismissRegret(String recordId) =>
      _updateRecord(recordId, (r) => r.copyWith(regretDismissed: true));

  Future<void> markKarneSeen(LocalDay periodStart) =>
      _db.transaction((txn) async {
        final meta = await _meta.meta(txn: txn);
        await _meta.putMeta(
          meta.copyWith(seenKarnes: {...meta.seenKarnes, periodStart.toIso()}),
          txn: txn,
        );
      });

  // -------------------------------------------------------------------------

  Future<void> _addToday(
    MoneyRecord Function(String id, LocalDay today, DateTime now) build,
  ) async {
    await _db.transaction(
      (txn) async => _putChecked(
        build(newId(), await _today(txn: txn), clock.nowUtc()),
        txn,
      ),
    );
    await _celebrate();
  }

  Future<void> _updateRecord(
    String id,
    MoneyRecord Function(MoneyRecord) change,
  ) => _db.transaction((txn) async {
    final r = await _records.get(id, txn: txn);
    if (r != null) await _records.put(change(r), txn: txn);
  });

  /// Queues the Yastık mertebeler and reached goals not celebrated before,
  /// and marks them celebrated in the same transaction, so each is
  /// celebrated once ever: dropping below and crossing again, or a restart,
  /// does not repeat it.
  Future<void> _celebrate() async {
    final cards = await _db.transaction((txn) async {
      final settings = await _meta.settings(txn: txn);
      if (settings == null) return const <Celebration>[];
      final meta = await _meta.meta(txn: txn);
      final due = dueMoneyCelebrations(
        records: await _records.all(txn: txn),
        goals: await _goals.all(txn: txn),
        settings: settings,
        today: await _today(txn: txn),
        celebrated: meta.celebrated,
      );
      if (due.isEmpty) return const <Celebration>[];
      await _meta.putMeta(
        meta.copyWith(celebrated: {...meta.celebrated, ...due.keys}),
        txn: txn,
      );
      return due.values.toList();
    });
    if (cards.isNotEmpty) onCelebrate(cards);
  }
}

/// The once-ever Kese celebrations reached now and not in [celebrated], by
/// key (`yastik:kese`, `yastik:sandik`, `yastik:hazine`, `goal:<id>`), in
/// order: Yastık mertebeler upwards, then goals. Boş kese is never
/// celebrated; archived goals are skipped.
Map<String, Celebration> dueMoneyCelebrations({
  required List<MoneyRecord> records,
  required List<MoneyGoal> goals,
  required KeseSettings settings,
  required LocalDay today,
  required Set<String> celebrated,
}) {
  final out = <String, Celebration>{};
  final yastik = goals.firstWhereOrNull((g) => g.isYastik && !g.archived);
  if (yastik != null) {
    final essentials = averageEssentialsKurus(
      derivePeriods(records, settings, today),
      settings,
    );
    final months = yastikMonths(
      goalBalanceKurus(yastik.id, records),
      essentials,
    );
    final reached = yastikMertebe(months);
    for (final m in YastikMertebe.values.skip(1)) {
      if (m.index > reached.index) break;
      final key = 'yastik:${m.name}';
      if (celebrated.contains(key)) continue;
      out[key] = Celebration(
        kind: CelebrationKind.yastikMertebe,
        goalId: yastik.id,
        title: 'Yastık: ${m.label}',
        detail: '${formatMonths(months)} aylık zorunlu giderin kenarda.',
      );
    }
  }
  for (final g in goals) {
    final target = g.targetKurus;
    if (g.isYastik || g.archived || target == null || target <= 0) continue;
    final key = 'goal:${g.id}';
    if (celebrated.contains(key)) continue;
    if (goalBalanceKurus(g.id, records) < target) continue;
    out[key] = Celebration(
      kind: CelebrationKind.moneyGoal,
      goalId: g.id,
      title: 'Muradına erdin',
      detail: '${g.name} · ${formatMoney(target)}',
    );
  }
  return out;
}

/// The `YYYY-MM` a generated record belongs to: from its id
/// (`recurringId:YYYY-MM`), which survives a date edit; else its day.
String _generatedMonth(MoneyRecord r, String recurringId) {
  final prefix = '$recurringId:';
  if (r.id.startsWith(prefix)) return r.id.substring(prefix.length);
  return r.day.toIso().substring(0, 7);
}

final keseControllerProvider = Provider<KeseController>(
  (ref) => KeseController(
    ref.watch(dbProvider),
    ref.watch(clockProvider),
    onCelebrate: (cards) =>
        ref.read(celebrationQueueProvider.notifier).push(cards),
  ),
);
