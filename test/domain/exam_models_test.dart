import 'package:flutter_test/flutter_test.dart';
import 'package:mesk/domain/day.dart';
import 'package:mesk/domain/exam/exam_models.dart';
import 'package:mesk/domain/exam/exam_template.dart';
import 'package:mesk/domain/exam/net.dart';

SectionResult sec(String id, int q, int c, int w) =>
    SectionResult(sectionId: id, questions: q, correct: c, wrong: w);

void main() {
  test('soz template counts', () {
    final tyt = sectionsFor(ExamTestType.tyt);
    expect(tyt.map((s) => s.questions), [40, 20, 40, 20]);
    expect(tyt.map((s) => s.id), [
      'tyt-turkce',
      'tyt-sosyal',
      'tyt-matematik',
      'tyt-fen',
    ]);
    final ayt = sectionsFor(ExamTestType.ayt);
    expect(ayt.map((s) => s.questions), [40, 40]);
    expect(ayt.map((s) => s.id), ['ayt-edeb-sos1', 'ayt-sos2']);
    expect(maxNetFor(ExamTestType.tyt), 120);
    expect(maxNetFor(ExamTestType.ayt), 80);
    final over = sectionsFor(ExamTestType.tyt, overrides: {'tyt-fen.fizik': 8});
    expect(over.firstWhere((s) => s.id == 'tyt-fen').questions, 21);
    expect(maxNetFor(ExamTestType.tyt, overrides: {'tyt-fen.fizik': 8}), 121);
    expect(sozSections().length, 6);
    expect(ExamCourse.din.label, 'Din Kültürü');
  });

  test('net math', () {
    expect(examNet(30, 8), 28.0);
    expect(examNet(0, 3), -0.75);
    expect(formatNet(72.25), '72,25');
    expect(formatNet(-1.5), '-1,50');
    expect(formatNet(0), '0,00');
    expect(formatNet(-0.0), '0,00');
  });

  test('section validation', () {
    expect(
      () => SectionResult.fromJson({
        'sectionId': 'tyt-turkce',
        'questions': 40,
        'correct': 30,
        'wrong': 11,
      }),
      throwsFormatException,
    );
    expect(
      () => SectionResult.fromJson({
        'sectionId': 'tyt-sosyal',
        'questions': 20,
        'correct': 10,
        'wrong': 2,
        'split': {
          'tarih': {'questions': 5, 'correct': 3, 'wrong': 1},
          'cografya': {'questions': 5, 'correct': 3, 'wrong': 0},
        },
      }),
      throwsFormatException,
    );
    final ok = SectionResult.fromJson({
      'sectionId': 'tyt-sosyal',
      'questions': 10,
      'correct': 6,
      'wrong': 1,
      'split': {
        'tarih': {'questions': 5, 'correct': 3, 'wrong': 1},
        'cografya': {'questions': 5, 'correct': 3, 'wrong': 0},
      },
    });
    final back = SectionResult.fromJson(ok.toJson());
    expect(back.split![ExamCourse.tarih]!.wrong, 1);
    expect(back.correct, 6);
    expect(back.blank, 3);
    expect(back.net, closeTo(5.75, 1e-9));
  });

  MockExam tyt() => MockExam(
    id: 'm1',
    type: ExamTestType.tyt,
    day: const LocalDay(2026, 12, 14),
    name: 'Deneme 1',
    sections: [
      sec('tyt-turkce', 40, 30, 8),
      sec('tyt-sosyal', 20, 10, 4),
      sec('tyt-matematik', 40, 20, 0),
      sec('tyt-fen', 20, 5, 4),
    ],
    createdAt: DateTime.utc(2026, 12, 14, 10),
  );

  test('mock exam round trip', () {
    final m = tyt();
    final back = MockExam.fromJson(m.toJson());
    expect(back.id, 'm1');
    expect(back.day, const LocalDay(2026, 12, 14));
    expect(back.name, 'Deneme 1');
    expect(back.sections.length, 4);
    expect(back.net, closeTo(28 + 9 + 20 + 4, 1e-9));
    expect(back.net, m.net);

    final b = MockExam(
      id: 'b1',
      type: ExamTestType.brans,
      day: const LocalDay(2026, 12, 14),
      sections: const [],
      course: ExamCourse.tarih,
      result: const CourseResult(questions: 20, correct: 12, wrong: 4),
      createdAt: DateTime.utc(2026, 12, 14),
    );
    expect(b.net, 11.0);
    final bb = MockExam.fromJson(b.toJson());
    expect(bb.course, ExamCourse.tarih);
    expect(bb.net, 11.0);
    expect(bb.result!.blank, 4);
    final invalid = b.toJson();
    (invalid['result']! as Map)['questions'] = 15;
    expect(() => MockExam.fromJson(invalid), throwsFormatException);

    final bad = b.toJson()..['sections'] = [sec('tyt-fen', 20, 1, 1).toJson()];
    expect(() => MockExam.fromJson(bad), throwsFormatException);
    final noSections = tyt().toJson()..['sections'] = <Object?>[];
    expect(() => MockExam.fromJson(noSections), throwsFormatException);
  });

  test('settings', () {
    final s = ExamSettings(
      enabled: true,
      field: ExamField.soz,
      examDate: const LocalDay(2027, 6, 20),
      targetTyt: 90.5,
      links: {ExamCourse.tarih: 's1', ExamCourse.felsefe: 's2'},
      countOverrides: {'tyt-fen.fizik': 8},
    );
    final back = ExamSettings.fromJson(s.toJson());
    expect(back.enabled, isTrue);
    expect(back.examDate, const LocalDay(2027, 6, 20));
    expect(back.targetTyt, 90.5);
    expect(back.targetAyt, isNull);
    expect(back.links, {ExamCourse.tarih: 's1', ExamCourse.felsefe: 's2'});
    expect(back.countOverrides, {'tyt-fen.fizik': 8});
    expect(back.courseForSkill('s1'), ExamCourse.tarih);
    expect(back.courseForSkill('zzz'), isNull);
    expect(s.copyWith(examDate: null).examDate, isNull);
    expect(s.copyWith(enabled: false).examDate, isNotNull);

    final dup = s.toJson()..['links'] = {'tarih': 's1', 'din': 's1'};
    expect(() => ExamSettings.fromJson(dup), throwsFormatException);
  });

  test('settings ranges: counts 1..99, TYT target 0..120, AYT 0..80', () {
    final good = ExamSettings(
      targetTyt: 0,
      targetAyt: 80,
      countOverrides: const {'tyt-fen.fizik': 1, 'tyt-turkce.turkce': 99},
    );
    expect(ExamSettings.fromJson(good.toJson()).targetAyt, 80);
    expect(ExamSettings(targetTyt: 120).targetTyt, 120);

    Map<String, Object?> json(String k, Object? v) => good.toJson()..[k] = v;
    for (final (k, v) in [
      ('countOverrides', {'tyt-fen.fizik': 0}),
      ('countOverrides', {'tyt-fen.fizik': 100}),
      ('countOverrides', {'tyt-fen.fizik': -3}),
      ('targetTyt', 120.5),
      ('targetTyt', -1),
      ('targetAyt', 81),
      ('targetAyt', -0.25),
    ]) {
      expect(
        () => ExamSettings.fromJson(json(k, v)),
        throwsFormatException,
        reason: '$k=$v',
      );
    }

    expect(
      () => ExamSettings(countOverrides: const {'tyt-fen.fizik': 0}),
      throwsFormatException,
    );
    expect(() => ExamSettings(targetTyt: 121), throwsFormatException);
    expect(() => ExamSettings(targetAyt: 80.5), throwsFormatException);
    expect(() => good.copyWith(targetAyt: -1.0), throwsFormatException);
  });

  test('question log', () {
    QuestionLog mk(int solved, int? correct) => QuestionLog(
      id: 'q',
      day: const LocalDay(2026, 12, 14),
      course: ExamCourse.tarih,
      solved: solved,
      correct: correct,
      createdAt: DateTime.utc(2026, 12, 14),
    );
    final j = mk(20, 15).toJson();
    expect(QuestionLog.fromJson(j).correct, 15);
    expect(QuestionLog.fromJson(mk(20, null).toJson()).correct, isNull);
    expect(QuestionLog.fromJson(j).entryId, isNull);
    expect(
      () => QuestionLog.fromJson(mk(20, 15).toJson()..['correct'] = 21),
      throwsFormatException,
    );
    expect(
      () => QuestionLog.fromJson(mk(20, 15).toJson()..['solved'] = 0),
      throwsFormatException,
    );
    expect(
      () => QuestionLog.fromJson(mk(20, 15).toJson()..['correct'] = -1),
      throwsFormatException,
    );
  });

  group('fromJson malformed input throws FormatException', () {
    final course = {'questions': 5, 'correct': 3, 'wrong': 1};
    final section = {
      'sectionId': 'tyt-turkce',
      'questions': 40,
      'correct': 30,
      'wrong': 8,
    };
    final exam = tyt().toJson();
    final settings = ExamSettings(
      enabled: true,
      examDate: const LocalDay(2027, 6, 20),
      links: {ExamCourse.tarih: 's1'},
    ).toJson();
    final log = QuestionLog(
      id: 'q',
      day: const LocalDay(2026, 12, 14),
      course: ExamCourse.tarih,
      solved: 5,
      correct: 3,
      createdAt: DateTime.utc(2026, 12, 14),
    ).toJson();

    void bad(
      String what,
      Map<String, Object?> good,
      void Function(Map<String, Object?>) parse,
      Map<String, Object?> mutations, {
      List<String> missing = const [],
    }) {
      mutations.forEach((k, v) {
        test('$what $k=$v', () {
          final j = Map<String, Object?>.of(good)..[k] = v;
          expect(() => parse(j), throwsFormatException);
        });
      });
      for (final k in missing) {
        test('$what missing $k', () {
          final j = Map<String, Object?>.of(good)..remove(k);
          expect(() => parse(j), throwsFormatException);
        });
      }
    }

    bad(
      'course',
      course,
      CourseResult.fromJson,
      {'questions': '5', 'correct': null, 'wrong': 1.5},
      missing: ['questions', 'correct', 'wrong'],
    );
    bad(
      'section',
      section,
      SectionResult.fromJson,
      {'sectionId': 5, 'questions': 'x', 'split': 'nope'},
      missing: ['sectionId', 'questions'],
    );
    bad(
      'exam',
      exam,
      MockExam.fromJson,
      {
        'id': 5,
        'day': 'garbage',
        'name': 3,
        'sections': 'x',
        'createdAt': 'garbage',
        'type': 'zzz',
      },
      missing: ['id', 'day', 'createdAt', 'type'],
    );
    bad('exam day', exam, MockExam.fromJson, {'day': 20261214});
    bad('exam createdAt', exam, MockExam.fromJson, {'createdAt': 5});
    bad('settings', settings, ExamSettings.fromJson, {
      'enabled': 'yes',
      'examDate': 'garbage',
      'targetTyt': 'x',
      'targetAyt': true,
      'links': {'tarih': 5},
      'countOverrides': {'a.b': 'x'},
      'field': 'zzz',
    });
    bad(
      'log',
      log,
      QuestionLog.fromJson,
      {
        'id': 5,
        'day': 'garbage',
        'solved': '5',
        'entryId': 7,
        'createdAt': null,
      },
      missing: ['id', 'day', 'solved', 'createdAt', 'course'],
    );
  });

  test('exam settings reminder fields', () {
    final v17 = ExamSettings.fromJson({'enabled': true, 'field': 'soz'});
    expect(v17.reviewRemindersOn, isTrue);
    expect(v17.reviewReminderMinute, 1200);
    expect(ExamSettings().reviewReminderMinute, 1200);
    final s = ExamSettings(reviewRemindersOn: false, reviewReminderMinute: 450);
    final back = ExamSettings.fromJson(s.toJson());
    expect(back.reviewRemindersOn, isFalse);
    expect(back.reviewReminderMinute, 450);
    final c = s.copyWith(reviewRemindersOn: true, reviewReminderMinute: 0);
    expect(c.reviewRemindersOn, isTrue);
    expect(c.reviewReminderMinute, 0);
    expect(ExamSettings(reviewReminderMinute: 1439).reviewReminderMinute, 1439);
    expect(
      () => ExamSettings(reviewReminderMinute: 1440),
      throwsFormatException,
    );
    expect(() => ExamSettings(reviewReminderMinute: -1), throwsFormatException);
    expect(
      () => ExamSettings.fromJson({'reviewReminderMinute': 1440}),
      throwsFormatException,
    );
    expect(
      () => ExamSettings.fromJson({'reviewRemindersOn': 'yes'}),
      throwsFormatException,
    );
  });
}
