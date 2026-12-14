import 'package:mesk/data/db.dart';
import 'package:mesk/data/exam_repos.dart';
import 'package:mesk/domain/day.dart';
import 'package:mesk/domain/exam/exam_models.dart';
import 'package:mesk/domain/exam/exam_template.dart';

import 'demo_data.dart';

/// Id of the mock exam [seedDemoWithExam] stores.
const fixtureExamId = 'fx-t1';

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
  final exams = [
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
