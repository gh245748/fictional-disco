import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../domain/finance/terazi.dart';
import '../../ui/pixel/pixel_canvas.dart';
import '../../ui/theme.dart';

/// How far the beam tips for a verdict: Değer pulls the right pan down,
/// Bekle the left one; Düşün keeps the beam level.
double verdictTilt(TeraziVerdict v) => switch (v) {
  TeraziVerdict.deger => 1,
  TeraziVerdict.dusun => 0,
  TeraziVerdict.bekle => -1,
};

/// The Terazi graphic: a balance scale that eases toward [verdict].
class TeraziScale extends StatelessWidget {
  const TeraziScale({super.key, required this.verdict});

  final TeraziVerdict verdict;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: verdictTilt(verdict)),
    duration: const Duration(milliseconds: 450),
    curve: Curves.easeOutBack,
    builder: (_, tilt, _) => SizedBox(
      width: 180,
      height: 104,
      child: CustomPaint(painter: ScalePainter(tilt: tilt)),
    ),
  );
}

/// A pixel-sprite balance: a post on a stepped base, a beam pivoting on a
/// square finial and two pans hanging level from the beam's ends. [tilt] runs
/// from −1 (left pan down) to 1 (right pan down).
class ScalePainter extends CustomPainter {
  const ScalePainter({required this.tilt});

  final double tilt;

  /// The beam's angle at full tilt.
  static const double maxAngle = 14 * math.pi / 180;

  static const double _cell = 3;

  static const List<String> _bowl = [
    '#################',
    '.###############.',
    '..#############..',
    '....#########....',
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final pc = PixelCanvas(canvas, cell: _cell);
    const gold = MeskColors.accent;
    const string = MeskColors.frameMuted;
    final w = size.width / _cell;
    final h = size.height / _cell;
    final cx = (w / 2).floor();
    final pivot = (x: cx, y: (h * 0.22).round());
    final baseY = h.floor() - 1;

    // Post and stepped base.
    pc.rect(cx, pivot.y, 2, baseY - 2 - pivot.y, gold);
    pc.rect(cx - 6, baseY - 2, 14, 2, gold);
    pc.rect(cx - 11, baseY, 24, 1, gold);

    // The beam, rotated about the pivot.
    final half = w / 2 - 9;
    final angle = tilt.clamp(-1.2, 1.2) * maxAngle;
    final dx = math.cos(angle) * half;
    final dy = math.sin(angle) * half;
    final left = (x: (cx - dx).round(), y: (pivot.y - dy).round());
    final right = (x: (cx + dx).round(), y: (pivot.y + dy).round());
    pc.line(left.x, left.y, right.x, right.y, gold);
    pc.line(left.x, left.y + 1, right.x, right.y + 1, gold);

    final drop = (h * 0.42).round();
    for (final end in [left, right]) {
      pc.rect(end.x - 1, end.y - 1, 3, 3, gold);
      final rim = end.y + drop;
      pc.line(end.x, end.y, end.x - 8, rim, string);
      pc.line(end.x, end.y, end.x + 8, rim, string);
      pc.bitmap(_bowl, end.x - 8, rim, gold);
    }

    // The finial over the pivot.
    pc.rect(cx - 1, pivot.y - 2, 4, 5, gold);
    pc.cell(cx, pivot.y, MeskColors.bg);
    pc.cell(cx + 1, pivot.y, MeskColors.bg);
    pc.flush();
  }

  @override
  bool shouldRepaint(ScalePainter oldDelegate) => oldDelegate.tilt != tilt;
}
