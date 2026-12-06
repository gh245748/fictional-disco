import '../day.dart';
import 'money.dart';

/// Day [dayOfMonth] of [year]-[month], clamped to the month's last day
/// (31 in February → 28 or 29). [month] may run outside 1..12; it rolls
/// into the neighbouring years.
LocalDay clampedDay(int year, int month, int dayOfMonth) {
  final first = DateTime.utc(year, month);
  final lastDay = DateTime.utc(first.year, first.month + 1, 0).day;
  return LocalDay(
    first.year,
    first.month,
    dayOfMonth < lastDay ? dayOfMonth : lastDay,
  );
}

/// The [payday] of the previous, the same or the next month nearest
/// [start]; on a tie, the later one.
LocalDay nominalPayday(LocalDay start, int payday) {
  LocalDay? best;
  var bestDistance = 0;
  for (final offset in const [-1, 0, 1]) {
    final candidate = clampedDay(start.year, start.month + offset, payday);
    final distance = start.daysUntil(candidate).abs();
    // Candidates come in date order, so `<=` lets the later one win a tie.
    if (best == null || distance <= bestDistance) {
      best = candidate;
      bestDistance = distance;
    }
  }
  return best!;
}

/// The payday one month after the nominal payday of a period starting at
/// [periodStart], so an early salary does not shorten the period.
LocalDay expectedNextPayday(LocalDay periodStart, int payday) {
  final nominal = nominalPayday(periodStart, payday);
  return clampedDay(nominal.year, nominal.month + 1, payday);
}

/// The first [payday] strictly after [day] (clamped): the payday a period
/// opened on a non-payday expects.
LocalDay firstPaydayAfter(LocalDay day, int payday) {
  final sameMonth = clampedDay(day.year, day.month, payday);
  return sameMonth.compareTo(day) > 0
      ? sameMonth
      : clampedDay(day.year, day.month + 1, payday);
}

/// How many days before the nominal payday a salary may already arrive (a
/// payday on a weekend or holiday is paid on the working day before).
const int earlySalaryDays = 3;

/// Whether the setup asks "Bu ayın maaşı yattı mı?": the setup day lies
/// within [earlySalaryDays] days before the nominal payday, so this
/// month's salary may already be in the money being set up.
bool setupSalaryQuestionDue(LocalDay setupDay, int payday) =>
    setupDay.daysUntil(firstPaydayAfter(setupDay, payday)) <= earlySalaryDays;

/// A salary period: from one Maaş record (or the setup Devir) to the day
/// before the next. Derived from the records, never stored.
class Period {
  const Period({
    required this.start,
    required this.end,
    required this.expectedEnd,
    required this.carryInKurus,
    required this.gelenKurus,
    required this.gidenKurus,
    required this.gidenByCategory,
    required this.toGoalNetKurus,
    required this.records,
  });

  final LocalDay start;

  /// Inclusive; null while the period is open.
  final LocalDay? end;

  /// [end] for a closed period; the day before the expected next payday
  /// for the open one.
  final LocalDay expectedEnd;

  /// "Önceki dönemden": the previous period's Kalan, 0 for the first.
  final int carryInKurus;

  /// Income records.
  final int gelenKurus;

  /// Expenses not paid from a goal.
  final int gidenKurus;

  /// [gidenKurus] by category; every category is present.
  final Map<ExpenseCategory, int> gidenByCategory;

  /// toGoal − fromGoal.
  final int toGoalNetKurus;

  /// Newest first.
  final List<MoneyRecord> records;

  int get kalanKurus => carryInKurus + gelenKurus - gidenKurus - toGoalNetKurus;

  int get birikenKurus => gelenKurus - gidenKurus;

  bool get isOpen => end == null;

  /// Whether a Maaş record dated on [start] opened this period. False for
  /// the setup period unless a salary arrived on the setup day.
  bool get startedBySalary => records.any((r) => _isMaas(r) && r.day == start);
}

/// The payday that ends a period opened at [start]: the nearest-nominal
/// rule after a salary; after a setup day without one, the first payday
/// strictly after it (clamped), since the setup day is not a payday. When
/// the setup answered that this month's salary is already in
/// ([KeseSettings.setupSalaryReceived], honoured only while the setup day
/// lies in the question's window), that payday is answered and the setup
/// period runs to the following one.
LocalDay _periodNextPayday(
  LocalDay start,
  bool startedBySalary,
  KeseSettings s,
) {
  if (startedBySalary) return expectedNextPayday(start, s.payday);
  final first = firstPaydayAfter(start, s.payday);
  final salaryInHand =
      s.setupSalaryReceived &&
      start == s.setupDay &&
      setupSalaryQuestionDue(start, s.payday);
  return salaryInHand
      ? clampedDay(first.year, first.month + 1, s.payday)
      : first;
}

bool _isMaas(MoneyRecord r) =>
    r.kind == MoneyKind.income && r.incomeCategory == IncomeCategory.maas;

/// Periods oldest first; the last one is open. The setup day is the first
/// start; every later distinct day with a Maaş record, up to [today], starts
/// another (a future-dated Maaş starts its period only once that day comes).
/// Records before the setup day, Maaş included, belong to the first period.
List<Period> derivePeriods(
  List<MoneyRecord> records,
  KeseSettings s,
  LocalDay today,
) {
  final starts = {
    s.setupDay,
    for (final r in records)
      if (_isMaas(r) &&
          r.day.compareTo(s.setupDay) > 0 &&
          r.day.compareTo(today) <= 0)
        r.day,
  }.toList()..sort();

  final buckets = List.generate(starts.length, (_) => <MoneyRecord>[]);
  for (final r in records) {
    var i = starts.length - 1;
    while (i > 0 && r.day.compareTo(starts[i]) < 0) {
      i--;
    }
    buckets[i].add(r);
  }

  final periods = <Period>[];
  var carryIn = 0;
  for (var i = 0; i < starts.length; i++) {
    final start = starts[i];
    final end = i + 1 < starts.length ? starts[i + 1].addDays(-1) : null;
    var gelen = 0;
    var giden = 0;
    var toGoalNet = 0;
    final byCategory = {for (final c in ExpenseCategory.values) c: 0};
    for (final r in buckets[i]) {
      switch (r.kind) {
        case MoneyKind.income:
          gelen += r.amountKurus;
        case MoneyKind.expense when r.goalId == null:
          giden += r.amountKurus;
          final c = r.expenseCategory;
          if (c != null) byCategory[c] = byCategory[c]! + r.amountKurus;
        case MoneyKind.expense:
          break; // Paid from a goal: only the goal balance changes.
        case MoneyKind.toGoal:
          toGoalNet += r.amountKurus;
        case MoneyKind.fromGoal:
          toGoalNet -= r.amountKurus;
        case MoneyKind.goalOpening:
          break;
      }
    }
    final sorted = [...buckets[i]]
      ..sort((a, b) {
        final byDay = b.day.compareTo(a.day);
        return byDay != 0 ? byDay : b.createdAt.compareTo(a.createdAt);
      });
    final period = Period(
      start: start,
      end: end,
      expectedEnd:
          end ??
          _periodNextPayday(
            start,
            buckets[i].any((r) => _isMaas(r) && r.day == start),
            s,
          ).addDays(-1),
      carryInKurus: carryIn,
      gelenKurus: gelen,
      gidenKurus: giden,
      gidenByCategory: byCategory,
      toGoalNetKurus: toGoalNet,
      records: sorted,
    );
    periods.add(period);
    carryIn = period.kalanKurus;
  }
  return periods;
}

/// "günlük ~X ₺ serbest": Kalan ÷ days left including [today], rounded
/// down to 10 ₺. Null when Kalan ≤ 0, and past the expected end (the
/// salary is late, so there is no day count to split by).
int? dailyFreeKurus(Period open, LocalDay today) {
  final kalan = open.kalanKurus;
  if (kalan <= 0) return null;
  final daysLeft = today.daysUntil(open.expectedEnd) + 1;
  if (daysLeft < 1) return null;
  final perDay = kalan ~/ daysLeft;
  return perDay ~/ 1000 * 1000;
}

/// Whether "Maaş yattı mı?" is due: from 3 days before the expected next
/// payday. Any Maaş record starts a new period, which answers the card.
bool salaryCardDue(Period open, KeseSettings s, LocalDay today) {
  final due = _periodNextPayday(
    open.start,
    open.startedBySalary,
    s,
  ).addDays(-earlySalaryDays);
  return open.isOpen && today.compareTo(due) >= 0;
}
