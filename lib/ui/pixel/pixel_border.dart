import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// A square pixel frame: four [thickness] px bars drawn inside the rect,
/// leaving the four thickness x thickness corner squares empty.
///
/// The content rect is `rect.deflate(thickness)`. The outer path is the rect
/// without those corner squares, so fills of a Material or decoration notch
/// the corners the same way.
class PixelBorder extends OutlinedBorder {
  const PixelBorder({this.color = MeskColors.frame, this.thickness = 3})
    : super(side: BorderSide.none);

  final Color color;
  final double thickness;

  @override
  BorderSide get side => thickness <= 0
      ? BorderSide.none
      : BorderSide(color: color, width: thickness, style: BorderStyle.solid);

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(thickness);

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      Path()..addRect(rect.deflate(thickness));

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) {
    final t = thickness;
    if (t <= 0 || rect.width <= 2 * t || rect.height <= 2 * t) {
      return Path()..addRect(rect);
    }
    return Path()
      ..addRect(
        Rect.fromLTRB(rect.left + t, rect.top, rect.right - t, rect.bottom),
      )
      ..addRect(
        Rect.fromLTRB(rect.left, rect.top + t, rect.right, rect.bottom - t),
      );
  }

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    final t = thickness;
    if (t <= 0 || rect.width <= 2 * t || rect.height <= 2 * t) return;
    final paint = Paint()
      ..color = color
      ..isAntiAlias = false;
    canvas
      ..drawRect(
        Rect.fromLTWH(rect.left + t, rect.top, rect.width - 2 * t, t),
        paint,
      )
      ..drawRect(
        Rect.fromLTWH(rect.left + t, rect.bottom - t, rect.width - 2 * t, t),
        paint,
      )
      ..drawRect(
        Rect.fromLTWH(rect.left, rect.top + t, t, rect.height - 2 * t),
        paint,
      )
      ..drawRect(
        Rect.fromLTWH(rect.right - t, rect.top + t, t, rect.height - 2 * t),
        paint,
      );
  }

  @override
  PixelBorder copyWith({BorderSide? side}) => side == null
      ? this
      : PixelBorder(
          color: side.color,
          thickness: side.style == BorderStyle.none ? 0 : side.width,
        );

  @override
  ShapeBorder scale(double t) =>
      PixelBorder(color: color, thickness: thickness * t);

  @override
  bool operator ==(Object other) =>
      other is PixelBorder &&
      other.color == color &&
      other.thickness == thickness;

  @override
  int get hashCode => Object.hash(color, thickness);

  @override
  String toString() => 'PixelBorder($color, $thickness)';
}
