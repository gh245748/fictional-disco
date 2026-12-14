import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/widgets.dart';
import 'package:mesk/data/db.dart';
import 'package:mesk/data/exam_repos.dart';
import 'package:mesk/domain/day.dart';
import 'package:mesk/domain/exam/exam_models.dart';
import 'package:mesk/domain/exam/exam_template.dart';

import 'demo_data.dart';

/// Id of the mock exam [seedDemoWithExam] stores.
const fixtureExamId = 'fx-t1';

/// Id of the branch (brans) mock exam [seedDemoWithExam] stores.
const fixtureBransId = 'fx-b1';

/// The demo data, with exam mode on (dated, with targets), four TYT / AYT
/// mock exams, a branch exam and a few question logs: every exam screen has
/// something to draw.
Future<void> seedDemoWithExam(MeskDb db) async {
  await seedDemo(db);
  await ExamMetaRepo(db).putSettings(
    const ExamSettings(
      enabled: true,
      examDate: LocalDay(2027, 5, 27),
      targetTyt: 90,
      targetAyt: 60,
    ),
  );
  MockExam exam(String id, LocalDay day, ExamTestType type, int c, int w) =>
      MockExam(
        id: id,
        type: type,
        day: day,
        name: 'Deneme $id',
        sections: [
          SectionResult(
            sectionId: type == ExamTestType.tyt ? 'tyt-turkce' : 'ayt-sos2',
            questions: 40,
            correct: c,
            wrong: w,
          ),
        ],
        createdAt: DateTime.utc(day.year, day.month, day.day, 12),
      );
  final brans = MockExam(
    id: fixtureBransId,
    type: ExamTestType.brans,
    day: const LocalDay(2026, 11, 12),
    name: 'Tarih denemesi',
    sections: const [],
    course: ExamCourse.tarih,
    result: const CourseResult(questions: 20, correct: 12, wrong: 4),
    createdAt: DateTime.utc(2026, 11, 12, 12),
  );
  final exams = [
    brans,
    exam(fixtureExamId, const LocalDay(2026, 11, 7), ExamTestType.tyt, 30, 6),
    exam('fx-t2', const LocalDay(2026, 11, 14), ExamTestType.tyt, 32, 4),
    exam('fx-t3', const LocalDay(2026, 11, 20), ExamTestType.tyt, 34, 2),
    exam('fx-a1', const LocalDay(2026, 11, 15), ExamTestType.ayt, 28, 8),
  ];
  for (final e in exams) {
    await MockExamsRepo(db).put(e);
  }
  const days = [LocalDay(2026, 11, 21), LocalDay(2026, 11, 18)];
  for (var i = 0; i < days.length; i++) {
    await QuestionLogsRepo(db).put(
      QuestionLog(
        id: 'fx-q$i',
        day: days[i],
        course: i == 0 ? ExamCourse.tarih : ExamCourse.felsefe,
        solved: 40 + i * 10,
        correct: 30 + i * 5,
        createdAt: DateTime.utc(2026, 11, 21 - i * 3, 12),
      ),
    );
  }
}

Finder _key(String k) => find.byKey(ValueKey(k));

/// The exam routes the coverage tests open, each with a finder that only
/// matches once the screen has drawn its content (not a loading body).
final Map<String, Finder> examRouteAnchors = {
  '/bugun': _key('exam-today-card'),
  '/sinav': find.text("YKS'ye 187 gün"),
  '/sinav/kurulum': _key('exam-save'),
  '/sinav/deneme/yeni?tur=tyt': _key('deneme-total'),
  '/sinav/deneme/yeni?tur=ayt': _key('deneme-total'),
  '/sinav/deneme/yeni?tur=brans': _key('brans-q'),
  '/sinav/deneme/$fixtureExamId': _key('deneme-edit'),
  '/sinav/deneme/$fixtureExamId/duzenle': _key('deneme-total'),
  '/sinav/deneme/$fixtureBransId/duzenle': _key('brans-q'),
  '/sinav/denemeler': find.text('Deneme fx-t3'),
  '/sinav/soru/yeni': _key('q-save'),
};
