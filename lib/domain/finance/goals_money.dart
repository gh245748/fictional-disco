import '../day.dart';
import 'money.dart';
import 'periods.dart';

/// Goal [goalId]'s balance: toGoal + goalOpening − fromGoal − the
/// expenses paid from it.
int goalBalanceKurus(String goalId, List<MoneyRecord> records) {
  var balance = 0;
  for (final r in records) {
    if (r.goalId == goalId) balance += _goalDelta(r);
  }
  return balance;
}

/// What record [r] adds to its goal's balance.
int _goalDelta(MoneyRecord r) => switch (r.kind) {
  MoneyKind.toGoal || MoneyKind.goalOpening => r.amountKurus,
  MoneyKind.fromGoal || MoneyKind.expense => -r.amountKurus,
  MoneyKind.income => 0,
};

/// The first day goal [g]'s running balance met its target, walking its
/// records in date order; null when it never did, or without a target.
LocalDay? goalReachedDay(MoneyGoal g, List<MoneyRecord> records) {
  final target = g.targetKurus;
  if (target == null || target <= 0) return null;
  final own =
      [
        for (final r in records)
          if (r.goalId == g.id) r,
      ]..sort((a, b) {
        final byDay = a.day.compareTo(b.day);
        return byDay != 0 ? byDay : a.createdAt.compareTo(b.createdAt);
      });
  var balance = 0;
  for (final r in own) {
    balance += _goalDelta(r);
    if (balance >= target) return r.day;
  }
  return null;
}

/// A non-Yastık goal is reached once its balance has met the target, and
/// stays reached when its money is spent or taken out (Y19).
bool isReachedGoal(MoneyGoal g, List<MoneyRecord> records) =>
    !g.isYastik && goalReachedDay(g, records) != null;

/// Not archived and not reached. Yastık is active until archived.
bool isActiveGoal(MoneyGoal g, List<MoneyRecord> records) =>
    !g.archived && !isReachedGoal(g, records);

/// Whether going from [before] to [after] leaves some goal below 0 and
/// lower than it was (Y20). A goal already below 0, from older data, may
/// still move up.
bool overdrawsGoal(List<MoneyRecord> before, List<MoneyRecord> after) {
  final ids = {
    for (final r in [...before, ...after]) ?r.goalId,
  };
  for (final id in ids) {
    final now = goalBalanceKurus(id, after);
    if (now < 0 && now < goalBalanceKurus(id, before)) return true;
  }
  return false;
}

/// "Ayda X ₺ gerekir" for a dated goal: the remaining amount ÷ the expected
/// paydays from [nextPayday] (the open period's expected next payday)
/// through the deadline, at least 1, rounded up to 10 ₺. Later paydays
/// repeat [nextPayday]'s day of month, clamped. Null for an undated goal or
/// one without a target. [today] is unused (kept for call-site symmetry).
int? monthlyNeedKurus(
  MoneyGoal g,
  int balanceKurus,
  LocalDay today,
  LocalDay nextPayday,
) {
  final deadline = g.deadline;
  final target = g.targetKurus;
  if (deadline == null || target == null) return null;
  final remaining = target - balanceKurus;
  if (remaining <= 0) return 0;
  var months = 0;
  while (clampedDay(
        nextPayday.year,
        nextPayday.month + months,
        nextPayday.day,
      ).compareTo(deadline) <=
      0) {
    months++;
  }
  if (months < 1) months = 1;
  final unit = months * 1000;
  return (remaining + unit - 1) ~/ unit * 1000;
}

/// Beyond this many months (100 years) a projected date is not shown.
const int maxProjectedMonths = 1200;

/// The day [remainingKurus] is reached at [monthlyKurus] a month: whole
/// months rounded up, added to [today] (clamped to the month's end). Null
/// when [monthlyKurus] ≤ 0 or the date is more than [maxProjectedMonths]
/// away.
LocalDay? projectedGoalDate(
  int remainingKurus,
  int monthlyKurus,
  LocalDay today,
) {
  if (monthlyKurus <= 0) return null;
  if (remainingKurus <= 0) return today;
  final months = (remainingKurus + monthlyKurus - 1) ~/ monthlyKurus;
  if (months > maxProjectedMonths) return null;
  return clampedDay(today.year, today.month + months, today.day);
}

/// Average monthly essentials (Sabit + İhtiyaç Giden) over the last up to 3
/// closed periods that started with a Maaş (a setup stub is not a month of
/// real data). Without such periods, or when they hold no essentials, it
/// falls back to the setup estimate, then to 60 % of the net salary.
int averageEssentialsKurus(List<Period> periods, KeseSettings s) {
  final closed = periods.where((p) => !p.isOpen && p.startedBySalary).toList();
  final recent = closed.skip(closed.length > 3 ? closed.length - 3 : 0);
  if (recent.isNotEmpty) {
    var sum = 0;
    for (final p in recent) {
      sum +=
          p.gidenByCategory[ExpenseCategory.sabit]! +
          p.gidenByCategory[ExpenseCategory.ihtiyac]!;
    }
    final average = (sum / recent.length).round();
    if (average > 0) return average;
  }
  return s.essentialsEstimateKurus ?? (s.netSalaryKurus * 60 / 100).round();
}

/// Months the Yastık balance covers; 0 when [essentialsKurus] ≤ 0.
double yastikMonths(int balanceKurus, int essentialsKurus) =>
    essentialsKurus <= 0 ? 0 : balanceKurus / essentialsKurus;

enum YastikMertebe {
  bos('Boş kese', 0),
  kese('Kese', 1),
  sandik('Sandık', 3),
  hazine('Hazine', 6);

  const YastikMertebe(this.label, this.minMonths);
  final String label;

  /// Months of essentials needed to reach this mertebe.
  final int minMonths;
}

/// The mertebe for [months]; below 1 (negative or NaN included) is Boş kese.
YastikMertebe yastikMertebe(double months) => YastikMertebe.values.lastWhere(
  (m) => months >= m.minMonths,
  orElse: () => YastikMertebe.bos,
);

/// The next mertebe above [balanceKurus] and the amount left to it; null at
/// Hazine (or when [essentialsKurus] ≤ 0). Integer thresholds, so a balance
/// exactly on one has reached it.
({YastikMertebe next, int leftKurus})? nextMertebe(
  int balanceKurus,
  int essentialsKurus,
) {
  if (essentialsKurus <= 0) return null;
  for (final m in YastikMertebe.values.skip(1)) {
    final threshold = m.minMonths * essentialsKurus;
    if (balanceKurus < threshold) {
      return (next: m, leftKurus: threshold - balanceKurus);
    }
  }
  return null;
}
