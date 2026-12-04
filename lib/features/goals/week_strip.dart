import 'package:material_ui/material_ui.dart';

import '../../domain/format.dart';
import '../../domain/goal_plan.dart';
import '../../ui/theme.dart';

const _weekdayNames = ['Pzt', 'Sal', 'Çar', 'Per', 'Cum', 'Cmt', 'Paz'];

/// Seven day columns: a ghost bar for the planned time, a gold fill for the
/// time done, the weekday name below. Today is outlined; days that are not
/// plan days show a dot.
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
    final name = _weekdayNames[day.day.weekday - 1];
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
        padding: const EdgeInsets.symmetric(vertical: 6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: day.isToday ? MeskColors.accent : const Color(0x00000000),
          ),
        ),
        child: Column(
          spacing: 6,
          children: [
            SizedBox(
              height: height,
              width: 14,
              child: Stack(
                alignment: Alignment.bottomCenter,
                children: [
                  if (day.isPlanDay && planned > 0)
                    Container(
                      height: height * planned / scale,
                      decoration: BoxDecoration(
                        color: MeskColors.track,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  if (done > 0)
                    Container(
                      height: (height * done / scale).clamp(3, height),
                      decoration: BoxDecoration(
                        color: MeskColors.accent,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    )
                  else if (!day.isPlanDay)
                    Container(
                      width: 4,
                      height: 4,
                      decoration: const BoxDecoration(
                        color: MeskColors.faint,
                        shape: BoxShape.circle,
                      ),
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
          ],
        ),
      ),
    );
  }
}
