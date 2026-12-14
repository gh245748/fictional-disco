import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../domain/day.dart';
import '../../domain/exam/exam_models.dart';
import '../../domain/exam/exam_stats.dart';
import '../../domain/exam/exam_template.dart';
import '../../ui/pixel/pixel_canvas.dart';
import '../../ui/theme.dart';
import '../skills/progress/progress_painters.dart';

/// What the net chart draws, in days from the first exam and nets.
class NetChartData {
  const NetChartData({
    required this.points,
    required this.maxNet,
    required this.spanDays,
    required this.xTicks,
    this.target,
    this.fan,
  });

  /// The denemes of one type in day order, as (days from the first, net).
  /// Two on the same day share an x.
  factory NetChartData.of({
    required List<MockExam> exams,
    required ExamTestType type,
    required int maxNet,
    required LocalDay? examDate,
    required double? target,
    required NetProjection? projection,
    required String Function(LocalDay) labelOf,
  }) {
    final of =
        [
          for (final e in exams)
            if (e.type == type) e,
        ]..sort((a, b) {
          final c = a.day.compareTo(b.day);
          return c != 0 ? c : a.createdAt.compareTo(b.createdAt);
        });
    final first = of.first.day;
    final lastX = first.daysUntil(of.last.day);
    final fanX = projection != null && examDate != null
        ? first.daysUntil(examDate)
        : null;
    final span = math.max(math.max(lastX, fanX ?? 0), 1);
    final ticks = <(int, String)>[(0, labelOf(first))];
    if (lastX > 0) ticks.add((lastX, labelOf(of.last.day)));
    if (fanX != null && fanX > lastX) ticks.add((fanX, labelOf(examDate!)));
    return NetChartData(
      points: [for (final e in of) (first.daysUntil(e.day), e.net)],
      maxNet: maxNet,
      spanDays: span,
      xTicks: ticks,
      target: target,
      fan: fanX == null || fanX <= lastX
          ? null
          : (day: fanX, low: projection!.low, high: projection.high),
    );
  }

  final List<(int, double)> points;
  final int maxNet;
  final int spanDays;
  final List<(int, String)> xTicks;
  final double? target;

  /// The projection at the exam date, drawn as a wedge from the last point.
  final ({int day, double low, double high})? fan;
}

/// The deneme net chart: the net line with 2x2 markers on a 0..maxNet axis,
/// the target as a dotted line and the projection fan to the exam date.
class NetChartPainter extends CustomPainter {
  const NetChartPainter({required this.data, required this.textScaler});

  final NetChartData data;
  final TextScaler textScaler;

  static const double _top = 8;
  static const double _right = 8;

  ({Rect plot, ChartAxes axes}) _frame(Size size) {
    final yTicks = [0.0, data.maxNet / 2, data.maxNet.toDouble()];
    final y = [
      for (final v in yTicks)
        ChartLabel('${v.round()}', chartAxisStyle, textScaler),
    ];
    final x = [
      for (final (_, l) in data.xTicks)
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
        yLabels: [for (var i = 0; i < y.length; i++) (y[i], yTicks[i])],
        xLabels: [
          for (var i = 0; i < x.length; i++)
            (x[i], data.xTicks[i].$1.toDouble()),
        ],
      ),
    );
  }

  @override
  void paint(Canvas canvas, Size size) => _paint(canvas, size);

  /// The cells the chart paints at [size], in paint order.
  @visibleForTesting
  List<PixelCell> debugCells(Size size) =>
      dryChartCells((c, sink) => _paint(c, size, sink));

  void _paint(Canvas canvas, Size size, [List<PixelCell>? sink]) {
    final (:plot, :axes) = _frame(size);
    final d = data;
    // Never 0: a 0 or negative axis would paint NaN.
    final top = math.max(d.maxNet, 1);
    final span = math.max(d.spanDays, 1);
    double x(num day) => plot.left + day / span * plot.width;
    double y(num net) => plot.bottom - net.clamp(0, top) / top * plot.height;
    int cx(num day) => chartCellOf(x(day));
    int cy(num net) => chartCellOf(y(net));
    final pc = PixelCanvas(canvas, cell: chartCell, record: sink != null);
    axes.paint(canvas, pc, plot, size, (v) => y(v), (v) => x(v));

    canvas.save();
    canvas.clipRect(Rect.fromLTRB(plot.left, 0, plot.right, plot.bottom + 1));

    final fan = d.fan;
    if (fan != null) {
      final (day0, net0) = d.points.last;
      pc.fillPolygon(
        [
          math.Point(chartCorner(x(day0)), chartCorner(y(net0))),
          math.Point(chartCorner(x(fan.day)), chartCorner(y(fan.high))),
          math.Point(chartCorner(x(fan.day)), chartCorner(y(fan.low))),
        ],
        ChartColors.fan,
        dither: true,
      );
    }

    final target = d.target;
    if (target != null) {
      pc.dotted(
        chartCellOf(plot.left),
        cy(target),
        chartCellOf(plot.right),
        cy(target),
        ChartColors.target,
      );
    }

    for (var i = 1; i < d.points.length; i++) {
      final (d0, n0) = d.points[i - 1];
      final (d1, n1) = d.points[i];
      pc.line(cx(d0), cy(n0), cx(d1), cy(n1), MeskColors.xp);
    }
    for (final (day, net) in d.points) {
      pc.rect(
        chartCorner(x(day)) - 1,
        chartCorner(y(net)) - 1,
        2,
        2,
        MeskColors.xp,
      );
    }
    pc.flush();
    canvas.restore();
    sink?.addAll(pc.recorded);
  }

  @override
  bool shouldRepaint(NetChartPainter old) =>
      old.data != data || old.textScaler != textScaler;
}
