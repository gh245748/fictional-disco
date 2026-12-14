import 'package:material_ui/material_ui.dart';

import '../../domain/exam/exam_template.dart';
import '../../domain/exam/topic_models.dart';
import '../../domain/format.dart';
import '../../ui/pixel/pixel_border.dart';
import '../../ui/theme.dart';

/// The colour of a topic status; untouched topics are muted.
Color topicStatusColor(TopicStatus s) => switch (s) {
  TopicStatus.calisilmadi => MeskColors.muted,
  TopicStatus.calisildi => MeskColors.info,
  TopicStatus.tekrarLazim => MeskColors.accent,
  TopicStatus.oturdu => MeskColors.xp,
};

/// Coverage over every visible topic of every course.
Coverage totalCoverage(Map<String, TopicState> states) =>
    coverageOf([for (final c in ExamCourse.values) ...topicsFor(c, states)]);

/// The [count] courses with visible topics and the lowest coverage ratio,
/// ties in [ExamCourse] order.
List<MapEntry<ExamCourse, Coverage>> weakestCourses(
  Map<String, TopicState> states,
  int count,
) {
  final all = [
    for (final c in ExamCourse.values)
      MapEntry(c, coverageOf(topicsFor(c, states))),
  ].where((e) => e.value.total > 0).toList();
  // List.sort is not stable, so the course order is the tie-break.
  all.sort((a, b) {
    final r = a.value.ratio.compareTo(b.value.ratio);
    return r != 0 ? r : a.key.index.compareTo(b.key.index);
  });
  return all.take(count).toList();
}

/// A 12 px pixel bar of a [Coverage]: oturdu, çalışıldı and tekrar lazım
/// segments from the left, the rest empty, with "%34" beside it.
class CoverageBar extends StatelessWidget {
  const CoverageBar({super.key, required this.coverage});

  final Coverage coverage;

  @override
  Widget build(BuildContext context) {
    final label = formatPercent(coverage.ratio);
    return Semantics(
      label: 'Kapsam $label',
      excludeSemantics: true,
      child: Row(
        spacing: 8,
        children: [
          Expanded(
            child: SizedBox(
              height: CoverageBarPainter.height,
              child: CustomPaint(painter: CoverageBarPainter(coverage)),
            ),
          ),
          // A common minimum width keeps the bars of a list aligned.
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 56),
            child: Text(
              label,
              textAlign: TextAlign.end,
              style: MeskType.body14,
            ),
          ),
        ],
      ),
    );
  }
}

/// One coloured run of the bar, in whole pixels from the inner left edge.
class CoverageSegment {
  const CoverageSegment(this.color, this.left, this.right);

  final Color color;
  final double left;
  final double right;
}

class CoverageBarPainter extends CustomPainter {
  const CoverageBarPainter(this.coverage);

  static const double height = 12;
  static const double _frame = 3;

  final Coverage coverage;

  /// The segments over an inner width of [width] px; each boundary is
  /// rounded to a whole pixel.
  static List<CoverageSegment> segments(Coverage c, double width) {
    if (c.total == 0) return const [];
    final runs = [
      (MeskColors.xp, c.oturdu),
      (MeskColors.info, c.calisildi),
      (MeskColors.accent, c.tekrarLazim),
    ];
    final out = <CoverageSegment>[];
    var sum = 0;
    var left = 0.0;
    for (final (color, n) in runs) {
      sum += n;
      final right = (width * sum / c.total).roundToDouble();
      if (right > left) out.add(CoverageSegment(color, left, right));
      left = right;
    }
    return out;
  }

  @override
  void paint(Canvas canvas, Size size) {
    const PixelBorder(
      color: MeskColors.frameMuted,
      thickness: _frame,
    ).paint(canvas, Offset.zero & size);
    final inner = (size.width - 2 * _frame).floorToDouble();
    final paint = Paint()..isAntiAlias = false;
    for (final s in segments(coverage, inner)) {
      paint.color = s.color;
      canvas.drawRect(
        Rect.fromLTRB(
          _frame + s.left,
          _frame,
          _frame + s.right,
          size.height - _frame,
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(CoverageBarPainter old) =>
      old.coverage.total != coverage.total ||
      old.coverage.calisildi != coverage.calisildi ||
      old.coverage.tekrarLazim != coverage.tekrarLazim ||
      old.coverage.oturdu != coverage.oturdu;
}

/// A label over a [CoverageBar].
class CoverageRow extends StatelessWidget {
  const CoverageRow({
    super.key,
    required this.label,
    required this.coverage,
    this.bold = false,
  });

  final String label;
  final Coverage coverage;
  final bool bold;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 6,
    children: [
      Text(label, style: bold ? MeskType.sectionTitle : MeskType.body15),
      CoverageBar(coverage: coverage),
    ],
  );
}
