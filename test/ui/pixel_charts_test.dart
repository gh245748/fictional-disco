import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mesk/domain/day.dart';
import 'package:mesk/features/skills/activity_heatmap.dart';
import 'package:mesk/features/skills/progress/progress_card.dart';
import 'package:mesk/features/skills/progress/progress_painters.dart';
import 'package:mesk/ui/theme.dart';
import 'package:mesk/ui/widgets/progress_ring.dart';

const _today = LocalDay(2026, 12, 10);

CumulativeChartModel _model({bool fan = false, bool plan = false}) {
  final history = [for (var i = 0; i <= 40; i++) i * 1800];
  return CumulativeChartModel(
    start: _today.addDays(-40),
    firstIndex: 0,
    spanDays: 100,
    todayX: 40,
    history: history,
    yMax: 200 * 3600,
    yTicks: const [(0, '0'), (360000, '100'), (720000, '200')],
    xTicks: const [],
    todayText: 'bugün',
    target: 200 * 3600,
    planX0: plan ? 0 : null,
    deadlineX: plan ? 90 : null,
    projX: 95,
    projLabel: '14 Mar',
    hasFan: fan,
    fastX: fan ? 80 : null,
    slowX: fan ? 99 : null,
  );
}

void main() {
  legendAndRingTests();
  const size = Size(318, 195);

  test('progress chart draws on the cell grid', () {
    final p = CumulativeChartPainter(
      model: _model(plan: true, fan: true),
      textScaler: TextScaler.noScaling,
    );
    final cells = p.debugCells(size);
    expect(cells, isNotEmpty);
    final colors = cells.map((c) => c.color).toSet();
    expect(
      colors,
      containsAll([MeskColors.xp, MeskColors.info, MeskColors.text]),
    );
    for (final c in cells) {
      expect(c.x * 3, lessThanOrEqualTo(size.width));
      expect(c.y * 3, lessThanOrEqualTo(size.height));
    }
  });

  test('daily chart draws on the cell grid', () {
    final p = DailyChartPainter(
      model: DailyChartModel(
        firstIndex: 0,
        firstSlot: 0,
        minutes: [for (var i = 0; i < 30; i++) i * 5.0],
        average: [for (var i = 0; i < 30; i++) 20.0],
        xTicks: const [],
        lastLabel: '20 dk',
      ),
      textScaler: TextScaler.noScaling,
    );
    final cells = p.debugCells(const Size(318, 125));
    expect(cells, isNotEmpty);
    expect(cells.map((c) => c.color), contains(MeskColors.xp));
    expect(cells.map((c) => c.color), contains(MeskColors.accent));
  });

  test('fan is dithered', () {
    // No plan, so every info cell belongs to the fan.
    final p = CumulativeChartPainter(
      model: _model(fan: true),
      textScaler: TextScaler.noScaling,
    );
    final fan = p
        .debugCells(size)
        .where((c) => c.color == MeskColors.info)
        .toList();
    expect(fan.length, greaterThan(20));
    for (final c in fan) {
      expect((c.x + c.y).isEven, isTrue, reason: '${c.x},${c.y}');
    }
  });

  testWidgets('progress ring is square blocks', (t) async {
    await t.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: ProgressRing(value: 0.5, size: 64, color: MeskColors.xp),
      ),
    );
    final painter =
        t.widget<CustomPaint>(find.byType(CustomPaint).first).painter!
            as RingPainter;
    expect(painter.debugBlocks, greaterThan(8));
    expect(painter.debugFilled, painter.debugBlocks ~/ 2);
  });

  testWidgets('heatmap cells are square', (t) async {
    await t.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: const MediaQueryData(),
          child: Localizations(
            locale: const Locale('tr'),
            delegates: const [
              DefaultWidgetsLocalizations.delegate,
              DefaultMaterialLocalizations.delegate,
            ],
            child: ActivityHeatmap(
              trackedByDay: {_today: 3600, _today.addDays(-1): 600},
              today: _today,
            ),
          ),
        ),
      ),
    );
    final boxes = t
        .widgetList<Container>(find.byType(Container))
        .map((c) => c.decoration)
        .whereType<BoxDecoration>()
        .toList();
    expect(boxes, isNotEmpty);
    for (final b in boxes) {
      expect(b.borderRadius, isNull);
    }
    // Rendered: each cell is a square, and cells sit 2 px apart.
    final cells = find.byWidgetPredicate(
      (w) => w is Container && w.decoration is BoxDecoration,
    );
    final first = cells.at(0);
    final second = cells.at(1);
    final size = t.getSize(first);
    expect(size.width, size.height);
    expect(size.width, ActivityHeatmap.cell);
    final a = t.getRect(first);
    final b = t.getRect(second);
    expect(b.top - a.bottom, 2);
    expect(b.left, a.left);
    expect(ActivityHeatmap.gap, 2);
  });
}

void legendAndRingTests() {
  test('legend swatches use the colour of their chart series', () {
    final expected = {
      LegendMark.line: ChartColors.line,
      LegendMark.dotted: ChartColors.plan,
      LegendMark.projection: ChartColors.projection,
      LegendMark.fill: ChartColors.fan,
      LegendMark.average: ChartColors.average,
    };
    for (final e in expected.entries) {
      final cells = LegendMarkPainter(e.key).debugCells;
      expect(cells, isNotEmpty, reason: '${e.key}');
      expect(cells.map((c) => c.color).toSet(), {e.value}, reason: '${e.key}');
    }
    // The projection swatch is dotted like the chart's projection line:
    // every other cell of one row, never two cells in a row.
    final dots = const LegendMarkPainter(LegendMark.projection).debugCells;
    expect(dots.map((c) => c.y).toSet().length, 1);
    final xs = dots.map((c) => c.x).toList()..sort();
    expect(xs, [0, 2, 4, 6]);
    // The fan swatch is dithered like the fan.
    for (final c in const LegendMarkPainter(LegendMark.fill).debugCells) {
      expect((c.x + c.y).isEven, isTrue);
    }
  });

  test('painters draw each series in its ChartColors colour', () {
    const size = Size(318, 195);
    final colors = CumulativeChartPainter(
      model: _model(plan: true, fan: true),
      textScaler: TextScaler.noScaling,
    ).debugCells(size).map((c) => c.color).toSet();
    expect(
      colors,
      // line/projection and plan/fan share a token each.
      containsAll([ChartColors.line, ChartColors.plan, ChartColors.target]),
    );
    final daily = DailyChartPainter(
      model: DailyChartModel(
        firstIndex: 0,
        firstSlot: 0,
        minutes: [for (var i = 0; i < 30; i++) 30.0],
        average: [for (var i = 0; i < 30; i++) 30.0],
        xTicks: const [],
        lastLabel: '30 dk',
      ),
      textScaler: TextScaler.noScaling,
    ).debugCells(const Size(318, 125)).map((c) => c.color).toSet();
    expect(daily, containsAll([ChartColors.bar, ChartColors.average]));
  });

  test('rings of 120 px and more are 2 cells thick, smaller ones 1', () {
    int blocks(double size) => RingPainter(
      value: 0.5,
      color: MeskColors.xp,
      trackColor: MeskColors.track,
      strokeWidth: 3,
      size: size,
    ).debugBlocks;
    // Thickness shows in the block count: ring area ~ 2 pi r t / cell^2.
    final thin = blocks(119);
    final thick = blocks(120);
    expect(thick, greaterThan(thin * 1.5));
  });
}
