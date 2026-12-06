import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../domain/certificates.dart';
import '../../domain/format.dart';
import '../../domain/titles.dart';
import '../../ui/theme.dart';

/// The certificate document: a fixed 3:4 portrait inside a gold illumination
/// (tezhip) border, with the title, the body, the dates, the "M" seal and,
/// on the icazetname, one gold seal with its şerh line per hidden tier.
///
/// The document is laid out on a fixed 360 × 480 canvas and scaled to the
/// width it gets, so it reads, and shares, the same at any text size.
class CertificateView extends StatelessWidget {
  const CertificateView({
    super.key,
    required this.certificate,
    required this.name,
    required this.skillName,
    required this.date,
    this.startDate,
  });

  final Certificate certificate;

  /// The character's name.
  final String name;
  final String skillName;

  /// The certificate date and the skill's start, already formatted
  /// ("14 Eylül 2026").
  final String date;
  final String? startDate;

  static const Size canvas = Size(360, 480);

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: 3 / 4,
    child: FittedBox(
      child: SizedBox.fromSize(
        size: canvas,
        child: MediaQuery.withNoTextScaling(
          child: CustomPaint(
            painter: const TezhipPainter(),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(54, 52, 54, 50),
              child: _Content(this),
            ),
          ),
        ),
      ),
    ),
  );
}

final TextStyle _kicker = MeskType.label.copyWith(
  color: MeskColors.accent,
  letterSpacing: 2.4,
);
final TextStyle _title = MeskType.screenTitle.copyWith(
  fontSize: 33,
  color: MeskColors.accentHover,
);
final TextStyle _body = MeskType.body14.copyWith(
  fontWeight: FontWeight.w400,
  fontSize: 13,
  height: 1.62,
);
final TextStyle _dateLabel = MeskType.caption.copyWith(
  fontSize: 10,
  letterSpacing: 0.6,
);
final TextStyle _dateValue = MeskType.titleItalic.copyWith(fontSize: 15.5);
final TextStyle _serh = MeskType.caption.copyWith(
  fontSize: 9.5,
  height: 1.3,
  color: MeskColors.accent,
);

class _Content extends StatelessWidget {
  const _Content(this.view);

  final CertificateView view;

  @override
  Widget build(BuildContext context) {
    final c = view.certificate;
    final start = view.startDate;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Center(child: _Crest()),
        const SizedBox(height: 8),
        Text(
          trUpper(view.skillName),
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: _kicker,
        ),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(c.kind.title, style: _title),
        ),
        const SizedBox(height: 8),
        const Center(child: _Rule(width: 150)),
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) => Center(
              // Long names shrink the body instead of overflowing.
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: SizedBox(
                  width: box.maxWidth,
                  child: Text(
                    certificateBody(
                      c,
                      name: view.name,
                      skillName: view.skillName,
                    ),
                    textAlign: TextAlign.center,
                    style: _body,
                  ),
                ),
              ),
            ),
          ),
        ),
        if (c.seals.isNotEmpty) ...[_Seals(c), const SizedBox(height: 12)],
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 3,
                children: [
                  if (start != null) _DateLine('Başlangıç', start),
                  _DateLine('Tarih', view.date),
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.only(right: 6),
              child: CertificateSeal(letter: 'M', size: 54),
            ),
          ],
        ),
      ],
    );
  }
}

/// "Başlangıç 4 Şubat 2026": a small label and the date in the serif.
class _DateLine extends StatelessWidget {
  const _DateLine(this.label, this.date);

  final String label;
  final String date;

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      children: [
        TextSpan(text: '$label ', style: _dateLabel),
        TextSpan(text: date, style: _dateValue),
      ],
    ),
    maxLines: 1,
  );
}

/// The icazetname's gold seals, one per hidden tier, each over its şerh.
class _Seals extends StatelessWidget {
  const _Seals(this.certificate);

  final Certificate certificate;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final s in certificate.seals)
        SizedBox(
          width: 84,
          child: Column(
            spacing: 5,
            children: [
              CertificateSeal(
                letter: hiddenTierName(s.tier).characters.first,
                size: 34,
              ),
              Text(sealLine(s), textAlign: TextAlign.center, style: _serh),
            ],
          ),
        ),
    ],
  );
}

/// A round gold seal with a scalloped rim and a dark letter, like gold
/// pressed into the paper.
class CertificateSeal extends StatelessWidget {
  const CertificateSeal({super.key, required this.letter, required this.size});

  final String letter;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(
      painter: const _SealPainter(),
      child: Center(
        child: Text(
          letter,
          textScaler: TextScaler.noScaling,
          style: MeskType.screenTitle.copyWith(
            fontSize: size * 0.46,
            height: 1,
            color: MeskColors.bg,
          ),
        ),
      ),
    ),
  );
}

class _SealPainter extends CustomPainter {
  const _SealPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    final lobes = r > 20 ? 18 : 12;
    final rim = Path();
    for (var i = 0; i <= lobes * 12; i++) {
      final a = 2 * math.pi * i / (lobes * 12);
      // Round lobes with sharp valleys between them.
      final rr = r * (0.9 + 0.1 * math.cos(a * lobes / 2).abs());
      final p = c + Offset(math.cos(a), math.sin(a)) * rr;
      i == 0 ? rim.moveTo(p.dx, p.dy) : rim.lineTo(p.dx, p.dy);
    }
    rim.close();
    canvas.drawPath(
      rim,
      Paint()
        ..shader = ui.Gradient.radial(
          c - Offset(r, r) * 0.3,
          r * 1.4,
          const [
            MeskColors.accentHover,
            MeskColors.accent,
            MeskColors.giltDeep,
          ],
          const [0, 0.55, 1],
        ),
    );
    canvas.drawCircle(
      c,
      r * 0.76,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(0.6, r * 0.04)
        ..color = MeskColors.bg.withValues(alpha: 0.55),
    );
  }

  @override
  bool shouldRepaint(_SealPainter oldDelegate) => false;
}

/// The ornament above the title: an eight-pointed star between two
/// lozenges, with gold rules fading out on both sides.
class _Crest extends StatelessWidget {
  const _Crest();

  @override
  Widget build(BuildContext context) => const SizedBox(
    width: 96,
    height: 18,
    child: CustomPaint(painter: _CrestPainter()),
  );
}

class _CrestPainter extends CustomPainter {
  const _CrestPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    _fadingRule(canvas, c + const Offset(15, 0), c.dx - 15);
    _fadingRule(canvas, c - const Offset(15, 0), -(c.dx - 15));
    for (final dx in [-12.0, 12.0]) {
      _lozenge(canvas, c + Offset(dx, 0), 2.6, _goldFill);
    }
    _star(canvas, c, 8, fill: _goldFill, stroke: null);
    canvas.drawCircle(c, 1.8, Paint()..color = MeskColors.parchment);
  }

  @override
  bool shouldRepaint(_CrestPainter oldDelegate) => false;
}

/// A thin gold rule with a lozenge in the middle, fading to both ends.
class _Rule extends StatelessWidget {
  const _Rule({required this.width});

  final double width;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    height: 8,
    child: const CustomPaint(painter: _RulePainter()),
  );
}

class _RulePainter extends CustomPainter {
  const _RulePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    _fadingRule(canvas, c + const Offset(7, 0), c.dx - 7);
    _fadingRule(canvas, c - const Offset(7, 0), -(c.dx - 7));
    _lozenge(canvas, c, 3.4, _goldFill);
  }

  @override
  bool shouldRepaint(_RulePainter oldDelegate) => false;
}

// ---------------------------------------------------------------------------
// The illumination.

final Paint _goldFill = Paint()..color = MeskColors.accent;

Paint _line(Color color, double width) => Paint()
  ..style = PaintingStyle.stroke
  ..strokeWidth = width
  ..color = color;

/// A horizontal gold line from [from] running [length] (negative: to the
/// left), fading out towards its end.
void _fadingRule(Canvas canvas, Offset from, double length) {
  final to = from + Offset(length, 0);
  canvas.drawLine(
    from,
    to,
    Paint()
      ..strokeWidth = 0.9
      ..shader = ui.Gradient.linear(from, to, [
        MeskColors.accent,
        MeskColors.accent.withValues(alpha: 0),
      ]),
  );
}

void _lozenge(Canvas canvas, Offset c, double r, Paint paint) {
  canvas.drawPath(
    Path()
      ..moveTo(c.dx, c.dy - r)
      ..lineTo(c.dx + r, c.dy)
      ..lineTo(c.dx, c.dy + r)
      ..lineTo(c.dx - r, c.dy)
      ..close(),
    paint,
  );
}

/// A sharp eight-pointed star of radius [r]; its notches reach in to
/// [notch] × [r].
Path _starPath(Offset c, double r, {double notch = 0.46}) {
  final inner = r * notch;
  final path = Path();
  for (var i = 0; i < 16; i++) {
    final a = -math.pi / 2 + i * math.pi / 8;
    final rr = i.isEven ? r : inner;
    final p = c + Offset(math.cos(a), math.sin(a)) * rr;
    i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
  }
  return path..close();
}

void _star(
  Canvas canvas,
  Offset c,
  double r, {
  required Paint? fill,
  required Paint? stroke,
  double notch = 0.46,
}) {
  final path = _starPath(c, r, notch: notch);
  if (fill != null) canvas.drawPath(path, fill);
  if (stroke != null) canvas.drawPath(path, stroke);
}

/// The gold border: an outer double rule, a band of eight-pointed stars
/// linked by lozenges with a rosette in each corner, and an inner double
/// rule with corner pieces. Drawn on the [CertificateView.canvas]; the
/// Kese "Muradına erdin" card shares it.
class TezhipPainter extends CustomPainter {
  const TezhipPainter();

  static const double _bandOut = 14;
  static const double _bandIn = 36;
  static const double _band = (_bandOut + _bandIn) / 2;
  static const double _pitch = 24;

  @override
  void paint(Canvas canvas, Size size) {
    final full = Offset.zero & size;
    canvas.drawRect(full, Paint()..color = MeskColors.parchment);
    // A faint warm glow behind the text.
    canvas.drawRect(
      full.deflate(_bandIn),
      Paint()
        ..shader = ui.Gradient.radial(full.center, size.height * 0.55, [
          MeskColors.giltShade.withValues(alpha: 0.9),
          MeskColors.parchment.withValues(alpha: 0),
        ]),
    );

    // Outer double rule.
    canvas.drawRect(full.deflate(6.5), _line(MeskColors.accent, 1.3));
    canvas.drawRect(full.deflate(10), _line(MeskColors.giltDeep, 0.6));

    // The band.
    final outer = full.deflate(_bandOut);
    final inner = full.deflate(_bandIn);
    canvas.drawPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(outer)
        ..addRect(inner),
      Paint()..color = MeskColors.giltShade,
    );
    canvas.drawRect(outer, _line(MeskColors.accent, 0.9));
    canvas.drawRect(inner, _line(MeskColors.accent, 0.9));
    final mid = full.deflate(_band);
    canvas.drawRect(mid, _line(MeskColors.giltDeep, 0.6));

    _edge(
      canvas,
      const Offset(_bandIn, _band),
      Offset(size.width - _bandIn, _band),
    );
    _edge(
      canvas,
      Offset(_bandIn, size.height - _band),
      Offset(size.width - _bandIn, size.height - _band),
    );
    _edge(
      canvas,
      const Offset(_band, _bandIn),
      Offset(_band, size.height - _bandIn),
    );
    _edge(
      canvas,
      Offset(size.width - _band, _bandIn),
      Offset(size.width - _band, size.height - _bandIn),
    );
    for (final corner in [
      mid.topLeft,
      mid.topRight,
      mid.bottomLeft,
      mid.bottomRight,
    ]) {
      _cornerRosette(canvas, corner);
    }

    // Inner double rule with corner pieces.
    final rule = full.deflate(_bandIn + 4);
    canvas.drawRect(rule, _line(MeskColors.giltDeep, 0.7));
    for (final (corner, sx, sy) in [
      (rule.topLeft, 1.0, 1.0),
      (rule.topRight, -1.0, 1.0),
      (rule.bottomLeft, 1.0, -1.0),
      (rule.bottomRight, -1.0, -1.0),
    ]) {
      _cornerPiece(canvas, corner, sx, sy);
    }
  }

  /// Stars on the band between [a] and [b], a lozenge between each two.
  void _edge(Canvas canvas, Offset a, Offset b) {
    final length = (b - a).distance;
    final n = (length / _pitch).round();
    final step = (b - a) / n.toDouble();
    final starFill = Paint()..color = MeskColors.giltDeep;
    final starLine = _line(MeskColors.accent, 0.7);
    final eye = Paint()..color = MeskColors.accent;
    final dim = Paint()..color = MeskColors.giltDeep;
    final across = Offset(step.dy, -step.dx) / step.distance;
    for (var i = 0; i < n; i++) {
      final c = a + step * (i + 0.5);
      _star(canvas, c, 7.6, fill: starFill, stroke: starLine);
      canvas.drawCircle(c, 1.5, eye);
      if (i > 0) {
        final m = a + step * i.toDouble();
        _lozenge(canvas, m, 2.3, _goldFill);
        // Two seeds across the band, like the dots of a zencerek chain.
        canvas.drawCircle(m + across * 6.5, 0.9, dim);
        canvas.drawCircle(m - across * 6.5, 0.9, dim);
      }
    }
  }

  void _cornerRosette(Canvas canvas, Offset c) {
    canvas.drawRect(
      Rect.fromCenter(center: c, width: 22, height: 22),
      Paint()..color = MeskColors.parchment,
    );
    canvas.drawRect(
      Rect.fromCenter(center: c, width: 22, height: 22),
      _line(MeskColors.accent, 0.9),
    );
    canvas.drawCircle(c, 9.4, _line(MeskColors.giltDeep, 0.7));
    _star(canvas, c, 9.4, fill: _goldFill, stroke: null, notch: 0.5);
    canvas.drawCircle(c, 2.6, Paint()..color = MeskColors.parchment);
    canvas.drawCircle(c, 1.2, _goldFill);
  }

  /// A quarter arc and a small star tucked into a corner of the inner rule;
  /// [sx], [sy] point into the page.
  void _cornerPiece(Canvas canvas, Offset corner, double sx, double sy) {
    const r = 14.0;
    final start = switch ((sx, sy)) {
      (1.0, 1.0) => 0.0,
      (-1.0, 1.0) => math.pi / 2,
      (-1.0, -1.0) => math.pi,
      _ => 3 * math.pi / 2,
    };
    canvas.drawArc(
      Rect.fromCircle(center: corner, radius: r),
      start,
      math.pi / 2,
      false,
      _line(MeskColors.accent, 0.8),
    );
    canvas.drawArc(
      Rect.fromCircle(center: corner, radius: r - 3.5),
      start,
      math.pi / 2,
      false,
      _line(MeskColors.giltDeep, 0.6),
    );
    _star(
      canvas,
      corner + Offset(sx, sy) * 6.5,
      3.6,
      fill: _goldFill,
      stroke: null,
    );
    _lozenge(canvas, corner + Offset(sx * (r + 5), 0), 1.8, _goldFill);
    _lozenge(canvas, corner + Offset(0, sy * (r + 5)), 1.8, _goldFill);
  }

  @override
  bool shouldRepaint(TezhipPainter oldDelegate) => false;
}
