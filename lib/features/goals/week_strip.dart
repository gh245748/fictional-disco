import 'package:material_ui/material_ui.dart';

import '../../domain/format.dart';
import '../../domain/goal_plan.dart';
import '../../ui/pixel/pixel_border.dart';
import '../../ui/pixel/pixel_canvas.dart';
import '../../ui/theme.dart';

/// Seven day columns: a dithered ghost bar for the planned time, a gold fill
/// for the time done, the weekday name below. Today is outlined; days that
/// are not plan days show a dot.
class WeekStrip extends StatelessWidget {
  const WeekStrip({super.key, required this.days, this.height = 40});

  final List<PlanDay> days;
  final double height;

  /// Done time is drawn up to this share above the plan.
  static const double _overshoot = 1.2;

  @override
  Widget build(BuildContext context) {
    // One scale for all columns, so bars compare across days.
    var scale = 1.0;
    for (final d in days) {
      final planned = d.plannedSeconds * _overshoot;
      final done = d.plannedSeconds > 0
          ? d.doneSeconds.clamp(0, planned).toDouble()
          : d.doneSeconds.toDouble();
      if (planned > scale) scale = planned;
      if (done > scale) scale = done;
    }
    return Row(
      spacing: 4,
      children: [
        for (final d in days)
          Expanded(
            child: _Column(day: d, height: height, scale: scale),
          ),
      ],
    );
  }
}

class _Column extends StatelessWidget {
  const _Column({required this.day, required this.height, required this.scale});

  final PlanDay day;
  final double height;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final planned = day.plannedSeconds.toDouble();
    final done = day.plannedSeconds > 0
        ? day.doneSeconds.clamp(0, planned * WeekStrip._overshoot).toDouble()
        : day.doneSeconds.toDouble();
    final missed =
        day.isPlanDay &&
        planned > 0 &&
        !day.isFuture &&
        !day.isToday &&
        done == 0;
    final name = weekdayShortNames[day.day.weekday - 1];
    final label = StringBuffer(name)
      ..write(', yapılan ${formatDuration(day.doneSeconds)}');
    if (day.isPlanDay) {
      label.write(', plan ${formatDuration(day.plannedSeconds)}');
    } else {
      label.write(', plan dışı');
    }
    return Semantics(
      label: label.toString(),
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 4),
        decoration: ShapeDecoration(
          shape: PixelBorder(
            color: day.isToday ? MeskColors.accent : Colors.transparent,
            thickness: 2,
          ),
        ),
        child: Column(
          spacing: 4,
          children: [
            SizedBox(
              height: height,
              width: 14,
              child: Stack(
                alignment: Alignment.bottomCenter,
                children: [
                  // Future plan days show the full ghost; past plan days
                  // without work only a thin base line (no blame).
                  if (day.isPlanDay && planned > 0 && (!missed))
                    SizedBox(
                      height: height * planned / scale,
                      width: double.infinity,
                      child: const CustomPaint(painter: _GhostPainter()),
                    )
                  else if (missed)
                    const SizedBox(
                      height: 2,
                      width: double.infinity,
                      child: ColoredBox(color: MeskColors.faint),
                    ),
                  if (done > 0)
                    SizedBox(
                      height: (height * done / scale).clamp(3, height),
                      width: double.infinity,
                      child: const ColoredBox(color: MeskColors.accent),
                    )
                  else if (!day.isPlanDay)
                    const SizedBox.square(
                      dimension: 4,
                      child: ColoredBox(color: MeskColors.faint),
                    ),
                ],
              ),
            ),
            Text(
              name,
              style: MeskType.caption.copyWith(
                color: day.isToday ? MeskColors.text : MeskColors.muted,
              ),
              maxLines: 1,
            ),
            if (day.isToday)
              // At large text scales it shrinks to fit the day's column.
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  formatDuration(day.doneSeconds),
                  style: MeskType.label.copyWith(color: MeskColors.accent),
                  maxLines: 1,
                  softWrap: false,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The planned-time ghost: a 50 % dither of [MeskColors.frameMuted] on 2 px
/// cells, lighter than the card ground without competing with the gold.
class _GhostPainter extends CustomPainter {
  const _GhostPainter();

  static const double _cell = 2;

  @override
  void paint(Canvas canvas, Size size) {
    PixelCanvas(canvas, cell: _cell)
      ..rect(
        0,
        0,
        (size.width / _cell).floor(),
        (size.height / _cell).floor(),
        MeskColors.frameMuted,
        dither: true,
      )
      ..flush();
  }

  @override
  bool shouldRepaint(_GhostPainter oldDelegate) => false;
}
