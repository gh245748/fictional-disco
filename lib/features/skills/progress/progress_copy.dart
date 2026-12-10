import 'package:intl/intl.dart';

import '../../../domain/certificates.dart';
import '../../../domain/day.dart';
import '../../../domain/format.dart';
import '../../../domain/level_curve.dart';
import '../../../domain/progress_chart.dart';

/// "12 May": the short day and month of a chart mark. Requires
/// `initializeDateFormatting('tr')`.
String shortDayMonth(LocalDay day) =>
    DateFormat('d MMM', 'tr').format(day.toDateTime());

String _day(LocalDay day) => formatDayMonth(day.toDateTime());

/// The header label: the goal, the next certificate or tier, or the total
/// once no target is left.
String chartLabel(ProgressChartData d) {
  final t = d.target;
  if (t == null) {
    return 'Toplam · ${formatCount(d.cumulative.last ~/ 3600)} saat';
  }
  switch (t.kind) {
    case ChartTargetKind.goal:
      final hours = 'Hedef · ${formatCount(t.seconds ~/ 3600)} saat';
      final deadline = t.deadline;
      return deadline == null ? hours : '$hours · ${_day(deadline)}';
    case ChartTargetKind.certificate:
      final c = t.certificate!;
      return 'Sıradaki · ${c.title} · Sv. ${c.level}';
    case ChartTargetKind.hiddenTier:
      return 'Sıradaki · ${hiddenTierLabel(t.tier!)}';
  }
}

/// The projected arrival with its gap to the deadline, "Bu hızla çok uzak",
/// or null when there is no arrival to show.
String? chartBigLine(ProgressChartData d) {
  if (d.tooFar) return 'Bu hızla çok uzak';
  final day = d.projectedDay;
  if (day == null) return null;
  final gap = chartGap(d);
  return gap == null ? _day(day) : '${_day(day)} · $gap';
}

/// The deadline part of the big line: "20 gün erken", "12 gün geç" or
/// "tam zamanında"; null without a deadline or an arrival.
String? chartGap(ProgressChartData d) {
  final early = d.daysEarly;
  if (d.projectedDay == null || early == null) return null;
  if (early > 0) return '$early gün erken';
  if (early < 0) return '${-early} gün geç';
  return 'tam zamanında';
}

/// The pace and, with a fan, the slow and fast arrivals; or why there is
/// no arrival.
String chartSubLine(ProgressChartData d) {
  if (d.tooLittleData) return 'Tahmin için birkaç gün daha çalış.';
  if (d.noRecentWork) {
    return 'Son 4 haftada çalışma yok; varış tarihi çıkmıyor.';
  }
  final pace =
      'Son 28 günün ortalaması ${(d.paceSecondsPerDay / 60).round()} dk/gün.';
  final fast = d.fastDay;
  if (!d.hasFan || fast == null) return pace;
  final slow = d.slowDay;
  if (d.slowOpen || slow == null) {
    return '$pace Yavaş haftalarınla tarih çıkmıyor, hızlı haftalarınla '
        '${_day(fast)}.';
  }
  return '$pace Yavaş haftalarınla ${_day(slow)}, hızlı haftalarınla '
      '${_day(fast)}.';
}

/// "Yetişmek için günde X dk yeter." when the arrival is after a deadline
/// that can still be met; minutes rounded up, as the habit conversion does.
String? chartLateLine(ProgressChartData d) {
  final early = d.daysEarly;
  final required = d.requiredDailySeconds;
  if (early == null || early >= 0 || required == null) return null;
  return 'Yetişmek için günde ${(required + 59) ~/ 60} dk yeter.';
}

/// "68 sa": the total at the today dot.
String todayLabel(ProgressChartData d) => formatHours(d.cumulative.last);

/// "23 Kasım · 45 dk · toplam 12,5 sa" for the day at [index] of the data.
String inspectLabel(ProgressChartData d, int index) =>
    '${_day(d.firstDay.addDays(index))} · ${d.daily[index] ~/ 60} dk · '
    'toplam ${formatHours(d.cumulative[index])}';
