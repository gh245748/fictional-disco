import 'package:material_ui/material_ui.dart';

import '../../domain/certificates.dart';
import '../../domain/format.dart';
import '../../domain/level_curve.dart';
import '../../ui/pixel/pixel_border.dart';
import '../../ui/pixel/pixel_canvas.dart';
import '../../ui/theme.dart';

/// The certificate document: a fixed 3:4 portrait 8-bit scroll on the paper
/// ground, with stepped scroll ends, a pixel frame in ink, the title, the
/// body, the dates, a pixel seal with the level and, on the icazetname, one
/// seal with its şerh line per hidden tier. Every text is in ink.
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
            painter: const ScrollPainter(),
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
  color: MeskColors.ink,
  letterSpacing: 2.4,
);
final TextStyle _title = MeskType.screenTitle.copyWith(
  fontSize: 30,
  color: MeskColors.ink,
);
final TextStyle _body = MeskType.body14.copyWith(
  height: 1.3,
  color: MeskColors.ink,
);
final TextStyle _dateLabel = MeskType.caption.copyWith(
  fontSize: 16,
  color: MeskColors.ink,
);
final TextStyle _dateValue = MeskType.titleItalic.copyWith(
  fontSize: 14,
  color: MeskColors.ink,
);
final TextStyle _serh = MeskType.caption.copyWith(
  fontSize: 16,
  height: 1,
  color: MeskColors.ink,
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
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: CertificateSeal(mark: '${c.kind.level}', size: 54),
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
              CertificateSeal(mark: hiddenTierMark(s.tier), size: 34),
              Text(sealLine(s), textAlign: TextAlign.center, style: _serh),
            ],
          ),
        ),
    ],
  );
}

/// A square pixel seal: an ink frame with notched corners round an accent
/// ground with a dithered rust ring, and the mark in ink.
class CertificateSeal extends StatelessWidget {
  const CertificateSeal({super.key, required this.mark, required this.size});

  /// The short mark in the seal: a letter, a level or a number such as "2,5".
  final String mark;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(
      painter: const _SealPainter(),
      child: Padding(
        padding: EdgeInsets.all(size * 0.2),
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              mark,
              textScaler: TextScaler.noScaling,
              style: MeskType.screenTitle.copyWith(
                fontSize: size * 0.5,
                height: 1,
                color: MeskColors.ink,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _SealPainter extends CustomPainter {
  const _SealPainter();

  static const int _n = 10;

  @override
  void paint(Canvas canvas, Size size) {
    final fit = PixelCanvas.fit(size, _n, _n);
    final px = PixelCanvas(canvas, cell: fit.cell, origin: fit.origin)
      // Ink frame without its corners, accent inside.
      ..rect(1, 0, _n - 2, 1, MeskColors.ink)
      ..rect(1, _n - 1, _n - 2, 1, MeskColors.ink)
      ..rect(0, 1, 1, _n - 2, MeskColors.ink)
      ..rect(_n - 1, 1, 1, _n - 2, MeskColors.ink)
      ..rect(1, 1, _n - 2, _n - 2, MeskColors.accent)
      // A dithered rust ring, like a stamp pressed into the paper.
      ..rect(1, 1, _n - 2, 1, MeskColors.rust, dither: true)
      ..rect(1, _n - 2, _n - 2, 1, MeskColors.rust, dither: true)
      ..rect(1, 2, 1, _n - 4, MeskColors.rust, dither: true)
      ..rect(_n - 2, 2, 1, _n - 4, MeskColors.rust, dither: true);
    px.flush();
  }

  @override
  bool shouldRepaint(_SealPainter oldDelegate) => false;
}

/// The ornament above the title: a pixel star between two lozenges, with
/// dotted rules on both sides.
class _Crest extends StatelessWidget {
  const _Crest();

  @override
  Widget build(BuildContext context) => const SizedBox(
    width: 96,
    height: 21,
    child: CustomPaint(painter: _CrestPainter()),
  );
}

const _star = ['..#..', '.###.', '#####', '.###.', '..#..'];
const _lozenge = ['.#.', '###', '.#.'];

class _CrestPainter extends CustomPainter {
  const _CrestPainter();

  @override
  void paint(Canvas canvas, Size size) {
    PixelCanvas(canvas, cell: 3)
      ..dotted(0, 3, 8, 3, MeskColors.ink)
      ..dotted(24, 3, 31, 3, MeskColors.ink)
      ..bitmap(_lozenge, 10, 2, MeskColors.ink)
      ..bitmap(_lozenge, 19, 2, MeskColors.ink)
      ..bitmap(_star, 13, 1, MeskColors.ink)
      ..flush();
  }

  @override
  bool shouldRepaint(_CrestPainter oldDelegate) => false;
}

/// A dotted rule with a lozenge in the middle.
class _Rule extends StatelessWidget {
  const _Rule({required this.width});

  final double width;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    height: 9,
    child: const CustomPaint(painter: _RulePainter()),
  );
}

class _RulePainter extends CustomPainter {
  const _RulePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final mid = (size.width / 3 / 2).floor();
    PixelCanvas(canvas, cell: 3)
      ..dotted(1, 1, mid - 4, 1, MeskColors.ink)
      ..dotted(mid + 4, 1, mid * 2 - 2, 1, MeskColors.ink)
      ..bitmap(_lozenge, mid - 1, 0, MeskColors.ink)
      ..flush();
  }

  @override
  bool shouldRepaint(_RulePainter oldDelegate) => false;
}

/// The scroll: stepped rolls at top and bottom, a paper sheet between them
/// framed in ink with a dithered rust edge, a dotted inner rule and a lozenge in
/// each corner. Drawn on the [CertificateView.canvas] on a 4 px grid; the
/// Kese "Muradına erdin" card shares it.
class ScrollPainter extends CustomPainter {
  const ScrollPainter();

  static const double cell = 4;

  /// How far each of a roll's six rows is cut in from the sheet's width,
  /// from the edge row inwards: the stepped end of the scroll.
  static const _insets = [4, 2, 1, 1, 2, 4];

  @override
  void paint(Canvas canvas, Size size) {
    final w = (size.width / cell).floor();
    final h = (size.height / cell).floor();
    final px = PixelCanvas(canvas, cell: cell);

    // The sheet, framed in ink, with the frame's corners left empty.
    const frame = PixelBorder(color: MeskColors.ink, thickness: cell);
    final sheet = Rect.fromLTRB(
      3 * cell,
      6 * cell,
      (w - 3) * cell,
      (h - 6) * cell,
    );
    canvas.drawPath(
      frame.getOuterPath(sheet),
      Paint()
        ..isAntiAlias = false
        ..color = MeskColors.paper,
    );
    frame.paint(canvas, sheet);

    // Rolls.
    for (final top in [true, false]) {
      final y0 = top ? 0 : h - 6;
      for (var r = 0; r < 6; r++) {
        final y = y0 + (top ? r : 5 - r);
        final inset = _insets[r];
        px.rect(inset, y, w - 2 * inset, 1, MeskColors.ink);
        if (r > 0 && r < 5) {
          px.rect(inset + 1, y, w - 2 * inset - 2, 1, MeskColors.rust);
        }
      }
    }

    // A dithered rust edge just inside the frame.
    px
      ..rect(4, 7, w - 8, 2, MeskColors.rust, dither: true)
      ..rect(4, h - 9, w - 8, 2, MeskColors.rust, dither: true)
      ..rect(4, 9, 2, h - 18, MeskColors.rust, dither: true)
      ..rect(w - 6, 9, 2, h - 18, MeskColors.rust, dither: true)
      // The dotted inner rule.
      ..dotted(7, 10, w - 8, 10, MeskColors.ink)
      ..dotted(7, h - 11, w - 8, h - 11, MeskColors.ink)
      ..dotted(7, 10, 7, h - 11, MeskColors.ink)
      ..dotted(w - 8, 10, w - 8, h - 11, MeskColors.ink);
    // The corner lozenges.
    for (final (x, y) in [
      (9, 12),
      (w - 12, 12),
      (9, h - 15),
      (w - 12, h - 15),
    ]) {
      px.bitmap(_lozenge, x, y, MeskColors.ink);
    }
    px.flush();
  }

  @override
  bool shouldRepaint(ScrollPainter oldDelegate) => false;
}
