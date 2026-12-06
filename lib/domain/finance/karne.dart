import '../day.dart';
import 'goals_money.dart';
import 'money.dart';
import 'periods.dart';

enum KarneSeal {
  bereketli('Bereketli ay'),
  iyi('İyi ay'),
  denk('Denk ay'),
  zor('Zor ay');

  const KarneSeal(this.label);
  final String label;
}

/// Ay Karnesi of a closed period. Derived from the records, never stored,
/// so later regret answers update its İsabet.
class Karne {
  const Karne({
    required this.period,
    required this.isabetPercent,
    required this.birikenKurus,
    required this.birikenPercent,
    required this.hedeflereKurus,
    required this.artanKurus,
    required this.yastikMonths,
    required this.mertebe,
    required this.kurtarilanKurus,
    required this.seal,
  });

  final Period period;

  /// Null ("—") when no purchase in the period has an answer.
  final int? isabetPercent;

  /// Gelen − Giden.
  final int birikenKurus;

  /// Biriken as % of Gelen; null without Gelen.
  final int? birikenPercent;

  /// Net transfer to goals.
  final int hedeflereKurus;

  /// Biriken − hedeflere.
  final int artanKurus;

  /// Yastık at the period's close.
  final double yastikMonths;
  final YastikMertebe mertebe;

  /// Prices of the Terazi items given up in the period.
  final int kurtarilanKurus;
  final KarneSeal seal;
}

/// İsabet: (Evet + 0.5 × Kısmen) ÷ answered purchases, as a rounded %.
/// Null when no purchase has an answer.
int? isabetPercent(Iterable<MoneyRecord> periodRecords) {
  var halves = 0; // Evet counts 2, Kısmen 1.
  var answered = 0;
  for (final r in periodRecords) {
    final answer = r.regret;
    if (r.kind != MoneyKind.expense || answer == null) continue;
    answered++;
    switch (answer) {
      case RegretAnswer.evet:
        halves += 2;
      case RegretAnswer.kismen:
        halves += 1;
      case RegretAnswer.hayir:
        break;
    }
  }
  if (answered == 0) return null;
  // halves ÷ (2 × answered) × 100, rounded half up.
  return (halves * 100 + answered) ~/ (2 * answered);
}

/// The seal, with r = Biriken ÷ Gelen (0 without Gelen), checked in order:
/// r < −1 % zor; |r| ≤ 1 % denk; r ≥ 20 % and İsabet ≥ 80 (or none)
/// bereketli; otherwise iyi.
KarneSeal sealFor({
  required int birikenKurus,
  required int gelenKurus,
  int? isabetPercent,
}) {
  // Compare in integers: r < −1 % ⇔ biriken × 100 < −gelen, and so on.
  final b = gelenKurus <= 0 ? 0 : birikenKurus * 100;
  final g = gelenKurus <= 0 ? 1 : gelenKurus;
  if (b < -g) return KarneSeal.zor;
  if (b <= g) return KarneSeal.denk;
  if (b >= 20 * g && (isabetPercent == null || isabetPercent >= 80)) {
    return KarneSeal.bereketli;
  }
  return KarneSeal.iyi;
}

/// The karne of [closed]. [essentialsKurus] is the average monthly
/// essentials the Yastık months are measured in.
Karne karneFor(
  Period closed, {
  required List<MoneyRecord> allRecords,
  required List<TeraziItem> items,
  required String yastikGoalId,
  required int essentialsKurus,
}) {
  final end = closed.end ?? closed.expectedEnd;
  bool inPeriod(LocalDay d) =>
      d.compareTo(closed.start) >= 0 && d.compareTo(end) <= 0;

  final biriken = closed.birikenKurus;
  final gelen = closed.gelenKurus;
  final isabet = isabetPercent(closed.records);

  final yastikBalance = goalBalanceKurus(yastikGoalId, [
    for (final r in allRecords)
      if (r.day.compareTo(end) <= 0) r,
  ]);
  final months = yastikMonths(yastikBalance, essentialsKurus);

  var kurtarilan = 0;
  for (final i in items) {
    if (i.status == TeraziStatus.givenUp && inPeriod(_localDay(i.decidedAt))) {
      kurtarilan += i.priceKurus;
    }
  }

  return Karne(
    period: closed,
    isabetPercent: isabet,
    birikenKurus: biriken,
    birikenPercent: gelen <= 0 ? null : (biriken * 100 / gelen).round(),
    hedeflereKurus: closed.toGoalNetKurus,
    artanKurus: biriken - closed.toGoalNetKurus,
    yastikMonths: months,
    mertebe: yastikMertebe(months),
    kurtarilanKurus: kurtarilan,
    seal: sealFor(
      birikenKurus: biriken,
      gelenKurus: gelen,
      isabetPercent: isabet,
    ),
  );
}

/// The device-local day of [utc].
LocalDay _localDay(DateTime utc) {
  final local = utc.toLocal();
  return LocalDay(local.year, local.month, local.day);
}

bool _saved(Period p) =>
    p.gelenKurus > 0 && p.birikenKurus * 100 > p.gelenKurus;

/// Seri: consecutive closed periods, ending with the latest, whose
/// r = Biriken ÷ Gelen is above 1 %. The open period and the setup period
/// (not opened by a Maaş; its Devir is money already held, not income)
/// neither count nor break it.
int seri(List<Period> periods) {
  var count = 0;
  for (final p in periods.reversed) {
    if (p.isOpen || !p.startedBySalary) continue;
    if (!_saved(p)) break;
    count++;
  }
  return count;
}

/// Whether [p] has an Ay Karnesi: a closed period opened by a Maaş. The
/// setup period has none; it is not a whole month and its Devir is not
/// income.
bool hasKarne(Period p) => !p.isOpen && p.startedBySalary;

/// The karne to announce ("{Ay} karnen hazır"): the newest period with a
/// karne whose start is not in [KeseMeta.seenKarnes].
Period? karneDue(List<Period> periods, KeseMeta meta) {
  for (final p in periods.reversed) {
    if (hasKarne(p) && !meta.seenKarnes.contains(p.start.toIso())) return p;
  }
  return null;
}
