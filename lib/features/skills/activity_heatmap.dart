import 'package:material_ui/material_ui.dart';

import '../../domain/day.dart';
import '../../domain/format.dart';
import '../../domain/heatmap.dart';
import '../../ui/theme.dart';

const List<String> _monthLabels = [
  'Oca', 'Şub', 'Mar', 'Nis', 'May', 'Haz',
  'Tem', 'Ağu', 'Eyl', 'Eki', 'Kas', 'Ara', //
];

/// Rows that carry a weekday label: Monday, Wednesday, Friday.
const _labelledRows = {0, 2, 4};

Color _heatColor(int level) => switch (level) {
  1 => MeskColors.heat1,
  2 => MeskColors.heat2,
  3 => MeskColors.heat3,
  4 => MeskColors.heat4,
  _ => MeskColors.track,
};

/// Weeks × 7 days of tracked time, five gold tones, today outlined; tapping
/// a day shows its date and duration in a SnackBar. Build the data with
/// `trackedByDay`.
class ActivityHeatmap extends StatelessWidget {
  const ActivityHeatmap({
    super.key,
    required this.trackedByDay,
    required this.today,
    this.weeks = 16,
  });

  final Map<LocalDay, int> trackedByDay;
  final LocalDay today;
  final int weeks;

  static const double cell = 14;
  static const double gap = 3;
  static const double _labelWidth = 30;
  static const double _monthHeight = 16;

  void _show(BuildContext context, LocalDay day) {
    final seconds = trackedByDay[day] ?? 0;
    final text =
        '${formatDayMonth(day.toDateTime())} · '
        '${seconds > 0 ? formatDuration(seconds) : 'çalışma yok'}';
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  /// Month labels by column: the column holding the 1st of a month; the
  /// first column only when no label follows within three columns.
  Map<int, String> _months(LocalDay first) {
    final out = <int, String>{};
    for (var c = 1; c < weeks; c++) {
      for (var d = 0; d < 7; d++) {
        final day = first.addDays(7 * c + d);
        if (day.day == 1) out[c] = _monthLabels[day.month - 1];
      }
    }
    if (!out.keys.any((c) => c < 3)) out[0] = _monthLabels[first.month - 1];
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final first = today.weekStart.addDays(-7 * (weeks - 1));
    final levels = heatLevels(trackedByDay, today, weeks: weeks);
    final months = _months(first);
    const pitch = cell + gap;
    // Tiny labels keep their size; they would clip at large text scales.
    final label = MeskType.caption.copyWith(fontSize: 10, height: 1);
    return MediaQuery.withNoTextScaling(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: _monthHeight,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                for (final e in months.entries)
                  Positioned(
                    left: _labelWidth + e.key * pitch,
                    top: 0,
                    child: Text(e.value, style: label, softWrap: false),
                  ),
              ],
            ),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: _labelWidth,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var r = 0; r < 7; r++)
                      SizedBox(
                        height: pitch,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            _labelledRows.contains(r)
                                ? weekdayShortNames[r]
                                : '',
                            style: label,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              for (var c = 0; c < weeks; c++)
                Column(
                  children: [
                    for (var r = 0; r < 7; r++)
                      _cell(context, first.addDays(7 * c + r), levels[c][r]),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _cell(BuildContext context, LocalDay day, int level) {
    const size = cell + gap;
    if (level < 0) return const SizedBox(width: size, height: size);
    final seconds = trackedByDay[day] ?? 0;
    final isToday = day == today;
    return Semantics(
      button: true,
      label:
          '${formatDayMonth(day.toDateTime())}, '
          '${seconds > 0 ? formatDuration(seconds) : 'çalışma yok'}',
      excludeSemantics: true,
      onTap: () => _show(context, day),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _show(context, day),
        child: SizedBox(
          width: size,
          height: size,
          child: Center(
            child: Container(
              width: cell,
              height: cell,
              decoration: BoxDecoration(
                color: _heatColor(level),
                borderRadius: BorderRadius.circular(3),
                border: isToday
                    ? Border.all(color: MeskColors.text, width: 1.5)
                    : null,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
