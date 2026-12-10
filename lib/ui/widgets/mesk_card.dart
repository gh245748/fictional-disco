import 'package:material_ui/material_ui.dart';

import '../pixel/pixel_border.dart';
import '../theme.dart';

/// A surface card with a 3 px pixel frame and no shadow (spec §5.13).
class MeskCard extends StatelessWidget {
  const MeskCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.muted = false,
  });

  /// Frame thickness; the content sits inside it.
  static const double frame = 3;

  /// Old corner radius, kept at 0 for callers that still read it.
  static const double radius = 0;

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  /// Draw the frame in [MeskColors.frameMuted].
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final inner = Padding(
      padding: padding.add(const EdgeInsets.all(frame)),
      child: child,
    );
    return Material(
      color: MeskColors.surface,
      shape: PixelBorder(
        color: muted ? MeskColors.frameMuted : MeskColors.frame,
        thickness: frame,
      ),
      clipBehavior: Clip.hardEdge,
      child: onTap == null
          ? inner
          : InkWell(
              onTap: onTap,
              overlayColor: WidgetStateProperty.resolveWith(
                (s) => s.contains(WidgetState.pressed)
                    ? MeskColors.surfaceRaised
                    : Colors.transparent,
              ),
              child: inner,
            ),
    );
  }
}
