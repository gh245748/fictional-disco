import 'dart:math' as math;
import 'dart:ui' show PointMode;

import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/views.dart';
import '../../domain/level_curve.dart';
import '../../domain/rust.dart';
import '../../ui/theme.dart';
import '../rust/rust_ring.dart';
import 'graph_controller.dart';

/// Laid-out node labels (VT323), reused across frames.
class GraphLabels {
  final Map<String, TextPainter> _cache = {};

  static const double _fontSize = 16;

  static final TextStyle _style = MeskType.caption.copyWith(
    fontSize: _fontSize,
    height: graphLabelHeight / _fontSize,
  );

  /// The label of [name] in its regular, highlighted or dimmed look.
  TextPainter label(
    String name, {
    required bool selected,
    required bool dimmed,
    TextScaler textScaler = TextScaler.noScaling,
  }) {
    final key = '$name|$selected|$dimmed|${textScaler.scale(_fontSize)}';
    return _cache.putIfAbsent(
      key,
      () => TextPainter(
        text: TextSpan(
          text: name,
          style: _style.copyWith(
            // VT323 has one weight: the selected label turns accent instead.
            color: selected
                ? MeskColors.accent
                : dimmed
                ? MeskColors.faint
                : MeskColors.text,
          ),
        ),
        textDirection: TextDirection.ltr,
        textScaler: textScaler,
        maxLines: 1,
      )..layout(),
    );
  }

  /// Half the regular label width of every node, for fitting the view.
  Map<String, double> halfWidths(
    Iterable<SkillView> nodes,
    TextScaler textScaler,
  ) => {
    for (final v in nodes)
      v.skill.id:
          label(
            v.skill.name,
            selected: true,
            dimmed: false,
            textScaler: textScaler,
          ).width /
          2,
  };

  void dispose() {
    for (final p in _cache.values) {
      p.dispose();
    }
    _cache.clear();
  }
}

/// Cell bitmaps of the node discs and rings, built once per size.
@visibleForTesting
abstract final class PixelDiscs {
  static final Map<int, List<String>> _discs = {};
  static final Map<int, List<String>> _rings = {};
  static final Map<List<String>, Path> _paths = Map.identity();

  /// The '#' cells of [rows] as one path in cell units, one rect per
  /// horizontal run; built once per bitmap.
  static Path path(List<String> rows) => _paths.putIfAbsent(rows, () {
    final path = Path();
    for (var j = 0; j < rows.length; j++) {
      final row = rows[j];
      var i = 0;
      while (i < row.length) {
        if (row[i] != '#') {
          i++;
          continue;
        }
        final start = i;
        while (i < row.length && row[i] == '#') {
          i++;
        }
        path.addRect(
          Rect.fromLTRB(start.toDouble(), j.toDouble(), i.toDouble(), j + 1.0),
        );
      }
    }
    return path;
  });

  /// A filled disc of [d] x [d] cells: a cell is in when its centre is.
  static List<String> disc(int d) => _discs.putIfAbsent(d, () => _rows(d, 0));

  /// The band of a disc of [outer] cells without the centred disc of [inner]
  /// cells. [outer] and [inner] must have the same parity.
  static List<String> ring(int outer, int inner) =>
      _rings.putIfAbsent(outer * 1000 + inner, () => _rows(outer, inner));

  static List<String> _rows(int outer, int inner) {
    final c = outer / 2;
    final ro = outer * outer / 4;
    final ri = inner * inner / 4;
    return [
      for (var j = 0; j < outer; j++)
        [
          for (var i = 0; i < outer; i++)
            () {
              final dx = i + 0.5 - c;
              final dy = j + 0.5 - c;
              final d2 = dx * dx + dy * dy;
              return d2 <= ro && (inner == 0 || d2 > ri) ? '#' : '.';
            }(),
        ].join(),
    ];
  }
}

/// Draws the skill graph of a [GraphController]: links first, then the
/// nodes as pixel discs in their stat colors with their labels underneath
/// (§5.11).
class GraphPainter extends CustomPainter {
  GraphPainter({
    required this.controller,
    required this.pulse,
    required this.labels,
    required this.textScaler,
    required this.onNodeTap,
    required this.onNodeLongPress,
    this.rust = const {},
  }) : super(repaint: Listenable.merge([controller, pulse]));

  final GraphController controller;

  /// 0..1, the 2 s loop of the Efsane glow.
  final Animation<double> pulse;
  final GraphLabels labels;
  final TextScaler textScaler;
  final ValueChanged<String> onNodeTap;
  final ValueChanged<String> onNodeLongPress;

  /// The rust on each skill that has any, by skill id.
  final Map<String, SkillRust> rust;

  /// The size of one cell of a node, in logical pixels.
  static const double nodeCell = 2;

  /// Links are plain 2 px square-capped lines, not rasterised cell by cell.
  @visibleForTesting
  static final Paint edgePaint = _edge(MeskColors.frameMuted);

  @visibleForTesting
  static final Paint hotEdgePaint = _edge(MeskColors.accent);

  static final Paint _fill = Paint()
    ..isAntiAlias = false
    ..style = PaintingStyle.fill;

  static Paint _edge(Color c) => Paint()
    ..color = c
    ..isAntiAlias = false
    ..strokeWidth = 2
    ..strokeCap = StrokeCap.square;

  @override
  void paint(Canvas canvas, Size size) {
    _paintEdges(canvas);
    final selected = controller.selectedId;
    for (final v in controller.nodes) {
      if (v.skill.id != selected) _paintNode(canvas, v);
    }
    for (final v in controller.nodes) {
      if (v.skill.id != selected) _paintLabel(canvas, v);
    }
    // The selected node and its label on top.
    if (controller.selected case final v?) {
      _paintNode(canvas, v);
      _paintLabel(canvas, v);
    }
  }

  void _paintEdges(Canvas canvas) {
    final plain = <Offset>[];
    final hot = <Offset>[];
    for (final (a, b) in controller.edges) {
      (controller.isHighlighted(a, b) ? hot : plain)
        ..add(controller.canvasOf(a))
        ..add(controller.canvasOf(b));
    }
    canvas
      ..drawPoints(PointMode.lines, plain, edgePaint)
      ..drawPoints(PointMode.lines, hot, hotEdgePaint);
  }

  /// The number of cells across a node of radius [r].
  static int _cells(double r) => math.max(3, (2 * r / nodeCell).round());

  /// Paints [rows] (all as wide as they are high) centred on [c].
  void _blit(Canvas canvas, List<String> rows, Offset c, Color color) {
    final size = rows.length;
    final x = (c.dx / nodeCell - size / 2).round();
    final y = (c.dy / nodeCell - size / 2).round();
    canvas
      ..save()
      ..translate(x * nodeCell, y * nodeCell)
      ..scale(nodeCell)
      ..drawPath(PixelDiscs.path(rows), _fill..color = color)
      ..restore();
  }

  void _paintNode(Canvas canvas, SkillView v) {
    final id = v.skill.id;
    final c = controller.canvasOf(id);
    final d = _cells(controller.radiusOf(id));
    final opacity = controller.opacityOf(id);
    final isSelected = id == controller.selectedId;
    Color faded(Color color) => color.withValues(alpha: color.a * opacity);

    if (v.tier case final tier?) _paintTier(canvas, tier, c, d, faded);
    if (isSelected) {
      // A 1-cell gap in the ground colour, then a 1-cell frame ring.
      _blit(canvas, PixelDiscs.ring(d + 4, d + 2), c, MeskColors.frame);
      _blit(canvas, PixelDiscs.ring(d + 2, d), c, MeskColors.bg);
    }
    _blit(canvas, PixelDiscs.disc(d), c, faded(statColor(v.skill.primary)));
    if (rust[id] case final rusty?) {
      // The patina: a rust ring hugging the node.
      final w = math.max(1, (rustRingWidth(rusty.shade) / nodeCell).round());
      final gap = math.max(1, (rustRingGap / nodeCell).round());
      final inner = d + 2 * gap;
      _blit(
        canvas,
        PixelDiscs.ring(inner + 2 * w, inner),
        c,
        faded(rustRingColor(rusty.shade)),
      );
    }
  }

  void _paintLabel(Canvas canvas, SkillView v) {
    final id = v.skill.id;
    final c = controller.canvasOf(id);
    final r = controller.radiusOf(id);
    final label = labels.label(
      v.skill.name,
      selected: id == controller.selectedId,
      dimmed: controller.opacityOf(id) < 1,
      textScaler: textScaler,
    );
    label.paint(
      canvas,
      Offset(c.dx - label.width / 2, c.dy + r + graphLabelGap),
    );
  }

  /// Çınar: a gold ring; Zümrüdüanka: a double ring; Efsane: a ring that
  /// slowly swells and shrinks (§5.3).
  void _paintTier(
    Canvas canvas,
    HiddenTier tier,
    Offset c,
    int d,
    Color Function(Color) faded,
  ) {
    final gold = faded(MeskColors.accent);
    switch (tier) {
      case HiddenTier.cinar:
        _blit(canvas, PixelDiscs.ring(d + 6, d + 4), c, gold);
      case HiddenTier.zumruduanka:
        _blit(canvas, PixelDiscs.ring(d + 4, d + 2), c, gold);
        _blit(canvas, PixelDiscs.ring(d + 8, d + 6), c, gold);
      case HiddenTier.efsane:
        // Smooth 0 → 1 → 0 over one loop, in whole cells.
        final t = 0.5 - 0.5 * math.cos(2 * math.pi * pulse.value);
        final grow = (t * 2).round();
        _blit(
          canvas,
          PixelDiscs.ring(d + 6 + 2 * grow, d + 4 + 2 * grow),
          c,
          gold,
        );
    }
  }

  @override
  bool shouldRepaint(GraphPainter old) => true;

  /// One labelled button per node, so screen readers can reach them.
  @override
  SemanticsBuilderCallback get semanticsBuilder =>
      (size) => [
        for (final v in controller.nodes)
          CustomPainterSemantics(
            key: ValueKey(v.skill.id),
            rect: Rect.fromCircle(
              center: controller.canvasOf(v.skill.id),
              radius: math.max(controller.radiusOf(v.skill.id), 22),
            ),
            properties: SemanticsProperties(
              label: '${v.skill.name}, seviye ${v.level}',
              button: true,
              selected: v.skill.id == controller.selectedId,
              textDirection: TextDirection.ltr,
              onTap: () => onNodeTap(v.skill.id),
              onLongPress: () => onNodeLongPress(v.skill.id),
            ),
          ),
      ];
}
