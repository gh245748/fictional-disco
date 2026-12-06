import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../domain/finance/terazi.dart';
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

/// A line-drawn balance: a post on a stepped base, a beam pivoting on a
/// gold finial and two pans hanging level from the beam's ends. [tilt] runs
/// from −1 (left pan down) to 1 (right pan down).
class ScalePainter extends CustomPainter {
  const ScalePainter({required this.tilt});

  final double tilt;

  /// The beam's angle at full tilt.
  static const double maxAngle = 14 * math.pi / 180;

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..color = MeskColors.accent;
    final thin = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = MeskColors.giltDeep;
    final w = size.width;
    final h = size.height;
    final pivot = Offset(w / 2, h * 0.22);
    final baseY = h - 2;

    // Post and stepped base.
    canvas.drawLine(pivot, Offset(w / 2, baseY - 6), line);
    canvas.drawLine(Offset(w / 2 - 22, baseY), Offset(w / 2 + 22, baseY), line);
    canvas.drawLine(
      Offset(w / 2 - 12, baseY - 6),
      Offset(w / 2 + 12, baseY - 6),
      line,
    );

    // The beam, rotated about the pivot.
    final half = w * 0.5 - 26;
    final angle = tilt.clamp(-1.2, 1.2) * maxAngle;
    final dir = Offset(math.cos(angle), math.sin(angle));
    final left = pivot - dir * half;
    final right = pivot + dir * half;
    canvas.drawLine(left, right, line);

    for (final end in [left, right]) {
      canvas.drawCircle(end, 2, Paint()..color = MeskColors.accent);
      _pan(canvas, end, h * 0.42, line, thin);
    }

    // The finial over the pivot.
    canvas.drawCircle(pivot, 4.5, Paint()..color = MeskColors.accent);
    canvas.drawCircle(pivot, 1.6, Paint()..color = MeskColors.bg);
  }

  /// A pan hanging [drop] below [hook] on two strings.
  void _pan(Canvas canvas, Offset hook, double drop, Paint line, Paint thin) {
    const halfWidth = 24.0;
    final rimY = hook.dy + drop;
    canvas.drawLine(hook, Offset(hook.dx - halfWidth, rimY), thin);
    canvas.drawLine(hook, Offset(hook.dx + halfWidth, rimY), thin);
    final bowl = Path()
      ..moveTo(hook.dx - halfWidth, rimY)
      ..quadraticBezierTo(hook.dx, rimY + 16, hook.dx + halfWidth, rimY);
    canvas.drawPath(bowl, line);
  }

  @override
  bool shouldRepaint(ScalePainter oldDelegate) => oldDelegate.tilt != tilt;
}
