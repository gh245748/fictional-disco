import 'dart:math';

import '../day.dart';
import 'exam_models.dart';
import 'exam_template.dart';

int _byDayThenCreated(MockExam a, MockExam b) {
  final c = a.day.compareTo(b.day);
  return c != 0 ? c : a.createdAt.compareTo(b.createdAt);
}

List<MockExam> _ofType(List<MockExam> exams, ExamTestType type) => [
  for (final e in exams)
    if (e.type == type) e,
]..sort(_byDayThenCreated);

/// The latest exam of [type] by day, then by creation time.
MockExam? latestOf(List<MockExam> exams, ExamTestType type) {
  final of = _ofType(exams, type);
  return of.isEmpty ? null : of.last;
}

class DenemeSummary {
  const DenemeSummary({
    required this.count,
    required this.lastFiveAverage,
    required this.best,
    required this.latest,
  });

  final int count;
  final double? lastFiveAverage;
  final double? best;
  final MockExam? latest;
}

DenemeSummary summarize(List<MockExam> exams, ExamTestType type) {
  final of = _ofType(exams, type);
  if (of.isEmpty) {
    return const DenemeSummary(
      count: 0,
      lastFiveAverage: null,
      best: null,
      latest: null,
    );
  }
  final lastFive = of.length > 5 ? of.sublist(of.length - 5) : of;
  return DenemeSummary(
    count: of.length,
    lastFiveAverage: lastFive.fold(0.0, (a, e) => a + e.net) / lastFive.length,
    best: of.map((e) => e.net).reduce(max),
    latest: of.last,
  );
}

class NetProjection {
  const NetProjection({
    required this.point,
    required this.low,
    required this.high,
  });

  final double point;
  final double low;
  final double high;
}

/// Least-squares projection of the net on [examDate] from the denemes of
/// [type] in the last 90 days. Null when it cannot be shown.
NetProjection? projectNet({
  required List<MockExam> exams,
  required ExamTestType type,
  required LocalDay today,
  required LocalDay? examDate,
  required int maxNet,
}) {
  if (examDate == null || examDate.compareTo(today) < 0) return null;
  final from = today.addDays(-90);
  final window = [
    for (final e in _ofType(exams, type))
      if (e.day.compareTo(from) >= 0 && e.day.compareTo(today) <= 0) e,
  ];
  if (window.length < 3) return null;
  final origin = window.first.day;
  final xs = [for (final e in window) origin.daysUntil(e.day).toDouble()];
  final ys = [for (final e in window) e.net];
  if (xs.toSet().length < 2) return null;

  final n = xs.length;
  final mx = xs.fold(0.0, (a, b) => a + b) / n;
  final my = ys.fold(0.0, (a, b) => a + b) / n;
  var sxx = 0.0;
  var sxy = 0.0;
  for (var i = 0; i < n; i++) {
    sxx += (xs[i] - mx) * (xs[i] - mx);
    sxy += (xs[i] - mx) * (ys[i] - my);
  }
  final slope = sxy / sxx;
  final intercept = my - slope * mx;
  var ssRes = 0.0;
  for (var i = 0; i < n; i++) {
    final r = ys[i] - (intercept + slope * xs[i]);
    ssRes += r * r;
  }
  final sd = n - 2 == 0 ? 0.0 : sqrt(ssRes / (n - 2));
  final half = max(1.5 * sd, 3.0);
  double clamp(double v) => v.clamp(0.0, maxNet.toDouble());
  final point = intercept + slope * origin.daysUntil(examDate);
  return NetProjection(
    point: clamp(point),
    low: clamp(point - half),
    high: clamp(point + half),
  );
}

/// Whole days from [today] to [examDate]; negative once it has passed.
int? daysToExam(LocalDay today, LocalDay? examDate) =>
    examDate == null ? null : today.daysUntil(examDate);

class QuestionTotals {
  const QuestionTotals({
    required this.solved,
    required this.correctSolved,
    required this.correct,
  });

  final int solved;

  /// Solved count of the logs that carry a `correct` value.
  final int correctSolved;
  final int correct;

  double? get accuracy => correctSolved == 0 ? null : correct / correctSolved;
}

QuestionTotals _total(Iterable<QuestionLog> logs) {
  var solved = 0;
  var correctSolved = 0;
  var correct = 0;
  for (final l in logs) {
    solved += l.solved;
    if (l.correct != null) {
      correctSolved += l.solved;
      correct += l.correct!;
    }
  }
  return QuestionTotals(
    solved: solved,
    correctSolved: correctSolved,
    correct: correct,
  );
}

QuestionTotals questionsOn(List<QuestionLog> logs, LocalDay day) =>
    _total(logs.where((l) => l.day == day));

/// Totals per course over the inclusive range; empty courses are omitted.
Map<ExamCourse, QuestionTotals> questionsByCourse(
  List<QuestionLog> logs,
  LocalDay from,
  LocalDay to,
) {
  final byCourse = <ExamCourse, List<QuestionLog>>{};
  for (final l in logs) {
    if (l.day.compareTo(from) >= 0 && l.day.compareTo(to) <= 0) {
      (byCourse[l.course] ??= []).add(l);
    }
  }
  return {for (final e in byCourse.entries) e.key: _total(e.value)};
}
