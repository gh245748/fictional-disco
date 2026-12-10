import 'package:material_ui/material_ui.dart';

import '../pixel/pixel_border.dart';
import '../theme.dart';

/// A surface card with a 3 px pixel frame and no shadow (spec §5.13).
///
/// A tappable card shows the press at once by turning its frame
/// [MeskColors.accent]; the content is not inverted, since cards hold rich
/// content.
class MeskCard extends StatefulWidget {
  const MeskCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.muted = false,
  });

  /// Frame thickness; the content sits inside it.
  static const double frame = 3;

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  /// Draw the frame in [MeskColors.frameMuted].
  final bool muted;

  @override
  State<MeskCard> createState() => _MeskCardState();
}

class _MeskCardState extends State<MeskCard> {
  final _states = WidgetStatesController();

  @override
  void initState() {
    super.initState();
    _states.addListener(_changed);
  }

  @override
  void dispose() {
    _states
      ..removeListener(_changed)
      ..dispose();
    super.dispose();
  }

  void _changed() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final inner = Padding(
      padding: widget.padding.add(const EdgeInsets.all(MeskCard.frame)),
      child: widget.child,
    );
    final pressed =
        widget.onTap != null && _states.value.contains(WidgetState.pressed);
    return Material(
      color: MeskColors.surface,
      // The frame changes at once, not half-way through a shape tween.
      animationDuration: Duration.zero,
      shape: PixelBorder(
        color: pressed
            ? MeskColors.accent
            : widget.muted
            ? MeskColors.frameMuted
            : MeskColors.frame,
        thickness: MeskCard.frame,
      ),
      clipBehavior: Clip.hardEdge,
      child: widget.onTap == null
          ? inner
          : InkWell(
              onTap: widget.onTap,
              statesController: _states,
              overlayColor: const WidgetStatePropertyAll(Colors.transparent),
              child: inner,
            ),
    );
  }
}
