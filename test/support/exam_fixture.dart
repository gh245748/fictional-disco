import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/widgets.dart';
import 'package:mesk/data/db.dart';
import 'package:mesk/data/exam_repos.dart';
import 'package:mesk/domain/day.dart';
import 'package:mesk/domain/exam/exam_models.dart';
import 'package:mesk/domain/exam/exam_template.dart';
import 'package:mesk/domain/exam/mistakes.dart';
import 'package:mesk/domain/exam/topic_models.dart';
import 'package:mesk/features/sinav/mistakes_controller.dart';

import 'demo_data.dart';

/// Id of the mock exam [seedDemoWithExam] stores.
const fixtureExamId = 'fx-t1';

/// Id of the branch (brans) mock exam [seedDemoWithExam] stores.
const fixtureBransId = 'fx-b1';

/// Id of the mistake due today that [seedDemoWithExam] stores.
const fixtureMistakeId = 'fx-m1';

/// Name of the custom Tarih topic [seedDemoWithExam] stores.
const fixtureTopicName = 'Kurtuluş Savaşı Cepheleri';

/// The demo data, with exam mode on (dated, with targets), four TYT / AYT
/// mock exams, a branch exam and a few question logs: every exam screen has
/// something to draw.
Future<void> seedDemoWithExam(MeskDb db) async {
  await seedDemo(db);
  await ExamMetaRepo(db).putSettings(
    ExamSettings(
      enabled: true,
      examDate: const LocalDay(2027, 5, 27),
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

  // Topic edits through the controller; the demo day is 2026-11-21.
  final topics = MistakesController(db, demoClock());
  await topics.setTopicStatus('tarih.7', ExamCourse.tarih, TopicStatus.oturdu);
  await topics.setTopicStatus(
    'tarih.8',
    ExamCourse.tarih,
    TopicStatus.tekrarLazim,
  );
  await topics.setTopicStatus(
    'edebiyat.3',
    ExamCourse.edebiyat,
    TopicStatus.calisildi,
  );
  await topics.addCustomTopic(ExamCourse.tarih, fixtureTopicName);
  // One mistake due today, one overdue, one due tomorrow.
  Mistake mistake(String id, LocalDay created, String note, String? topic) =>
      Mistake.create(
        id: id,
        course: ExamCourse.tarih,
        topicId: topic,
        note: note,
        source: MistakeSource.kitap,
        createdAt: DateTime.utc(created.year, created.month, created.day, 12),
        today: created,
      );
  for (final m in [
    mistake(
      fixtureMistakeId,
      const LocalDay(2026, 11, 20),
      'Tanzimat',
      'tarih.8',
    ),
    mistake('fx-m2', const LocalDay(2026, 11, 15), 'Lozan maddeleri', null),
    mistake('fx-m3', const LocalDay(2026, 11, 21), 'Mondros tarihi', 'tarih.7'),
  ]) {
    await MistakesRepo(db).put(m);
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
  '/sinav/konular': _key('konu-total'),
  '/sinav/konular/tarih': _key('konu-tarih.1'),
  '/sinav/yanlislar': _key('mistake-$fixtureMistakeId'),
  '/sinav/yanlis/yeni': _key('y-save'),
  '/sinav/yanlis/$fixtureMistakeId': _key('y-delete'),
};
