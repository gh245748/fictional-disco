import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mesk/domain/certificates.dart';
import 'package:mesk/domain/day.dart';
import 'package:mesk/domain/goal_plan.dart';
import 'package:mesk/domain/level_curve.dart';
import 'package:mesk/domain/progress_chart.dart';
import 'package:mesk/features/skills/progress/progress_card.dart';
import 'package:mesk/features/skills/progress/progress_copy.dart';
import 'package:mesk/features/skills/progress/progress_painters.dart';

import '../support/golden.dart';

const _today = LocalDay(2026, 12, 10);
const _sep1 = LocalDay(2026, 9, 1);
const _hour = 3600;

/// A weekly plan with the given suggestion for today and requirement per
/// study day (the other fields are neutral).
GoalWeekPlan _plan(
  int? suggestion, {
  int perDay = 0,
  bool hard = false,
  bool hasDeadline = true,
}) => GoalWeekPlan(
  days: const [],
  weekTargetSeconds: 0,
  weekDoneSeconds: 0,
  requiredPerPlanDaySeconds: perDay,
  plannedPerDaySeconds: perDay,
  todaySuggestionSeconds: suggestion,
  todayIsPlanDay: suggestion != null,
  pace: WeekPace.behind,
  behindSeconds: 0,
  catchUpHard: hard,
  hasDeadline: hasDeadline,
  streakWeeks: 0,
  pastWeeks: const [],
  upcomingWeeks: const [],
);

final _latePlan = _plan(57 * 60, perDay: 57 * 60);

ChartTarget _goal(int hours, {LocalDay? deadline, LocalDay? planStart}) =>
    ChartTarget(
      kind: ChartTargetKind.goal,
      seconds: hours * _hour,
      deadline: deadline,
      planStartDay: deadline == null ? null : (planStart ?? _sep1),
    );

ChartTarget _certificate(CertificateKind c) => ChartTarget(
  kind: ChartTargetKind.certificate,
  seconds: thresholdSeconds(c.level),
  certificate: c,
);

/// A chart built directly from [minutes] a day, the first on [first] and the
/// last today. Flags and days are given as they are; nothing is derived
/// beyond the series.
ProgressChartData _data({
  LocalDay first = const LocalDay(2026, 11, 1),
  List<int>? minutes,
  ChartTarget? target,
  bool noTarget = false,
  int pace = 52 * 60,
  LocalDay? projected,
  LocalDay? slow,
  LocalDay? fast,
  bool hasFan = false,
  bool slowOpen = false,
  bool tooLittleData = false,
  bool noRecentWork = false,
  bool tooFar = false,
  int? required,
  int? daysEarly,
}) {
  final m = minutes ?? List<int>.filled(first.daysUntil(_today) + 1, 45);
  final daily = [for (final x in m) x * 60];
  final cumulative = <int>[];
  final average7 = <double>[];
  var running = 0;
  for (var i = 0; i < daily.length; i++) {
    running += daily[i];
    cumulative.add(running);
    final from = i - 6 < 0 ? 0 : i - 6;
    final window = daily.sublist(from, i + 1);
    average7.add(window.fold(0, (a, b) => a + b) / window.length);
  }
  return ProgressChartData(
    firstDay: first,
    today: first.addDays(daily.length - 1),
    cumulative: cumulative,
    daily: daily,
    average7: average7,
    target: noTarget ? null : (target ?? _goal(200)),
    paceSecondsPerDay: pace,
    projectedDay: projected,
    slowDay: slow,
    fastDay: fast,
    hasFan: hasFan,
    slowOpen: slowOpen,
    tooLittleData: tooLittleData,
    noRecentWork: noRecentWork,
    tooFar: tooFar,
    requiredDailySeconds: required,
    daysEarly: daysEarly,
  );
}

/// The mockup's sample minutes: 1 September to 10 December, 68 hours in all,
/// 1456 minutes (52 a day) in the last four weeks. A port of its seeded
/// generator, so the shape matches the approved picture.
List<int> _mockupMinutes() {
  var s = 7;
  double rnd() {
    s = s * 16807 % 2147483647;
    return s / 2147483647;
  }

  List<int> seg(int n, int total) {
    final w = <double>[];
    for (var i = 0; i < n; i++) {
      final sunday = _sep1.addDays(i).weekday == 7;
      w.add(rnd() < (sunday ? .5 : .2) ? 0 : .4 + rnd());
    }
    final sum = w.fold<double>(0, (a, b) => a + b);
    final out = [for (final x in w) (x / sum * total / 5).round() * 5];
    final first = out.indexWhere((x) => x > 0);
    out[first] += total - out.fold(0, (a, b) => a + b);
    return out;
  }

  final n = _sep1.daysUntil(_today) + 1;
  return [...seg(n - 28, 4080 - 1456), ...seg(28, 1456)];
}

/// Three years of 40 minutes a day, then a 10-hour day today.
final _threeYears = [...List.filled(1094, 40), 600];
final _threeYearsAgo = _today.addDays(-1094);

int _ceilDiv(int a, int b) => (a + b - 1) ~/ b;

/// [minutes] (the first on [first], the last today) with pace, projection,
/// fan and the goal numbers worked out by the rules of spec §3, so the
/// goldens show a consistent picture without depending on how
/// `progressChart` is called.
ProgressChartData _derived(
  List<int> minutes, {
  LocalDay first = _sep1,
  ChartTarget? target,
}) {
  final today = first.addDays(minutes.length - 1);
  final daily = [for (final x in minutes) x * 60];
  final total = daily.fold(0, (a, b) => a + b);
  final tracked = minutes.indexWhere((x) => x > 0);
  final sinceFirst = minutes.length - tracked;
  final window = sinceFirst < 28 ? sinceFirst : 28;
  final pace =
      daily.sublist(daily.length - window).fold(0, (a, b) => a + b) ~/ window;
  final tooLittle = sinceFirst < 7;
  ChartTarget? t = target;
  if (t == null) {
    for (final c in CertificateKind.values) {
      if (total < thresholdSeconds(c.level)) {
        t = _certificate(c);
        break;
      }
    }
  }
  final remaining = t!.seconds - total;
  LocalDay? projected;
  LocalDay? slowDay;
  LocalDay? fastDay;
  var hasFan = false;
  if (!tooLittle && pace > 0 && remaining > 0) {
    projected = today.addDays(_ceilDiv(remaining, pace));
    final blocks = <int>[];
    for (var k = 0; k < 4; k++) {
      final end = daily.length - 7 * k;
      if (end - 7 < tracked) break;
      blocks.add(daily.sublist(end - 7, end).fold(0, (a, b) => a + b) ~/ 7);
    }
    if (blocks.length >= 2) {
      blocks.sort();
      hasFan = true;
      fastDay = today.addDays(_ceilDiv(remaining, blocks.last));
      slowDay = today.addDays(_ceilDiv(remaining, blocks.first));
      if (fastDay.compareTo(projected) > 0) fastDay = projected;
      if (slowDay.compareTo(projected) < 0) slowDay = projected;
    }
  }
  final deadline = t.deadline;
  final daysLeft = deadline == null ? null : today.daysUntil(deadline) + 1;
  final cumulative = <int>[];
  final average7 = <double>[];
  var running = 0;
  for (var i = 0; i < daily.length; i++) {
    running += daily[i];
    cumulative.add(running);
    final from = i - 6 < 0 ? 0 : i - 6;
    final w = daily.sublist(from, i + 1);
    average7.add(w.fold(0, (a, b) => a + b) / w.length);
  }
  return ProgressChartData(
    firstDay: first,
    today: today,
    cumulative: cumulative,
    daily: daily,
    average7: average7,
    target: t,
    paceSecondsPerDay: pace,
    projectedDay: projected,
    slowDay: slowDay,
    fastDay: fastDay,
    hasFan: hasFan,
    slowOpen: false,
    tooLittleData: tooLittle,
    noRecentWork: !tooLittle && pace == 0,
    tooFar: false,
    requiredDailySeconds: daysLeft == null || daysLeft <= 0
        ? null
        : _ceilDiv(remaining, daysLeft),
    daysEarly: projected != null && deadline != null
        ? projected.daysUntil(deadline)
        : null,
  );
}

/// Pumps [child] in a skill-page-like list (20 px gutters) on a phone.
Future<void> _pump(WidgetTester t, Widget child, {double height = 844}) =>
    pumpPhone(
      t,
      Scaffold(
        body: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
          children: [child],
        ),
      ),
      height: height,
    );

final _inspectPattern = RegExp(
  r'^\d{1,2} [A-Za-zÇĞİÖŞÜçğıöşü]+ · \d+ dk · toplam [\d.,]+ sa$',
);

final _inspectLabels = find.byWidgetPredicate(
  (w) => w is Text && _inspectPattern.hasMatch(w.data ?? ''),
);

void main() {
  group('copy', () {
    test('early', () {
      final d = _data(
        target: _goal(200, deadline: const LocalDay(2027, 6, 1)),
        projected: const LocalDay(2027, 5, 12),
        slow: const LocalDay(2027, 6, 13),
        fast: const LocalDay(2027, 4, 13),
        hasFan: true,
        daysEarly: 20,
        required: 50 * 60,
      );
      expect(chartLabel(d), 'Hedef · 200 saat · 1 Haziran');
      expect(chartBigLine(d), '12 Mayıs · 20 gün erken');
      expect(
        chartSubLine(d),
        'Son 28 günün ortalaması 52 dk/gün. Yavaş haftalarınla 13 Haziran, '
        'hızlı haftalarınla 13 Nisan.',
      );
      expect(chartLateLine(d, null), isNull);
    });

    test('late: gap and the late line', () {
      final d = _data(
        target: _goal(200, deadline: const LocalDay(2027, 4, 30)),
        projected: const LocalDay(2027, 5, 12),
        daysEarly: -12,
        required: 3361,
      );
      expect(chartLabel(d), 'Hedef · 200 saat · 30 Nisan');
      expect(chartBigLine(d), '12 Mayıs · 12 gün geç');
      expect(chartLateLine(d, null), isNull, reason: 'no plan, no figure');
      expect(
        chartLateLine(d, _plan(57 * 60, perDay: 57 * 60)),
        'Yetişmek için günde 57 dk yeter.',
      );
    });

    test('late line: the goal card\'s figure, capped, per study day', () {
      final d = _data(
        target: _goal(200, deadline: const LocalDay(2026, 12, 13)),
        projected: const LocalDay(2027, 5, 12),
        daysEarly: -150,
        required: 900 * 60,
      );
      // Hard catch-up (3 days away): no minutes, like the goal card.
      expect(
        chartLateLine(d, _plan(null, perDay: 900 * 60, hard: true)),
        isNull,
      );
      // Above a full working day even when the card flag is not set.
      expect(
        chartLateLine(d, _plan(null, perDay: fullWorkDaySeconds + 60)),
        isNull,
      );
      // Exactly a working day is still said, in the card's own format.
      expect(
        chartLateLine(d, _plan(null, perDay: fullWorkDaySeconds)),
        'Yetişmek için günde 8 sa yeter.',
      );
      expect(
        chartLateLine(d, _plan(119 * 60, perDay: 88 * 60)),
        'Yetişmek için günde 1 sa 59 dk yeter.',
        reason: 'today\'s share first, as the card says "Bugün 1 sa 59 dk"',
      );
      // Off day: the requirement per study day, not per calendar day.
      expect(
        chartLateLine(d, _plan(null, perDay: 210 * 60)),
        'Yetişmek için günde 3 sa 30 dk yeter.',
      );
      expect(chartLateLine(d, _plan(60, perDay: 0)), isNotNull);
      expect(chartLateLine(d, _plan(null, perDay: 0)), isNull);
      expect(
        chartLateLine(d, _plan(60 * 60, perDay: 60 * 60, hasDeadline: false)),
        isNull,
      );
    });

    test('late with the deadline passed: no late line', () {
      final d = _data(
        target: _goal(200, deadline: const LocalDay(2026, 12, 1)),
        projected: const LocalDay(2027, 5, 12),
        daysEarly: -162,
      );
      expect(chartBigLine(d), '12 Mayıs · 162 gün geç');
      expect(chartLateLine(d, null), isNull);
    });

    test('on time', () {
      final d = _data(
        target: _goal(200, deadline: const LocalDay(2027, 5, 12)),
        projected: const LocalDay(2027, 5, 12),
        daysEarly: 0,
        required: 3000,
      );
      expect(chartBigLine(d), '12 Mayıs · tam zamanında');
      expect(chartLateLine(d, null), isNull);
    });

    test('no deadline', () {
      final d = _data(
        target: _goal(200),
        projected: const LocalDay(2027, 5, 12),
      );
      expect(chartLabel(d), 'Hedef · 200 saat');
      expect(chartBigLine(d), '12 Mayıs');
      expect(chartSubLine(d), 'Son 28 günün ortalaması 52 dk/gün.');
    });

    test('certificate', () {
      final d = _data(
        target: _certificate(CertificateKind.kalfa),
        projected: const LocalDay(2027, 5, 3),
      );
      expect(chartLabel(d), 'Sıradaki · Kalfalık Belgesi · Sv. 50');
      expect(chartBigLine(d), '3 Mayıs');
      expect(
        chartLabel(_data(target: _certificate(CertificateKind.usta))),
        'Sıradaki · İcazetname · Sv. 99',
      );
    });

    test('hidden tier', () {
      final d = _data(
        target: ChartTarget(
          kind: ChartTargetKind.hiddenTier,
          seconds: hiddenTierThresholdSeconds(HiddenTier.cinar),
          tier: HiddenTier.cinar,
        ),
      );
      expect(chartLabel(d), 'Sıradaki · 2.500 saat');
    });

    test('no target left: the total in whole hours', () {
      final d = _data(
        minutes: [10050 * 60 + 40],
        first: _today,
        noTarget: true,
      );
      expect(chartLabel(d), 'Toplam · 10.050 saat');
      expect(chartBigLine(d), isNull);
    });

    test('too little data', () {
      final d = _data(
        first: _today.addDays(-3),
        tooLittleData: true,
        target: _certificate(CertificateKind.cirak),
      );
      expect(chartBigLine(d), isNull);
      expect(chartSubLine(d), 'Tahmin için birkaç gün daha çalış.');
    });

    test('far arrivals carry the year, like the goal card', () {
      final d = _data(
        target: _certificate(CertificateKind.usta),
        projected: const LocalDay(2027, 11, 5),
        slow: const LocalDay(2029, 1, 3),
        fast: const LocalDay(2027, 9, 9),
        hasFan: true,
      );
      expect(chartBigLine(d), '5 Kasım 2027');
      expect(
        chartSubLine(d),
        'Son 28 günün ortalaması 52 dk/gün. Yavaş haftalarınla Ocak 2029, '
        'hızlı haftalarınla 9 Eylül.',
      );
      // Within 300 days: no year.
      final near = _data(projected: _today.addDays(300));
      expect(chartBigLine(near), '6 Ekim');
    });

    test('no recent work', () {
      final d = _data(pace: 0, noRecentWork: true);
      expect(chartBigLine(d), isNull);
      expect(
        chartSubLine(d),
        'Son 4 haftada çalışma yok; varış tarihi çıkmıyor.',
      );
    });

    test('too far', () {
      final d = _data(pace: 1, tooFar: true);
      expect(chartBigLine(d), 'Bu hızla çok uzak');
      expect(chartSubLine(d), 'Son 28 günün ortalaması 0 dk/gün.');
    });

    test('slowOpen', () {
      final d = _data(
        projected: const LocalDay(2027, 5, 12),
        fast: const LocalDay(2027, 4, 13),
        hasFan: true,
        slowOpen: true,
      );
      expect(
        chartSubLine(d),
        'Son 28 günün ortalaması 52 dk/gün. Yavaş haftalarınla tarih '
        'çıkmıyor, hızlı haftalarınla 13 Nisan.',
      );
    });

    test('inspect label, today label and short dates', () {
      final d = _data(first: _today.addDays(-9), minutes: List.filled(10, 45));
      expect(inspectLabel(d, 9), '10 Aralık · 45 dk · toplam 7,5 sa');
      expect(inspectLabel(d, 0), '1 Aralık · 45 dk · toplam 0,8 sa');
      expect(todayLabel(d), '7,5 sa');
      expect(shortDayMonth(const LocalDay(2027, 5, 12)), '12 May');
      expect(shortDayMonth(const LocalDay(2027, 8, 3)), '3 Ağu');
      // The year appears beyond 300 days from today.
      expect(shortDayMonth(_today.addDays(300), today: _today), '6 Eki');
      expect(shortDayMonth(_today.addDays(301), today: _today), '7 Eki 2027');
    });
  });

  group('range start', () {
    final d = _data(first: _sep1);
    test('Tümü starts at the first day', () {
      expect(chartStart(d, ChartRange.all), _sep1);
    });
    test('30 gün and 3 ay go back from today', () {
      expect(chartStart(d, ChartRange.days30), _today.addDays(-29));
      expect(chartStart(d, ChartRange.months3), _today.addDays(-89));
    });
    test('never before the first day', () {
      final short = _data(first: _today.addDays(-40));
      expect(chartStart(short, ChartRange.months3), _today.addDays(-40));
    });
  });

  group('chart models', () {
    test('cumulative axis ends at chartAxisEnd, history up to today', () {
      final d = _derived(
        _mockupMinutes(),
        target: _goal(200, deadline: const LocalDay(2027, 6, 1)),
      );
      final m = CumulativeChartModel.of(d, chartStart(d, ChartRange.months3));
      expect(m.start, _today.addDays(-89));
      expect(m.spanDays, m.start.daysUntil(chartAxisEnd(d)));
      expect(m.todayX, 89);
      expect(m.history.length, 90);
      expect(m.history.last, 68 * _hour);
      expect(m.deadlineX, m.start.daysUntil(const LocalDay(2027, 6, 1)));
      expect(m.hasPlan, isTrue);
      expect(m.fastX, isNotNull);
      expect(m.slowX, isNotNull);
    });

    test('slowOpen: the fan has no slow end', () {
      final d = _data(
        projected: const LocalDay(2027, 5, 12),
        fast: const LocalDay(2027, 4, 13),
        hasFan: true,
        slowOpen: true,
      );
      final m = CumulativeChartModel.of(d, d.firstDay);
      expect(m.hasFan, isTrue);
      expect(m.slowX, isNull);
      expect(m.fastX, isNotNull);
    });

    test('daily: 30 slots ending today, minutes and the average', () {
      final d = _data(first: _today.addDays(-9), minutes: List.filled(10, 45));
      final m = DailyChartModel.of(d);
      expect(m.minutes.length, 30);
      expect(m.minutes.take(20), everyElement(isNull));
      expect(m.minutes.last, 45);
      expect(m.firstSlot, 20);
      expect(m.lastLabel, '45 dk');
    });

    test('labels stay in the chart and clear of the y-axis at 1.3', () {
      const scaler = TextScaler.linear(1.3);
      const size = Size(318, 318 * 190 / 312);
      final cases = <ProgressChartData>[
        _derived(
          _mockupMinutes(),
          target: _goal(200, deadline: const LocalDay(2027, 6, 1)),
        ),
        _derived(
          _mockupMinutes(),
          target: _goal(200, deadline: const LocalDay(2027, 4, 30)),
        ),
        _derived(_mockupMinutes()),
        _derived(_threeYears, first: _threeYearsAgo),
        _derived(
          _threeYears,
          first: _threeYearsAgo,
          target: _goal(800, deadline: const LocalDay(2026, 12, 20)),
        ),
      ];
      for (final d in cases) {
        for (final r in ChartRange.values) {
          final painter = CumulativeChartPainter(
            model: CumulativeChartModel.of(d, chartStart(d, r)),
            textScaler: scaler,
          );
          _expectClearLabels(painter.debugLabelRects(size), size, '$r');
        }
        final daily = DailyChartPainter(
          model: DailyChartModel.of(d),
          textScaler: scaler,
        );
        const dailySize = Size(318, 318 * 120 / 312);
        _expectClearLabels(daily.debugLabelRects(dailySize), dailySize, 'd');
      }
    });
  });

  group('ProgressCard', () {
    final early = _derived(
      _mockupMinutes(),
      target: _goal(200, deadline: const LocalDay(2027, 6, 1)),
    );
    final late = _derived(
      _mockupMinutes(),
      target: _goal(200, deadline: const LocalDay(2027, 4, 30)),
    );

    testWidgets('tapping "3 ay" picks three months', (t) async {
      ChartRange? picked;
      await _pump(
        t,
        ProgressCard(
          data: early,
          range: ChartRange.all,
          onRange: (r) => picked = r,
        ),
      );
      expect(find.text('30 gün'), findsOneWidget);
      expect(find.text('Tümü'), findsOneWidget);
      await t.tap(find.text('3 ay'));
      expect(picked, ChartRange.months3);
    });

    testWidgets('a tap shows that day, gone after 2 s', (t) async {
      final d = _data(first: _today.addDays(-9), minutes: List.filled(10, 45));
      await _pump(
        t,
        ProgressCard(data: d, range: ChartRange.all, onRange: (_) {}),
      );
      final chart = find.byKey(const ValueKey('progress-chart'));
      // Far left of the chart: the nearest day is the first.
      await t.tapAt(t.getTopLeft(chart) + const Offset(2, 40));
      await t.pump();
      expect(find.text('1 Aralık · 45 dk · toplam 0,8 sa'), findsOneWidget);
      // Far right, past today: the nearest day up to today is today.
      await t.tapAt(t.getTopRight(chart) + const Offset(-2, 40));
      await t.pump();
      expect(find.text('10 Aralık · 45 dk · toplam 7,5 sa'), findsOneWidget);
      expect(_inspectLabels, findsOneWidget);
      await t.pump(const Duration(seconds: 2));
      expect(find.textContaining(' · toplam '), findsNothing);
    });

    testWidgets('a drag moves the marker and clears after lifting', (t) async {
      final d = _data(first: _today.addDays(-9), minutes: List.filled(10, 45));
      await _pump(
        t,
        ProgressCard(data: d, range: ChartRange.all, onRange: (_) {}),
      );
      final chart = find.byKey(const ValueKey('progress-chart'));
      final g = await t.startGesture(t.getTopLeft(chart) + const Offset(2, 40));
      await g.moveBy(const Offset(40, 0));
      await g.moveBy(const Offset(-40, 0));
      await t.pump();
      expect(find.text('1 Aralık · 45 dk · toplam 0,8 sa'), findsOneWidget);
      await g.up();
      await t.pump(const Duration(milliseconds: 1000));
      expect(find.textContaining(' · toplam '), findsOneWidget);
      await t.pump(const Duration(milliseconds: 600));
      expect(find.textContaining(' · toplam '), findsNothing);
    });

    testWidgets('late: the late line and the extend action', (t) async {
      var extended = 0;
      await _pump(
        t,
        ProgressCard(
          data: late,
          range: ChartRange.all,
          onRange: (_) {},
          plan: _latePlan,
          onExtendDeadline: () => extended++,
        ),
      );
      expect(find.text(chartBigLine(late)!), findsOneWidget);
      expect(chartBigLine(late), endsWith('gün geç'));
      expect(find.text(chartLateLine(late, _latePlan)!), findsOneWidget);
      await t.tap(find.text('Tarihi uzat'));
      expect(extended, 1);
    });

    testWidgets('early: no late line, no extend action', (t) async {
      await _pump(
        t,
        ProgressCard(
          data: early,
          range: ChartRange.all,
          onRange: (_) {},
          onExtendDeadline: () {},
        ),
      );
      expect(find.textContaining('gün erken'), findsOneWidget);
      expect(find.textContaining('Yetişmek için'), findsNothing);
      expect(find.text('Tarihi uzat'), findsNothing);
      for (final l in ['Biriken', 'Plan', 'Tahmin', 'Aralık']) {
        expect(find.text(l), findsOneWidget);
      }
    });

    testWidgets('legend follows what is drawn', (t) async {
      final d = _derived(List.filled(4, 30), first: _today.addDays(-3));
      await _pump(
        t,
        ProgressCard(data: d, range: ChartRange.all, onRange: (_) {}),
      );
      expect(find.text('Biriken'), findsOneWidget);
      for (final l in ['Plan', 'Tahmin', 'Aralık']) {
        expect(find.text(l), findsNothing);
      }
      expect(find.text('Tahmin için birkaç gün daha çalış.'), findsOneWidget);
    });

    testWidgets('390 px at 1.3: a 10-hour day, 3 years, no overflow', (
      t,
    ) async {
      t.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      final d = _derived(
        _threeYears,
        first: _threeYearsAgo,
        target: _goal(1000, deadline: const LocalDay(2027, 1, 31)),
      );
      for (final r in ChartRange.values) {
        await _pump(
          t,
          Column(
            spacing: 10,
            children: [
              ProgressCard(
                data: d,
                range: r,
                onRange: (_) {},
                onExtendDeadline: () {},
              ),
              DailyCard(data: d),
            ],
          ),
          height: 1400,
        );
        expect(t.takeException(), isNull);
      }
      await t.tapAt(
        t.getTopRight(find.byKey(const ValueKey('daily-chart'))) +
            const Offset(-2, 30),
      );
      await t.pump();
      expect(t.takeException(), isNull);
      expect(find.text('10 Aralık · 600 dk · toplam 739 sa'), findsOneWidget);
    });
  });

  group('DailyCard', () {
    testWidgets('header, legend and a tap on today', (t) async {
      final d = _data(first: _today.addDays(-9), minutes: List.filled(10, 45));
      await _pump(t, DailyCard(data: d));
      expect(find.text('Günlük çalışma · son 30 gün'), findsOneWidget);
      expect(find.text('7 günlük ortalama'), findsOneWidget);
      final chart = find.byKey(const ValueKey('daily-chart'));
      await t.tapAt(t.getTopRight(chart) + const Offset(-2, 30));
      await t.pump();
      expect(find.text('10 Aralık · 45 dk · toplam 7,5 sa'), findsOneWidget);
      // Before the first day there is nothing: the first day is picked.
      await t.tapAt(t.getTopLeft(chart) + const Offset(60, 30));
      await t.pump();
      expect(find.text('1 Aralık · 45 dk · toplam 0,8 sa'), findsOneWidget);
      await t.pump(const Duration(seconds: 2));
      expect(find.textContaining(' · toplam '), findsNothing);
    });
  });

  group('goldens', () {
    final minutes = _mockupMinutes();

    testWidgets('goal, early', (t) async {
      final d = _derived(
        minutes,
        target: _goal(200, deadline: const LocalDay(2027, 6, 1)),
      );
      await _pump(
        t,
        ProgressCard(data: d, range: ChartRange.all, onRange: (_) {}),
        height: 560,
      );
      await expectGolden(t, 'progress_goal_early');
    }, tags: 'golden');

    testWidgets('goal, late', (t) async {
      final d = _derived(
        minutes,
        target: _goal(200, deadline: const LocalDay(2027, 4, 30)),
      );
      await _pump(
        t,
        ProgressCard(
          data: d,
          range: ChartRange.all,
          onRange: (_) {},
          plan: _latePlan,
          onExtendDeadline: () {},
        ),
        height: 620,
      );
      await expectGolden(t, 'progress_goal_late');
    }, tags: 'golden');

    testWidgets('certificate', (t) async {
      final d = _derived(minutes);
      await _pump(
        t,
        ProgressCard(data: d, range: ChartRange.all, onRange: (_) {}),
        height: 560,
      );
      await expectGolden(t, 'progress_certificate');
    }, tags: 'golden');

    testWidgets('little data', (t) async {
      final d = _derived([25, 40, 0, 35], first: _today.addDays(-3));
      await _pump(
        t,
        ProgressCard(data: d, range: ChartRange.all, onRange: (_) {}),
        height: 520,
      );
      await expectGolden(t, 'progress_little_data');
    }, tags: 'golden');

    testWidgets('daily', (t) async {
      // One long day (150 min) shows the cap mark.
      final m = [...minutes];
      m[m.length - 13] = 150;
      await _pump(t, DailyCard(data: _derived(m)), height: 260);
      await expectGolden(t, 'progress_daily');
    }, tags: 'golden');
  });
}

/// Every rect inside [size]; the other labels clear of the y-axis labels
/// and of each other.
void _expectClearLabels(ChartLabelRects r, Size size, String reason) {
  final bounds = Offset.zero & size;
  for (final rect in [...r.axis, ...r.marks]) {
    expect(
      bounds.inflate(0.5).contains(rect.topLeft) &&
          bounds.inflate(0.5).contains(rect.bottomRight),
      isTrue,
      reason: '$reason: $rect outside $size',
    );
  }
  for (final y in r.yAxis) {
    for (final other in [...r.marks, ...r.xAxis]) {
      expect(
        y.overlaps(other),
        isFalse,
        reason: '$reason: $other overlaps y label $y',
      );
    }
  }
  for (var i = 0; i < r.marks.length; i++) {
    for (var j = i + 1; j < r.marks.length; j++) {
      expect(
        r.marks[i].overlaps(r.marks[j]),
        isFalse,
        reason: '$reason: ${r.marks[i]} overlaps ${r.marks[j]}',
      );
    }
  }
}
