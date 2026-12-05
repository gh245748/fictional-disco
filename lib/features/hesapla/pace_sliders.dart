import 'package:material_ui/material_ui.dart';

import '../../domain/format.dart';
import '../../domain/projection.dart';
import '../../ui/theme.dart';

/// Minutes a day (5–240, in steps of 5) and days a week (1–7), with the
/// weekly total under them.
class PaceSliders extends StatelessWidget {
  const PaceSliders({super.key, required this.pace, required this.onChanged});

  static const minutesKey = ValueKey('pace-minutes');
  static const daysKey = ValueKey('pace-days');

  final Pace pace;
  final ValueChanged<Pace> onChanged;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _PaceSlider(
        key: minutesKey,
        label: 'Günde',
        value: '${pace.minutesPerDay} dk',
        semanticsValue: '${pace.minutesPerDay} dakika',
        current: pace.minutesPerDay.toDouble(),
        min: 5,
        max: 240,
        divisions: 47,
        onChanged: (v) => onChanged(
          Pace(minutesPerDay: v.round(), daysPerWeek: pace.daysPerWeek),
        ),
      ),
      const SizedBox(height: 4),
      _PaceSlider(
        key: daysKey,
        label: 'Haftada',
        value: '${pace.daysPerWeek} gün',
        semanticsValue: '${pace.daysPerWeek} gün',
        current: pace.daysPerWeek.toDouble(),
        min: 1,
        max: 7,
        divisions: 6,
        onChanged: (v) => onChanged(
          Pace(minutesPerDay: pace.minutesPerDay, daysPerWeek: v.round()),
        ),
      ),
      const SizedBox(height: 4),
      Text(
        'Haftalık ${formatDuration(pace.weeklySeconds)}',
        style: MeskType.caption,
      ),
    ],
  );
}

class _PaceSlider extends StatelessWidget {
  const _PaceSlider({
    super.key,
    required this.label,
    required this.value,
    required this.semanticsValue,
    required this.current,
    required this.min,
    required this.max,
    required this.divisions,
    required this.onChanged,
  });

  final String label;
  final String value;
  final String semanticsValue;
  final double current;
  final double min;
  final double max;
  final int divisions;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Expanded(child: MeskLabel(label)),
          Text(
            value,
            style: MeskType.levelNumber.copyWith(color: MeskColors.accent),
          ),
        ],
      ),
      SliderTheme(
        data: meskSliderTheme,
        child: Slider(
          value: current.clamp(min, max),
          min: min,
          max: max,
          divisions: divisions,
          semanticFormatterCallback: (_) => semanticsValue,
          onChanged: onChanged,
        ),
      ),
    ],
  );
}
