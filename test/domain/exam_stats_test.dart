import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:mesk/domain/day.dart';
import 'package:mesk/domain/exam/exam_models.dart';
import 'package:mesk/domain/exam/exam_stats.dart';
import 'package:mesk/domain/exam/exam_template.dart';

const _d = LocalDay(2027, 1, 1);

int _n = 0;

/// A TYT exam whose net is exactly [net] (net must be a whole number).
MockExam _tyt(LocalDay day, int net, {ExamTestType type = ExamTestType.tyt}) =>
    MockExam(
      id: 'e${_n++}',
      type: type,
      day: day,
      sections: [
        SectionResult(
          sectionId: type == ExamTestType.tyt ? 'tyt-turkce' : 'ayt-sos2',
          questions: 120,
          correct: net,
          wrong: 0,
        ),
      ],
      createdAt: DateTime.utc(2027, 1, 1).add(Duration(minutes: _n)),
    );

MockExam _brans(LocalDay day) => MockExam(
  id: 'b${_n++}',
  type: ExamTestType.brans,
  day: day,
  sections: const [],
  course: ExamCourse.tarih,
  result: const CourseResult(questions: 20, correct: 12, wrong: 4),
  createdAt: DateTime.utc(2027, 1, 1),
);

QuestionLog _log(LocalDay day, ExamCourse c, int solved, [int? correct]) =>
    QuestionLog(
      id: 'q${_n++}',
      day: day,
      course: c,
      solved: solved,
      correct: correct,
      createdAt: DateTime.utc(2027, 1, 1),
    );

void main() {
  group('summary', () {
    test('ignores other types and brans', () {
      final exams = [
        _tyt(_d, 60),
        _tyt(_d.addDays(2), 70),
        _tyt(_d.addDays(4), 65),
        _tyt(_d.addDays(9), 90, type: ExamTestType.ayt),
        _brans(_d.addDays(10)),
      ];
      final s = summarize(exams, ExamTestType.tyt);
      expect(s.count, 3);
      expect(s.best, 70);
      expect(s.latest!.day, _d.addDays(4));
      expect(s.lastFiveAverage, closeTo(65, 1e-9));
    });

    test('lastFiveAverage uses the latest five by day', () {
      final exams = [
        for (var i = 0; i < 6; i++) _tyt(_d.addDays(i), i == 0 ? 10 : 50 + i),
      ];
      final s = summarize(exams, ExamTestType.tyt);
      expect(s.count, 6);
      expect(s.lastFiveAverage, closeTo((51 + 52 + 53 + 54 + 55) / 5, 1e-9));
    });

    test('empty gives nulls', () {
      final s = summarize(const [], ExamTestType.tyt);
      expect(s.count, 0);
      expect(s.best, isNull);
      expect(s.lastFiveAverage, isNull);
      expect(s.latest, isNull);
    });

    test('latestOf breaks day ties by createdAt', () {
      final a = _tyt(_d, 50);
      final b = _tyt(_d, 60);
      expect(latestOf([b, a], ExamTestType.tyt), same(b));
      expect(latestOf(const [], ExamTestType.tyt), isNull);
    });
  });

  group('projection', () {
    NetProjection? project(
      List<MockExam> exams, {
      LocalDay? examDate,
      LocalDay? today,
    }) => projectNet(
      exams: exams,
      type: ExamTestType.tyt,
      today: today ?? _d.addDays(14),
      examDate: examDate ?? _d.addDays(28),
      maxNet: 120,
    );

    test('on a straight line', () {
      final p = project([
        _tyt(_d, 50),
        _tyt(_d.addDays(7), 55),
        _tyt(_d.addDays(14), 60),
      ])!;
      expect(p.point, closeTo(70, 1e-9));
      expect(p.low, closeTo(67, 1e-9));
      expect(p.high, closeTo(73, 1e-9));
    });

    test('noisy data widens the range by 1.5 sd', () {
      final p = projectNet(
        exams: [
          _tyt(_d, 40),
          _tyt(_d.addDays(1), 60),
          _tyt(_d.addDays(2), 40),
          _tyt(_d.addDays(3), 60),
        ],
        type: ExamTestType.tyt,
        today: _d.addDays(3),
        examDate: _d.addDays(3),
        maxNet: 120,
      )!;
      // Fit: slope 4, point 56 at x = 3; SSres 320, sd sqrt(160).
      final half = 1.5 * sqrt(160);
      expect(p.point, closeTo(56, 1e-9));
      expect(p.low, closeTo(56 - half, 1e-9));
      expect(p.high, closeTo(56 + half, 1e-9));
    });

    test('needs 3 exams on 2 days', () {
      expect(project([_tyt(_d, 50), _tyt(_d.addDays(7), 55)]), isNull);
      expect(
        project([_tyt(_d, 50), _tyt(_d, 55), _tyt(_d, 60)], today: _d),
        isNull,
      );
    });

    test('hidden when date unset or past', () {
      final exams = [
        _tyt(_d, 50),
        _tyt(_d.addDays(7), 55),
        _tyt(_d.addDays(14), 60),
      ];
      expect(
        projectNet(
          exams: exams,
          type: ExamTestType.tyt,
          today: _d.addDays(14),
          examDate: null,
          maxNet: 120,
        ),
        isNull,
      );
      expect(project(exams, examDate: _d.addDays(13)), isNull);
    });

    test('clamps', () {
      final p = project([
        _tyt(_d, 50),
        _tyt(_d.addDays(7), 80),
        _tyt(_d.addDays(14), 110),
      ])!;
      expect(p.point, 120);
      expect(p.high, 120);
      expect(p.low, lessThanOrEqualTo(120));
      final down = project([
        _tyt(_d, 30),
        _tyt(_d.addDays(7), 15),
        _tyt(_d.addDays(14), 0),
      ])!;
      expect(down.point, 0);
      expect(down.low, 0);
    });

    test('window ignores exams older than 90 days', () {
      final today = _d.addDays(100);
      // 91 days before today is outside; the other three form a line.
      final p = project(
        [
          _tyt(today.addDays(-91), 5),
          _tyt(today.addDays(-14), 50),
          _tyt(today.addDays(-7), 55),
          _tyt(today, 60),
        ],
        today: today,
        examDate: today.addDays(14),
      )!;
      expect(p.point, closeTo(70, 1e-9));
      // Exactly 90 days back is inside.
      expect(
        project(
          [
            _tyt(today.addDays(-90), 50),
            _tyt(today.addDays(-45), 55),
            _tyt(today, 60),
          ],
          today: today,
          examDate: today.addDays(14),
        ),
        isNotNull,
      );
    });

    test('ignores other types', () {
      expect(
        project([
          _tyt(_d, 50),
          _tyt(_d.addDays(7), 55),
          _tyt(_d.addDays(14), 60, type: ExamTestType.ayt),
        ]),
        isNull,
      );
    });
  });

  test('days to exam', () {
    const today = LocalDay(2027, 6, 10);
    expect(daysToExam(today, const LocalDay(2027, 6, 19)), 9);
    expect(daysToExam(today, today), 0);
    expect(daysToExam(today, const LocalDay(2027, 6, 9)), -1);
    expect(daysToExam(today, null), isNull);
  });

  group('questions', () {
    test('day totals', () {
      final logs = [
        _log(_d, ExamCourse.tarih, 40, 30),
        _log(_d, ExamCourse.tarih, 20),
        _log(_d, ExamCourse.felsefe, 25, 20),
        _log(_d.addDays(1), ExamCourse.tarih, 99, 99),
      ];
      final t = questionsOn(logs, _d);
      expect(t.solved, 85);
      expect(t.correctSolved, 65);
      expect(t.correct, 50);
      expect(t.accuracy, closeTo(50 / 65, 1e-9));
    });

    test('no correct values gives null accuracy', () {
      final t = questionsOn([_log(_d, ExamCourse.tarih, 10)], _d);
      expect(t.solved, 10);
      expect(t.accuracy, isNull);
      expect(questionsOn(const [], _d).solved, 0);
    });

    test('by course over an inclusive range', () {
      final logs = [
        _log(_d, ExamCourse.tarih, 10, 8),
        _log(_d.addDays(6), ExamCourse.tarih, 5, 5),
        _log(_d.addDays(3), ExamCourse.din, 7),
        _log(_d.addDays(7), ExamCourse.fizik, 9),
        _log(_d.addDays(-1), ExamCourse.kimya, 9),
      ];
      final m = questionsByCourse(logs, _d, _d.addDays(6));
      expect(m.keys.toSet(), {ExamCourse.tarih, ExamCourse.din});
      expect(m[ExamCourse.tarih]!.solved, 15);
      expect(m[ExamCourse.tarih]!.correct, 13);
      expect(m[ExamCourse.din]!.accuracy, isNull);
    });
  });
}
