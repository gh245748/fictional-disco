import 'dart:async';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../../domain/day.dart';
import '../../../domain/goal_plan.dart';
import '../../../domain/progress_chart.dart';
import '../../../ui/pixel/pixel_canvas.dart';
import '../../../ui/theme.dart';
import '../../../ui/widgets/buttons.dart';
import '../../../ui/widgets/mesk_card.dart';
import 'progress_copy.dart';
import 'progress_painters.dart';

/// Where the progress chart's time axis starts.
enum ChartRange { days30, months3, all }

extension ChartRangeLabel on ChartRange {
  String get label => switch (this) {
    ChartRange.days30 => '30 gün',
    ChartRange.months3 => '3 ay',
    ChartRange.all => 'Tümü',
  };
}

/// The first day the chart shows for [r]: the first entry day for Tümü,
/// otherwise today − 29 or − 89 days, never before the first entry day.
LocalDay chartStart(ProgressChartData d, ChartRange r) {
  final back = switch (r) {
    ChartRange.days30 => 29,
    ChartRange.months3 => 89,
    ChartRange.all => null,
  };
  if (back == null) return d.firstDay;
  final start = d.today.addDays(-back);
  return start.compareTo(d.firstDay) < 0 ? d.firstDay : start;
}

final TextStyle _small = MeskType.caption.copyWith(fontSize: 13);

/// The skill's progress toward its goal or next certificate (spec §1):
/// header, range chips, the cumulative chart and its legend, and for a late
/// goal the daily minutes that still make it with the extend action.
class ProgressCard extends StatelessWidget {
  const ProgressCard({
    super.key,
    required this.data,
    required this.range,
    required this.onRange,
    this.plan,
    this.onExtendDeadline,
  });

  final ProgressChartData data;
  final ChartRange range;
  final ValueChanged<ChartRange> onRange;

  /// The goal's weekly plan, the source of the late line's figure; no late
  /// line without it.
  final GoalWeekPlan? plan;

  /// "Tarihi uzat" under a late arrival; no button when null (also when the
  /// goal card on the page already offers it).
  final VoidCallback? onExtendDeadline;

  @override
  Widget build(BuildContext context) {
    final model = CumulativeChartModel.of(data, chartStart(data, range));
    final big = chartBigLine(data);
    final late = chartLateLine(data, plan);
    final extend = (data.daysEarly ?? 0) < 0 ? onExtendDeadline : null;
    return MeskCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(chartLabel(data), style: _small),
          if (big != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: _BigLine(data: data, text: big),
            ),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(chartSubLine(data), style: _small),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 6),
            child: Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final r in ChartRange.values)
                  ChoiceChip(
                    label: Text(r.label),
                    selected: r == range,
                    side: r == range ? meskSelectedChipSide : null,
                    onSelected: (_) => onRange(r),
                  ),
              ],
            ),
          ),
          KeyedSubtree(
            key: ValueKey(range),
            child: InspectableChart(
              key: const ValueKey('progress-chart'),
              aspectRatio: 312 / 190,
              semanticsLabel: 'Biriken saatler, tahmin ve varış aralığı',
              painter: (inspect, scaler) => CumulativeChartPainter(
                model: model,
                textScaler: scaler,
                inspect: inspect,
              ),
              labelFor: (i) => inspectLabel(data, model.firstIndex + i),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: _Legend([
              (LegendMark.line, 'Biriken'),
              if (model.hasPlan) (LegendMark.dotted, 'Plan'),
              if (model.projX != null) (LegendMark.dashed, 'Tahmin'),
              if (model.hasFan) (LegendMark.fill, 'Aralık'),
            ]),
          ),
          if (late != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(late, style: MeskType.body14),
            ),
          if (extend != null)
            Align(
              alignment: Alignment.centerLeft,
              child: MeskTextButton('Tarihi uzat', onPressed: extend),
            ),
        ],
      ),
    );
  }
}

/// The arrival in the display serif, the gap in gilt when early or on time
/// and in the muted tone when late.
class _BigLine extends StatelessWidget {
  const _BigLine({required this.data, required this.text});

  final ProgressChartData data;
  final String text;

  @override
  Widget build(BuildContext context) {
    final style = MeskType.sectionTitle.copyWith(fontSize: 30);
    final gap = chartGap(data);
    if (gap == null) return Text(text, style: style);
    final early = data.daysEarly ?? 0;
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: text.substring(0, text.length - gap.length)),
          TextSpan(
            text: gap,
            style: TextStyle(
              color: early < 0 ? MeskColors.muted : MeskColors.accent,
            ),
          ),
        ],
      ),
      style: style,
    );
  }
}

/// The last 30 days (spec §2): tracked minutes a day and the 7-day average.
class DailyCard extends StatelessWidget {
  const DailyCard({super.key, required this.data});

  final ProgressChartData data;

  @override
  Widget build(BuildContext context) {
    final model = DailyChartModel.of(data);
    return MeskCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Günlük çalışma · son 30 gün', style: _small),
          const SizedBox(height: 8),
          InspectableChart(
            key: const ValueKey('daily-chart'),
            aspectRatio: 312 / 120,
            semanticsLabel: 'Günlük dakikalar ve 7 günlük ortalama',
            painter: (inspect, scaler) => DailyChartPainter(
              model: model,
              textScaler: scaler,
              inspect: inspect,
            ),
            labelFor: (slot) => inspectLabel(data, model.firstIndex + slot),
          ),
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: _Legend([(LegendMark.average, '7 günlük ortalama')]),
          ),
        ],
      ),
    );
  }
}

/// A chart sized by its own aspect that can be tapped or dragged: the
/// nearest day up to today gets a thin marker and a label above the plot,
/// cleared 1.5 s after the finger lifts.
class InspectableChart extends StatefulWidget {
  const InspectableChart({
    super.key,
    required this.aspectRatio,
    required this.painter,
    required this.labelFor,
    required this.semanticsLabel,
  });

  final double aspectRatio;
  final InspectableChartPainter Function(int? inspect, TextScaler scaler)
  painter;
  final String Function(int index) labelFor;
  final String semanticsLabel;

  /// How long the label stays after the finger lifts.
  static const Duration linger = Duration(milliseconds: 1500);

  @override
  State<InspectableChart> createState() => _InspectableChartState();
}

class _InspectableChartState extends State<InspectableChart> {
  int? _index;
  Timer? _clear;

  @override
  void dispose() {
    _clear?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final size = Size(width, width / widget.aspectRatio);
        final painter = widget.painter(_index, scaler);

        void pick(Offset at) {
          _clear?.cancel();
          final i = painter.indexAt(at.dx, size);
          if (i != _index) setState(() => _index = i);
        }

        void release() {
          _clear?.cancel();
          _clear = Timer(InspectableChart.linger, () {
            if (mounted) setState(() => _index = null);
          });
        }

        final index = _index;
        return Semantics(
          image: true,
          label: widget.semanticsLabel,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) => pick(d.localPosition),
            onTapUp: (_) => release(),
            onTapCancel: release,
            onHorizontalDragStart: (d) => pick(d.localPosition),
            onHorizontalDragUpdate: (d) => pick(d.localPosition),
            onHorizontalDragEnd: (_) => release(),
            onHorizontalDragCancel: release,
            child: SizedBox.fromSize(
              size: size,
              child: Stack(
                children: [
                  Positioned.fill(child: CustomPaint(painter: painter)),
                  if (index != null)
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: Align(
                        alignment: Alignment(
                          (painter.xOf(index, size) / width * 2 - 1).clamp(
                            -1.0,
                            1.0,
                          ),
                          -1,
                        ),
                        child: _InspectLabel(widget.labelFor(index)),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _InspectLabel extends StatelessWidget {
  const _InspectLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: MeskColors.bg,
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: MeskColors.surfaceBorder),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      child: Text(
        text,
        style: MeskType.caption.copyWith(
          color: MeskColors.text,
          fontWeight: FontWeight.w500,
        ),
      ),
    ),
  );
}

/// How a legend entry is marked.
enum LegendMark { line, dotted, dashed, fill, average }

/// The chart colour a [mark] stands for.
Color legendMarkColor(LegendMark mark) => switch (mark) {
  LegendMark.line => ChartColors.line,
  LegendMark.dotted => ChartColors.plan,
  LegendMark.dashed => ChartColors.projection,
  LegendMark.fill => ChartColors.fan,
  LegendMark.average => ChartColors.average,
};

class _Legend extends StatelessWidget {
  const _Legend(this.entries);

  final List<(LegendMark, String)> entries;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 14,
    runSpacing: 4,
    children: [
      for (final (mark, label) in entries)
        Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 6,
          children: [
            CustomPaint(
              size: const Size(14, 10),
              painter: LegendMarkPainter(mark),
            ),
            Text(label, style: _small),
          ],
        ),
    ],
  );
}

/// A 7 x 5 cell swatch drawn like the chart mark it names.
@visibleForTesting
class LegendMarkPainter extends CustomPainter {
  const LegendMarkPainter(this.mark);

  final LegendMark mark;

  static const double _cell = 2;
  static const int _w = 7;
  static const int _h = 5;

  /// The swatch's cells.
  List<PixelCell> get debugCells {
    final pc = PixelCanvas(
      Canvas(ui.PictureRecorder()),
      cell: _cell,
      record: true,
    );
    _draw(pc);
    return pc.recorded;
  }

  void _draw(PixelCanvas pc) {
    final c = legendMarkColor(mark);
    switch (mark) {
      case LegendMark.line || LegendMark.average:
        pc.rect(0, 2, _w, 1, c);
      case LegendMark.dotted:
        pc.dotted(0, 2, _w - 1, 2, c);
      case LegendMark.dashed:
        pc.rect(0, 2, 3, 1, c);
        pc.rect(5, 2, 2, 1, c);
      case LegendMark.fill:
        pc.rect(0, 0, _w, _h, c, dither: true);
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final pc = PixelCanvas(canvas, cell: _cell);
    _draw(pc);
    pc.flush();
  }

  @override
  bool shouldRepaint(LegendMarkPainter old) => old.mark != mark;
}
