import 'package:material_ui/material_ui.dart';

import '../pixel/pixel_border.dart';
import '../theme.dart';

/// The mode tabs of Hesapla and Sınav: a framed row of segments, the chosen
/// one raised and outlined in the accent colour.
class MeskModeSwitch<T> extends StatelessWidget {
  const MeskModeSwitch({
    super.key,
    required this.values,
    required this.selected,
    required this.titleOf,
    required this.onChanged,
  });

  final List<T> values;
  final T selected;
  final String Function(T) titleOf;
  final ValueChanged<T> onChanged;

  Widget _segment(T m) {
    final on = m == selected;
    return Expanded(
      child: Semantics(
        button: true,
        selected: on,
        child: InkWell(
          onTap: () => onChanged(m),
          child: Container(
            constraints: const BoxConstraints(minHeight: 44),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 3),
            decoration: ShapeDecoration(
              color: on ? MeskColors.surfaceRaised : null,
              shape: PixelBorder(
                color: on ? MeskColors.accent : Colors.transparent,
              ),
            ),
            child: Text(
              titleOf(m),
              maxLines: 2,
              textAlign: TextAlign.center,
              style: MeskType.caption.copyWith(
                height: 1.05,
                color: on ? MeskColors.accent : MeskColors.muted,
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const ShapeDecoration(
      color: MeskColors.surface,
      shape: PixelBorder(color: MeskColors.frameMuted),
    ),
    child: Padding(
      padding: const EdgeInsets.all(5),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 2,
          children: [for (final m in values) _segment(m)],
        ),
      ),
    ),
  );
}
