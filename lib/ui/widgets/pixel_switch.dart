import 'package:material_ui/material_ui.dart';

import '../pixel/pixel_border.dart';
import '../theme.dart';

/// A square on/off switch: a pixel-framed track with a square block thumb.
/// On is an accent track with a black thumb on the right; off a dark track
/// with a grey thumb on the left. It flips at once, without a slide, and
/// keeps a 52 x 44 px touch target.
class PixelSwitch extends StatelessWidget {
  const PixelSwitch({super.key, required this.value, required this.onChanged});

  static const Key trackKey = ValueKey('pixel-switch-track');
  static const Key thumbKey = ValueKey('pixel-switch-thumb');

  final bool value;

  /// Null disables the switch.
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final enabled = onChanged != null;
    final Color ground;
    final Color frame;
    final Color thumb;
    if (!enabled) {
      ground = MeskColors.bg;
      frame = MeskColors.frameMuted;
      thumb = value ? MeskColors.muted : MeskColors.frameMuted;
    } else if (value) {
      ground = MeskColors.accent;
      frame = MeskColors.frame;
      thumb = MeskColors.onAccent;
    } else {
      ground = MeskColors.track;
      frame = MeskColors.frameMuted;
      thumb = MeskColors.muted;
    }
    return Semantics(
      toggled: value,
      enabled: enabled,
      child: InkWell(
        onTap: enabled ? () => onChanged!(!value) : null,
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
        child: SizedBox(
          width: 52,
          height: 44,
          child: Center(
            child: Container(
              key: trackKey,
              width: 52,
              height: 28,
              padding: const EdgeInsets.all(3),
              alignment: value ? Alignment.centerRight : Alignment.centerLeft,
              decoration: ShapeDecoration(
                color: ground,
                shape: PixelBorder(color: frame),
              ),
              child: SizedBox.square(
                dimension: 16,
                child: ColoredBox(key: thumbKey, color: thumb),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A row with a title (and an optional subtitle) and a [PixelSwitch] at the
/// end; tapping anywhere on it flips the switch. At least 56 px tall.
class PixelSwitchTile extends StatelessWidget {
  const PixelSwitchTile({
    super.key,
    required this.value,
    required this.onChanged,
    required this.title,
    this.subtitle,
  });

  final bool value;

  /// Null disables the row.
  final ValueChanged<bool>? onChanged;
  final Widget title;
  final Widget? subtitle;

  @override
  Widget build(BuildContext context) {
    final subtitle = this.subtitle;
    return MergeSemantics(
      child: InkWell(
        onTap: onChanged == null ? null : () => onChanged!(!value),
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Row(
            spacing: 12,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [title, ?subtitle],
                ),
              ),
              PixelSwitch(value: value, onChanged: onChanged),
            ],
          ),
        ),
      ),
    );
  }
}
