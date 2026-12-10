import 'dart:math' as math;
import 'dart:ui' show PictureRecorder;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mesk/app/views.dart';
import 'package:mesk/domain/level_curve.dart';
import 'package:mesk/domain/models.dart';
import 'package:mesk/domain/stats.dart';
import 'package:mesk/domain/xp.dart';
import 'package:mesk/features/graph/graph_controller.dart';
import 'package:mesk/features/graph/graph_painter.dart';
import 'package:mesk/ui/theme.dart';

SkillView _view(Skill skill, int level, {HiddenTier? tier}) => SkillView(
  skill: skill,
  totals: SkillTotals.zero,
  level: level,
  progress: 0,
  secondsToNext: 0,
  tier: tier,
  nextTier: null,
  tierProgress: 0,
  activeGoal: null,
  goal: null,
  lastEntryAt: null,
);

void main() {
  test('links are 2 px square-capped lines without anti-aliasing', () {
    for (final (paint, color) in [
      (GraphPainter.edgePaint, MeskColors.frameMuted),
      (GraphPainter.hotEdgePaint, MeskColors.accent),
    ]) {
      expect(paint.isAntiAlias, isFalse);
      expect(paint.strokeWidth, 2);
      expect(paint.strokeCap, StrokeCap.square);
      expect(paint.color.toARGB32(), color.toARGB32());
    }
  });

  test('node discs come from a cached cell bitmap per diameter', () {
    expect(identical(PixelDiscs.disc(12), PixelDiscs.disc(12)), isTrue);
    expect(identical(PixelDiscs.ring(14, 12), PixelDiscs.ring(14, 12)), isTrue);
    for (final d in [3, 8, 13, 23]) {
      final rows = PixelDiscs.disc(d);
      expect(rows, hasLength(d));
      for (final r in rows) {
        expect(r.length, d);
        // Left-right symmetric, square cells only.
        expect(r.split('').reversed.join(), r);
      }
      expect(rows.reversed.toList(), rows);
      expect(rows[d ~/ 2][d ~/ 2], '#');
    }
    // A ring is the band between two discs: hollow in the middle.
    final ring = PixelDiscs.ring(14, 10);
    expect(ring[7][7], '.');
    expect(ring[7][0], '#');
  });

  test('paints 150 nodes within budget', () {
    final rng = math.Random(5);
    final views = [
      for (var i = 0; i < 150; i++)
        _view(
          Skill(
            id: 'n$i',
            name: 'Yetenek $i',
            primary: skillStats[i % skillStats.length],
            createdAt: DateTime.utc(2026),
          ),
          1 + rng.nextInt(99),
          tier: i % 50 == 0 ? HiddenTier.values[(i ~/ 50) % 3] : null,
        ),
    ];
    final links = [
      for (var i = 0; i < 300; i++)
        SkillLink(
          id: 'l$i',
          a: 'n${rng.nextInt(150)}',
          b: 'n${rng.nextInt(150)}',
          createdAt: DateTime.utc(2026),
        ),
    ];
    final c = GraphController(savePositions: (_) async {})
      ..setFrame(const Rect.fromLTWH(0, 0, 390, 500))
      ..setData(views, links);
    c.settle();
    c.select('n7');
    final labels = GraphLabels();
    addTearDown(labels.dispose);
    final painter = GraphPainter(
      controller: c,
      pulse: const AlwaysStoppedAnimation(0.5),
      labels: labels,
      textScaler: TextScaler.noScaling,
      onNodeTap: (_) {},
      onNodeLongPress: (_) {},
    );
    void frame() {
      final recorder = PictureRecorder();
      painter.paint(Canvas(recorder), const Size(390, 700));
      recorder.endRecording().dispose();
    }

    for (var i = 0; i < 5; i++) {
      frame(); // lays out the labels once
    }
    const frames = 20;
    final sw = Stopwatch()..start();
    for (var i = 0; i < frames; i++) {
      frame();
    }
    sw.stop();
    final avgMs = sw.elapsedMicroseconds / 1000 / frames;
    // ignore: avoid_print
    print(
      'avg graph paint (150 nodes, 300 links): ${avgMs.toStringAsFixed(3)} ms',
    );
    expect(avgMs, lessThan(8));
  });
}
