import '../day.dart';
import '../format.dart';
import 'money.dart';

enum TeraziVerdict {
  deger('Değer'),
  dusun('Düşün'),
  bekle('Bekle');

  const TeraziVerdict(this.label);
  final String label;
}

/// What Terazi shows for one weighing. Derived live from the inputs.
class TeraziResult {
  const TeraziResult({
    required this.laborHours,
    required this.perUseKurus,
    required this.cheapestSeenKurus,
    required this.overPercent,
    required this.isCheapest,
    required this.lastPaidKurus,
    required this.goalDelayWeeks,
    required this.goalName,
    required this.verdict,
    required this.reason,
  });

  /// Emek: hours of work the price costs; null without Kese settings.
  final double? laborHours;

  /// Kullanım başı: price ÷ uses per year, rounded.
  final int perUseKurus;
  final int? cheapestSeenKurus;

  /// "%N pahalı" against the cheapest seen price; set only when N ≥ 5.
  final int? overPercent;

  /// The price is at or below every seen price (and some were seen).
  final bool isCheapest;

  /// "Geçen sefer X ödemiştin": the newest bought item with the same name.
  final int? lastPaidKurus;

  /// "~N hafta geciktirir" for [goalName]; null without a funded goal.
  final int? goalDelayWeeks;
  final String? goalName;
  final TeraziVerdict verdict;

  /// The deciding reason, one plain sentence.
  final String reason;
}

TeraziResult weigh({
  required String name,
  required int priceKurus,
  required TeraziNeed need,
  required TeraziFrequency frequency,
  required int benefit,
  List<int> seenPricesKurus = const [],
  KeseSettings? settings,
  List<TeraziItem> history = const [],
  ({String name, int monthlyKurus})? nearestGoal,
}) {
  final salary = settings?.netSalaryKurus ?? 0;
  final laborHours = settings == null || salary <= 0
      ? null
      : priceKurus * settings.monthlyHours / salary;

  final perUse = _roundDiv(priceKurus, frequency.usesPerYear);

  int? cheapest;
  for (final p in seenPricesKurus) {
    if (cheapest == null || p < cheapest) cheapest = p;
  }
  int? overPercent;
  if (cheapest != null && cheapest > 0 && priceKurus > cheapest) {
    final percent = _roundDiv((priceKurus - cheapest) * 100, cheapest);
    if (percent >= 5) overPercent = percent;
  }

  TeraziItem? lastBought;
  for (final h in history) {
    if (h.status != TeraziStatus.bought || !sameItemName(h.name, name)) {
      continue;
    }
    if (lastBought == null || h.decidedAt.isAfter(lastBought.decidedAt)) {
      lastBought = h;
    }
  }

  final goal = nearestGoal != null && nearestGoal.monthlyKurus > 0
      ? nearestGoal
      : null;
  final goalDelayWeeks = goal == null
      ? null
      : _ceilDiv(priceKurus * 52, goal.monthlyKurus * 12);

  final (verdict, reason) = _verdict(need, frequency, benefit, overPercent);

  return TeraziResult(
    laborHours: laborHours,
    perUseKurus: perUse,
    cheapestSeenKurus: cheapest,
    overPercent: overPercent,
    isCheapest: cheapest != null && priceKurus <= cheapest,
    lastPaidKurus: lastBought?.priceKurus,
    goalDelayWeeks: goalDelayWeeks,
    goalName: goal?.name,
    verdict: verdict,
    reason: reason,
  );
}

(TeraziVerdict, String) _verdict(
  TeraziNeed need,
  TeraziFrequency frequency,
  int benefit,
  int? overPercent,
) {
  if (need == TeraziNeed.heves) {
    return (TeraziVerdict.bekle, 'Hevesler 48 saat bekler.');
  }
  if (overPercent != null && overPercent >= 15) {
    return (TeraziVerdict.dusun, 'Daha ucuzunu görmüştün.');
  }
  if (need == TeraziNeed.ihtiyac) {
    return (TeraziVerdict.deger, 'İhtiyacın var ve fiyatı makul.');
  }
  final often =
      frequency == TeraziFrequency.herGun ||
      frequency == TeraziFrequency.haftada;
  if (benefit >= 4 && often) {
    return (TeraziVerdict.deger, 'Sık kullanacağın ve sevdiğin bir şey.');
  }
  if (benefit <= 2) {
    return (TeraziVerdict.bekle, 'Pek fayda vermeyecek gibi; biraz bekle.');
  }
  return (TeraziVerdict.dusun, 'Kararsız bir kefe; bir daha düşün.');
}

/// Non-negative [a] ÷ positive [b], rounded half up.
int _roundDiv(int a, int b) => (2 * a + b) ~/ (2 * b);

/// Non-negative [a] ÷ positive [b], rounded up.
int _ceilDiv(int a, int b) => (a + b - 1) ~/ b;

String _normalizedName(String s) =>
    trLower(s).trim().replaceAll(RegExp(r'\s+'), ' ');

/// Same item, ignoring Turkish case, surrounding and repeated spaces.
bool sameItemName(String a, String b) =>
    _normalizedName(a) == _normalizedName(b);

/// The waiting item to ask about ("{ad} hâlâ istiyor musun?"): the oldest
/// one whose wait has ended by [nowUtc].
TeraziItem? nextWaitingDue(List<TeraziItem> items, DateTime nowUtc) {
  TeraziItem? oldest;
  for (final i in items) {
    final until = i.waitUntil;
    if (i.status != TeraziStatus.waiting || until == null) continue;
    if (until.isAfter(nowUtc)) continue;
    if (oldest == null || i.decidedAt.isBefore(oldest.decidedAt)) oldest = i;
  }
  return oldest;
}

/// The purchase to ask "fayda verdi mi?" about: an unanswered, undismissed
/// non-Sabit expense, bought through Terazi or of at least the threshold,
/// 30 or more days old. Goal-funded expenses count; recurring payments
/// (subscriptions) are not purchases and never do. Oldest first.
MoneyRecord? nextRegretDue(
  List<MoneyRecord> records,
  KeseSettings s,
  LocalDay today,
) {
  MoneyRecord? oldest;
  for (final r in records) {
    if (r.kind != MoneyKind.expense ||
        r.expenseCategory == ExpenseCategory.sabit ||
        r.recurringId != null ||
        r.regret != null ||
        r.regretDismissed) {
      continue;
    }
    if (r.teraziItemId == null && r.amountKurus < s.regretThresholdKurus) {
      continue;
    }
    if (today.compareTo(r.day.addDays(30)) < 0) continue;
    if (oldest == null || _olderRecord(r, oldest)) oldest = r;
  }
  return oldest;
}

bool _olderRecord(MoneyRecord a, MoneyRecord b) {
  final byDay = a.day.compareTo(b.day);
  return byDay != 0 ? byDay < 0 : a.createdAt.isBefore(b.createdAt);
}
