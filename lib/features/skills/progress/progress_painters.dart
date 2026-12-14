import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

import '../../../domain/day.dart';
import '../../../domain/format.dart';
import '../../../domain/progress_chart.dart';
import '../../../ui/pixel/pixel_canvas.dart';
import '../../../ui/theme.dart';
import 'progress_copy.dart';

/// Where a chart's labels landed, so tests can check that none is clipped
/// and none covers an axis label.
class ChartLabelRects {
  const ChartLabelRects({
    required this.yAxis,
    required this.xAxis,
    required this.marks,
  });

  final List<Rect> yAxis;
  final List<Rect> xAxis;

  /// Labels of points: the today dot, the arrival, the deadline, the last
  /// average.
  final List<Rect> marks;

  List<Rect> get axis => [...yAxis, ...xAxis];
}

/// A chart that can be inspected: maps a tap to a day and back.
abstract class InspectableChartPainter extends CustomPainter {
  const InspectableChartPainter({required this.textScaler, this.inspect});

  final TextScaler textScaler;

  /// The inspected position (day offset or slot), drawn as a thin marker.
  final int? inspect;

  /// The nearest inspectable position to [dx].
  int indexAt(double dx, Size size);

  /// The x of [index].
  double xOf(int index, Size size);

  /// Where the labels land at [size], without painting anywhere.
  @visibleForTesting
  ChartLabelRects debugLabelRects(Size size);

  /// The cells the chart paints at [size], in paint order.
  @visibleForTesting
  List<PixelCell> debugCells(Size size);
}

/// One painted cell, as [PixelCanvas] records it.
typedef PixelCell = ({int x, int y, Color color});

/// The colour of each series, shared by the painters and the legend.
abstract final class ChartColors {
  /// The cumulative line.
  static const Color line = MeskColors.xp;

  /// The dithered fill under the cumulative line.
  static const Color lineFill = MeskColors.heat1;

  /// The plan line.
  static const Color plan = MeskColors.info;

  /// The projection line.
  static const Color projection = MeskColors.xp;

  /// The target line.
  static const Color target = MeskColors.text;

  /// The fan.
  static const Color fan = MeskColors.info;

  /// The daily bars.
  static const Color bar = MeskColors.xp;

  /// The 7-day average.
  static const Color average = MeskColors.accent;
}

/// The side of a chart cell in logical pixels.
const double chartCell = 3;

/// The cell that holds the pixel [p].
int chartCellOf(double p) => (p / chartCell).floor();

/// The cell corner nearest to the pixel [p].
int chartCorner(double p) => (p / chartCell).round();

// ---------------------------------------------------------------------------
// Models: pixel-independent.

/// What the cumulative chart draws, in days from [start] and seconds.
class CumulativeChartModel {
  const CumulativeChartModel({
    required this.start,
    required this.firstIndex,
    required this.spanDays,
    required this.todayX,
    required this.history,
    required this.yMax,
    required this.yTicks,
    required this.xTicks,
    required this.todayText,
    this.target,
    this.planX0,
    this.planSeconds0 = 0,
    this.deadlineX,
    this.projX,
    this.projLabel,
    this.hasFan = false,
    this.fastX,
    this.slowX,
  });

  /// [d] from [start] (one of the range starts) to `chartAxisEnd(d)`.
  factory CumulativeChartModel.of(ProgressChartData d, LocalDay start) {
    final firstIndex = d.firstDay.daysUntil(start);
    final todayX = start.daysUntil(d.today);
    final span = start.daysUntil(chartAxisEnd(d));
    final total = d.cumulative.last;
    final t = d.target;
    final top = t?.seconds ?? total;
    final yMax = math.max(math.max(top, total), 3600) * 1.25;
    final yTicks = <(double, String)>[];
    for (final v in [0.0, top / 2, top.toDouble()]) {
      final label = formatCount((v / 3600).round());
      if (yTicks.any((e) => e.$2 == label)) continue;
      yTicks.add((v, label));
    }
    int? x(LocalDay? day) => day == null ? null : start.daysUntil(day);
    final deadline = t?.deadline;
    final planStart = t?.planStartDay;
    final hasPlan = deadline != null && planStart != null;
    final projected = d.projectedDay;
    final hasFan = d.hasFan && d.fastDay != null && projected != null;
    return CumulativeChartModel(
      start: start,
      firstIndex: firstIndex,
      spanDays: span,
      todayX: todayX,
      history: d.cumulative.sublist(firstIndex),
      yMax: yMax,
      yTicks: yTicks,
      xTicks: _axisTicks(start, span),
      todayText: todayLabel(d),
      target: t?.seconds,
      planX0: hasPlan ? x(planStart)! - 1 : null,
      planSeconds0: hasPlan ? t!.planStartSeconds : 0,
      deadlineX: x(deadline),
      projX: x(projected),
      projLabel: projected == null
          ? null
          : shortDayMonth(projected, today: d.today),
      hasFan: hasFan,
      fastX: hasFan ? x(d.fastDay) : null,
      slowX: hasFan && !d.slowOpen ? x(d.slowDay) : null,
    );
  }

  final LocalDay start;

  /// Index into the data of [start].
  final int firstIndex;

  /// Days from [start] to the axis end.
  final int spanDays;
  final int todayX;

  /// Seconds at the end of each day from [start] to today.
  final List<int> history;
  final double yMax;
  final List<(double, String)> yTicks;
  final List<(int, String)> xTicks;
  final String todayText;
  final int? target;

  /// The plan line runs from ([planX0], [planSeconds0]) to the deadline at
  /// the target; null without a deadline.
  final int? planX0;
  final int planSeconds0;
  final int? deadlineX;
  final int? projX;
  final String? projLabel;
  final bool hasFan;
  final int? fastX;

  /// Null with a fan means the slow edge runs open to the axis end.
  final int? slowX;

  bool get hasPlan => planX0 != null && deadlineX != null && target != null;
}

/// Time-axis ticks over [span] days from [start]: Mondays for a short axis,
/// months for a medium one, years for a long one, at most about five.
List<(int, String)> _axisTicks(LocalDay start, int span) {
  final end = start.addDays(span);
  final ticks = <(int, String)>[];
  if (span <= 75) {
    for (var i = 2; i <= span; i++) {
      final day = start.addDays(i);
      if (day.weekday == 1) ticks.add((i, shortDayMonth(day)));
    }
    return ticks;
  }
  final yearly = span > 540;
  final firsts = <LocalDay>[];
  var y = start.year;
  var m = yearly ? 1 : start.month;
  while (true) {
    final day = LocalDay(y, m, 1);
    if (day.compareTo(end) > 0) break;
    if (day.compareTo(start) >= 0) firsts.add(day);
    if (yearly) {
      y++;
    } else {
      m++;
      if (m > 12) {
        m = 1;
        y++;
      }
    }
  }
  final step = (firsts.length / 5).ceil().clamp(1, 1 << 20);
  final month = DateFormat('MMM', 'tr');
  for (var i = 0; i < firsts.length; i += step) {
    final day = firsts[i];
    ticks.add((
      start.daysUntil(day),
      yearly ? '${day.year}' : month.format(day.toDateTime()),
    ));
  }
  return ticks;
}

/// What the daily chart draws: the last 30 days in minutes.
class DailyChartModel {
  const DailyChartModel({
    required this.firstIndex,
    required this.firstSlot,
    required this.minutes,
    required this.average,
    required this.xTicks,
    required this.lastLabel,
  });

  factory DailyChartModel.of(ProgressChartData d) {
    final firstIndex = d.daily.length - slots;
    return DailyChartModel(
      firstIndex: firstIndex,
      firstSlot: math.max(0, -firstIndex),
      minutes: [
        for (var s = 0; s < slots; s++)
          firstIndex + s < 0 ? null : d.daily[firstIndex + s] / 60,
      ],
      average: [
        for (var s = 0; s < slots; s++)
          firstIndex + s < 0 ? null : d.average7[firstIndex + s] / 60,
      ],
      xTicks: [
        for (var s = 2; s < slots; s++)
          if (d.today.addDays(s - slots + 1).weekday == 1)
            (s, shortDayMonth(d.today.addDays(s - slots + 1))),
      ],
      lastLabel: '${(d.average7.last / 60).round()} dk',
    );
  }

  static const int slots = 30;

  /// Minutes the y-axis shows; taller bars are capped.
  static const double maxMinutes = 120;

  /// Index into the data of slot 0 (negative when the data is shorter).
  final int firstIndex;

  /// The first slot with data.
  final int firstSlot;
  final List<double?> minutes;
  final List<double?> average;
  final List<(int, String)> xTicks;
  final String lastLabel;
}

// ---------------------------------------------------------------------------
// Drawing helpers.

const TextStyle chartAxisStyle = TextStyle(
  fontFamily: MeskType.mono,
  fontSize: 16,
  height: 1,
  color: MeskColors.muted,
);
final TextStyle _todayStyle = chartAxisStyle.copyWith(color: MeskColors.text);
final TextStyle _markStyle = chartAxisStyle.copyWith(color: MeskColors.accent);

/// A label with a halo in the card colour, so lines under it stay apart.
class ChartLabel {
  ChartLabel(String text, TextStyle style, TextScaler scaler)
    : _fill = _layout(text, style, scaler),
      _halo = _layout(
        text,
        style.copyWith(
          foreground: Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4
            ..strokeJoin = StrokeJoin.round
            ..color = MeskColors.surface,
          color: null,
        ),
        scaler,
      );

  final TextPainter _fill;
  final TextPainter _halo;

  static TextPainter _layout(String text, TextStyle style, TextScaler s) =>
      TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: TextDirection.ltr,
        textScaler: s,
        maxLines: 1,
      )..layout();

  Size get size => _fill.size;

  void paint(Canvas canvas, Offset at) {
    _halo.paint(canvas, at);
    _fill.paint(canvas, at);
  }
}

/// Places a label of [size] next to [p], trying left-above first and then
/// the other sides, so it stays inside [bounds] and clear of [taken]. Null
/// when no side has room.
Rect? placeChartLabel(
  Size size,
  Offset p,
  Rect bounds,
  List<Rect> taken, {
  double gapX = 6,
  double gapY = 5,
}) {
  final left = p.dx - gapX - size.width;
  final right = p.dx + gapX;
  final above = p.dy - gapY - size.height;
  final below = p.dy + gapY;
  final candidates = [
    Rect.fromLTWH(left, above, size.width, size.height),
    Rect.fromLTWH(right, above, size.width, size.height),
    Rect.fromLTWH(left, below, size.width, size.height),
    Rect.fromLTWH(right, below, size.width, size.height),
    Rect.fromLTWH(p.dx - size.width / 2, above - 2, size.width, size.height),
    Rect.fromLTWH(p.dx - size.width / 2, below + 2, size.width, size.height),
  ];
  bool inside(Rect r) =>
      r.left >= bounds.left &&
      r.top >= bounds.top &&
      r.right <= bounds.right &&
      r.bottom <= bounds.bottom;
  bool free(Rect r) => !taken.any(r.overlaps);
  for (final c in candidates) {
    if (inside(c) && free(c)) return c;
  }
  // Nudge the preferred spots into the bounds.
  for (final c in candidates) {
    final dx = c.left < bounds.left
        ? bounds.left - c.left
        : (c.right > bounds.right ? bounds.right - c.right : 0.0);
    final dy = c.top < bounds.top
        ? bounds.top - c.top
        : (c.bottom > bounds.bottom ? bounds.bottom - c.bottom : 0.0);
    final moved = c.shift(Offset(dx, dy));
    if (inside(moved) && free(moved)) return moved;
  }
  return null;
}

/// Runs [paint] on a throwaway canvas.
ChartLabelRects _dryRun(ChartLabelRects Function(Canvas) paint) {
  final recorder = ui.PictureRecorder();
  final rects = paint(Canvas(recorder));
  recorder.endRecording().dispose();
  return rects;
}

/// Runs [paint] on a throwaway canvas and returns the cells it recorded.
List<PixelCell> dryChartCells(
  void Function(Canvas, List<PixelCell> sink) paint,
) {
  final recorder = ui.PictureRecorder();
  final sink = <PixelCell>[];
  paint(Canvas(recorder), sink);
  recorder.endRecording().dispose();
  return sink;
}

/// Y-axis labels right-aligned left of the plot, each centred on its
/// value, plus x-axis labels centred under their ticks, skipped when they
/// would touch the previous one.
class ChartAxes {
  ChartAxes({required this.yLabels, required this.xLabels});

  final List<(ChartLabel, double)> yLabels;
  final List<(ChartLabel, double)> xLabels;

  static double width(Iterable<ChartLabel> labels) =>
      labels.fold(0, (w, l) => math.max(w, l.size.width));

  static double height(Iterable<ChartLabel> labels, TextScaler s) =>
      labels.isEmpty
      ? ChartLabel('0', chartAxisStyle, s).size.height
      : labels.fold(0, (h, l) => math.max(h, l.size.height));

  (List<Rect>, List<Rect>) paint(
    Canvas canvas,
    PixelCanvas pc,
    Rect plot,
    Size size,
    double Function(double) y,
    double Function(double) x,
  ) {
    final yRects = <Rect>[];
    for (final (label, v) in yLabels) {
      final py = y(v);
      pc.dotted(
        chartCellOf(plot.left),
        chartCellOf(py),
        chartCellOf(plot.right) - 1,
        chartCellOf(py),
        MeskColors.frameMuted,
        every: 3,
      );
      final s = label.size;
      yRects.add(
        Rect.fromLTWH(
          plot.left - 6 - s.width,
          py - s.height / 2,
          s.width,
          s.height,
        ),
      );
    }
    pc.flush();
    for (var i = 0; i < yRects.length; i++) {
      yLabels[i].$1.paint(canvas, yRects[i].topLeft);
    }
    final xRects = <Rect>[];
    var lastRight = double.negativeInfinity;
    for (final (label, v) in xLabels) {
      final cx = x(v);
      if (cx < plot.left - 0.5 || cx > plot.right + 0.5) continue;
      final s = label.size;
      final left = (cx - s.width / 2).clamp(plot.left, size.width - s.width);
      if (left < lastRight + 8) continue;
      final r = Rect.fromLTWH(left, plot.bottom + 5, s.width, s.height);
      label.paint(canvas, r.topLeft);
      xRects.add(r);
      lastRight = r.right;
    }
    return (yRects, xRects);
  }
}

// ---------------------------------------------------------------------------
// The cumulative chart.

/// The top chart: the gilt cumulative line with its fill and today dot, the
/// target line, the plan and deadline of a goal, the dotted projection with
/// its arrival dot, and the range fan.
class CumulativeChartPainter extends InspectableChartPainter {
  const CumulativeChartPainter({
    required this.model,
    required super.textScaler,
    super.inspect,
  });

  final CumulativeChartModel model;

  static const double _top = 8;
  static const double _right = 8;

  ({Rect plot, ChartAxes axes}) _frame(Size size) {
    final y = [
      for (final (_, l) in model.yTicks)
        ChartLabel(l, chartAxisStyle, textScaler),
    ];
    final x = [
      for (final (_, l) in model.xTicks)
        ChartLabel(l, chartAxisStyle, textScaler),
    ];
    final left = ChartAxes.width(y) + 10;
    final bottom = ChartAxes.height(x, textScaler) + 7;
    return (
      plot: Rect.fromLTRB(
        left,
        math.max(_top, ChartAxes.height(y, textScaler) / 2 + 1),
        size.width - _right,
        size.height - bottom,
      ),
      axes: ChartAxes(
        yLabels: [
          for (var i = 0; i < y.length; i++) (y[i], model.yTicks[i].$1),
        ],
        xLabels: [
          for (var i = 0; i < x.length; i++)
            (x[i], model.xTicks[i].$1.toDouble()),
        ],
      ),
    );
  }

  double _x(Rect plot, num day) =>
      plot.left + day / math.max(model.spanDays, 1) * plot.width;

  double _y(Rect plot, num seconds) =>
      plot.bottom - seconds / model.yMax * plot.height;

  @override
  int indexAt(double dx, Size size) {
    final plot = _frame(size).plot;
    final day = ((dx - plot.left) / plot.width * math.max(model.spanDays, 1))
        .round();
    return day.clamp(0, model.todayX);
  }

  @override
  double xOf(int index, Size size) => _x(_frame(size).plot, index);

  @override
  void paint(Canvas canvas, Size size) => _paint(canvas, size);

  @override
  ChartLabelRects debugLabelRects(Size size) => _dryRun((c) => _paint(c, size));

  @override
  List<PixelCell> debugCells(Size size) =>
      dryChartCells((c, sink) => _paint(c, size, sink));

  ChartLabelRects _paint(Canvas canvas, Size size, [List<PixelCell>? sink]) {
    final (:plot, :axes) = _frame(size);
    double x(num d) => _x(plot, d);
    double y(num s) => _y(plot, s);
    final pc = PixelCanvas(canvas, cell: chartCell, record: sink != null);
    final (yRects, xRects) = axes.paint(
      canvas,
      pc,
      plot,
      size,
      (v) => y(v),
      (v) => x(v),
    );
    final m = model;
    final target = m.target;
    final today = Offset(x(m.todayX), y(m.history.last));
    int cx(num d) => chartCellOf(x(d));
    int cy(num s) => chartCellOf(y(s));

    canvas.save();
    canvas.clipRect(Rect.fromLTRB(plot.left, 0, plot.right, plot.bottom + 1));

    // Deadline and plan.
    final deadlineX = m.deadlineX;
    if (deadlineX != null && deadlineX <= m.spanDays) {
      pc.dotted(
        cx(deadlineX),
        chartCellOf(plot.top),
        cx(deadlineX),
        chartCellOf(plot.bottom) - 1,
        MeskColors.heat2,
      );
    }
    if (m.hasPlan) {
      pc.dotted(
        cx(m.planX0!),
        cy(m.planSeconds0),
        cx(deadlineX!),
        cy(target!),
        ChartColors.plan,
      );
    }

    // The fan.
    if (m.hasFan && target != null) {
      final slowX = m.slowX;
      final wedge = [
        math.Point(chartCorner(today.dx), chartCorner(today.dy)),
        math.Point(chartCorner(x(m.fastX!)), chartCorner(y(target))),
      ];
      if (slowX != null) {
        wedge.add(math.Point(chartCorner(x(slowX)), chartCorner(y(target))));
      } else {
        // Open: the slow edge stays flat to the axis end.
        wedge
          ..add(math.Point(chartCorner(plot.right), chartCorner(y(target))))
          ..add(math.Point(chartCorner(plot.right), chartCorner(today.dy)));
      }
      pc.fillPolygon(wedge, ChartColors.fan, dither: true);
    }

    // What has been collected.
    final fill = [
      for (var i = 0; i < m.history.length; i++)
        math.Point(chartCorner(x(i)), chartCorner(y(m.history[i]))),
      math.Point(chartCorner(today.dx), chartCorner(plot.bottom)),
      math.Point(chartCorner(x(0)), chartCorner(plot.bottom)),
    ];
    pc.fillPolygon(fill, ChartColors.lineFill, dither: true);
    for (var i = 1; i < m.history.length; i++) {
      pc.line(
        cx(i - 1),
        cy(m.history[i - 1]),
        cx(i),
        cy(m.history[i]),
        ChartColors.line,
      );
    }

    // The projection.
    final projX = m.projX;
    if (projX != null && target != null) {
      pc.dotted(
        chartCellOf(today.dx),
        chartCellOf(today.dy),
        cx(projX),
        cy(target),
        ChartColors.projection,
      );
    }

    // The target.
    if (target != null) {
      pc.dotted(
        chartCellOf(plot.left),
        cy(target),
        chartCellOf(plot.right),
        cy(target),
        ChartColors.target,
      );
    }

    // The inspect marker.
    final inspect = this.inspect;
    if (inspect != null && inspect >= 0 && inspect < m.history.length) {
      pc.dotted(
        cx(inspect),
        chartCellOf(plot.top),
        cx(inspect),
        chartCellOf(plot.bottom) - 1,
        MeskColors.muted,
      );
      _block(pc, Offset(x(inspect), y(m.history[inspect])), MeskColors.text);
    }
    pc.flush();
    canvas.restore();

    // Markers and their labels.
    final bounds = Rect.fromLTRB(plot.left, 0, size.width, plot.bottom);
    final marks = <Rect>[];
    _block(pc, today, MeskColors.text, halo: true);
    final todayText = ChartLabel(m.todayText, _todayStyle, textScaler);
    final todayRect = placeChartLabel(todayText.size, today, bounds, marks);
    if (projX != null && target != null && projX <= m.spanDays) {
      _block(pc, Offset(x(projX), y(target)), MeskColors.accent, halo: true);
    }
    pc.flush();
    if (todayRect != null) {
      todayText.paint(canvas, todayRect.topLeft);
      marks.add(todayRect);
    }
    if (projX != null && target != null && projX <= m.spanDays) {
      final arrival = Offset(x(projX), y(target));
      final text = ChartLabel(m.projLabel!, _markStyle, textScaler);
      final r = placeChartLabel(text.size, arrival, bounds, marks, gapX: 8);
      if (r != null) {
        text.paint(canvas, r.topLeft);
        marks.add(r);
      }
    }
    if (deadlineX != null && deadlineX <= m.spanDays && deadlineX >= 0) {
      final text = ChartLabel('son tarih', chartAxisStyle, textScaler);
      final r = placeChartLabel(
        text.size,
        Offset(x(deadlineX), plot.bottom - 1),
        bounds,
        [...marks, ...yRects],
        gapX: 4,
        gapY: 3,
      );
      if (r != null) {
        text.paint(canvas, r.topLeft);
        marks.add(r);
      }
    }
    sink?.addAll(pc.recorded);
    return ChartLabelRects(yAxis: yRects, xAxis: xRects, marks: marks);
  }

  /// A 2x2-cell marker centred on [p], on a black 4x4 halo when [halo].
  static void _block(
    PixelCanvas pc,
    Offset p,
    Color color, {
    bool halo = false,
  }) {
    final x = chartCorner(p.dx) - 1;
    final y = chartCorner(p.dy) - 1;
    if (halo) pc.rect(x - 1, y - 1, 4, 4, MeskColors.bg);
    pc.rect(x, y, 2, 2, color);
  }

  @override
  bool shouldRepaint(CumulativeChartPainter old) =>
      old.model != model ||
      old.inspect != inspect ||
      old.textScaler != textScaler;
}

// ---------------------------------------------------------------------------
// The daily chart.

/// The bottom chart: a bar of minutes for each of the last 30 days on a
/// 0–120 axis (taller bars capped with a small mark) and the gilt 7-day
/// average with its last value.
class DailyChartPainter extends InspectableChartPainter {
  const DailyChartPainter({
    required this.model,
    required super.textScaler,
    super.inspect,
  });

  final DailyChartModel model;

  static const double _top = 8;
  static const double _right = 8;
  static const List<double> _ticks = [0, 60, 120];

  ({Rect plot, ChartAxes axes}) _frame(Size size) {
    final y = [
      for (final v in _ticks)
        ChartLabel('${v.round()}', chartAxisStyle, textScaler),
    ];
    final x = [
      for (final (_, l) in model.xTicks)
        ChartLabel(l, chartAxisStyle, textScaler),
    ];
    final left = ChartAxes.width(y) + 10;
    final bottom = ChartAxes.height(x, textScaler) + 7;
    return (
      plot: Rect.fromLTRB(
        left,
        math.max(_top, ChartAxes.height(y, textScaler) / 2 + 1),
        size.width - _right,
        size.height - bottom,
      ),
      axes: ChartAxes(
        yLabels: [for (var i = 0; i < y.length; i++) (y[i], _ticks[i])],
        xLabels: [
          for (var i = 0; i < x.length; i++) (x[i], model.xTicks[i].$1 + 0.5),
        ],
      ),
    );
  }

  double _slot(Rect plot) => plot.width / DailyChartModel.slots;

  @override
  int indexAt(double dx, Size size) {
    final plot = _frame(size).plot;
    return ((dx - plot.left) / _slot(plot)).floor().clamp(
      model.firstSlot,
      DailyChartModel.slots - 1,
    );
  }

  @override
  double xOf(int index, Size size) {
    final plot = _frame(size).plot;
    return plot.left + (index + 0.5) * _slot(plot);
  }

  @override
  void paint(Canvas canvas, Size size) => _paint(canvas, size);

  @override
  ChartLabelRects debugLabelRects(Size size) => _dryRun((c) => _paint(c, size));

  @override
  List<PixelCell> debugCells(Size size) =>
      dryChartCells((c, sink) => _paint(c, size, sink));

  ChartLabelRects _paint(Canvas canvas, Size size, [List<PixelCell>? sink]) {
    final (:plot, :axes) = _frame(size);
    final inspect = this.inspect;
    final w = _slot(plot);
    double y(double minutes) =>
        plot.bottom -
        math.min(minutes, DailyChartModel.maxMinutes) /
            DailyChartModel.maxMinutes *
            plot.height;
    double cx(num slot) => plot.left + slot * w;
    final pc = PixelCanvas(canvas, cell: chartCell, record: sink != null);
    final (yRects, xRects) = axes.paint(
      canvas,
      pc,
      plot,
      size,
      y,
      (v) => cx(v),
    );

    final bottom = chartCellOf(plot.bottom);
    for (var s = 0; s < DailyChartModel.slots; s++) {
      final m = model.minutes[s];
      if (m == null || m <= 0) continue;
      final x0 = chartCorner(cx(s + 0.15));
      final x1 = math.max(x0 + 1, chartCorner(cx(s + 0.85)));
      final top = math.min(chartCellOf(y(m)), bottom - 1);
      pc.rect(
        x0,
        top,
        x1 - x0,
        bottom - top,
        s == inspect ? MeskColors.text : ChartColors.bar,
      );
      if (m > DailyChartModel.maxMinutes) {
        pc.rect(x0 - 1, top - 2, x1 - x0 + 2, 1, MeskColors.muted);
      }
    }

    if (inspect != null) {
      final ix = chartCellOf(cx(inspect + 0.5));
      pc.dotted(ix, chartCellOf(plot.top), ix, bottom - 1, MeskColors.muted);
    }

    int? lastX;
    int? lastY;
    for (var s = 0; s < DailyChartModel.slots; s++) {
      final a = model.average[s];
      if (a == null) continue;
      final px = chartCellOf(cx(s + 0.5));
      final py = chartCellOf(y(a));
      if (lastX != null) pc.line(lastX, lastY!, px, py, ChartColors.average);
      lastX = px;
      lastY = py;
    }

    final marks = <Rect>[];
    final lastAverage = model.average.last;
    if (lastAverage != null) {
      final last = Offset(cx(DailyChartModel.slots - 0.5), y(lastAverage));
      pc.rect(
        chartCorner(last.dx) - 1,
        chartCorner(last.dy) - 1,
        2,
        2,
        ChartColors.average,
      );
    }
    pc.flush();
    if (lastAverage != null) {
      final last = Offset(cx(DailyChartModel.slots - 0.5), y(lastAverage));
      final text = ChartLabel(model.lastLabel, _markStyle, textScaler);
      final r = placeChartLabel(
        text.size,
        last,
        Rect.fromLTRB(plot.left, 0, size.width, plot.bottom),
        marks,
      );
      if (r != null) {
        text.paint(canvas, r.topLeft);
        marks.add(r);
      }
    }
    sink?.addAll(pc.recorded);
    return ChartLabelRects(yAxis: yRects, xAxis: xRects, marks: marks);
  }

  @override
  bool shouldRepaint(DailyChartPainter old) =>
      old.model != model ||
      old.inspect != inspect ||
      old.textScaler != textScaler;
}
