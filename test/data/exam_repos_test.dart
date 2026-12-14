import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mesk/data/backup.dart';
import 'package:mesk/data/db.dart';
import 'package:mesk/data/exam_repos.dart';
import 'package:mesk/domain/day.dart';
import 'package:mesk/domain/exam/exam_models.dart';
import 'package:mesk/domain/exam/exam_template.dart';
import 'package:mesk/domain/exam/mistakes.dart';
import 'package:mesk/domain/exam/topic_models.dart';

final _t0 = DateTime.utc(2026, 11, 20, 9);
const _day = LocalDay(2026, 11, 20);

MockExam _exam(String id) => MockExam(
  id: id,
  type: ExamTestType.tyt,
  day: _day,
  sections: const [
    SectionResult(
      sectionId: 'tyt-turkce',
      questions: 40,
      correct: 30,
      wrong: 4,
    ),
  ],
  createdAt: _t0,
);

QuestionLog _log(String id, {String? entryId}) => QuestionLog(
  id: id,
  day: _day,
  course: ExamCourse.tarih,
  solved: 20,
  correct: 15,
  entryId: entryId,
  createdAt: _t0,
);

TopicState _topic(String id, {TopicStatus status = TopicStatus.calisildi}) =>
    TopicState(
      id: id,
      course: ExamCourse.tarih,
      status: status,
      createdAt: _t0,
    );

Mistake _mistake(String id, {String note = 'Kurtuluş Savaşı tarihleri'}) =>
    Mistake.create(
      id: id,
      course: ExamCourse.tarih,
      topicId: 'tarih.7',
      note: note,
      source: MistakeSource.deneme,
      createdAt: _t0,
      today: _day,
    );

final _settings = ExamSettings(
  enabled: true,
  examDate: const LocalDay(2027, 6, 19),
  targetTyt: 80,
  links: {ExamCourse.tarih: 's1'},
);

Future<void> _seed(MeskDb db) async {
  await ExamMetaRepo(db).putSettings(_settings);
  await MockExamsRepo(db).put(_exam('x1'));
  await QuestionLogsRepo(db).put(_log('q1', entryId: 'e1'));
}

Map<String, Object?> _rootOf(String json) =>
    jsonDecode(json) as Map<String, Object?>;

Map<String, Object?> _dataOf(String json) =>
    Map<String, Object?>.from(_rootOf(json)['data']! as Map);

String _with(String json, Map<String, Object?> patch, {List<String>? drop}) {
  final root = _rootOf(json);
  final data = _dataOf(json)
    ..addAll(patch)
    ..removeWhere((k, _) => drop?.contains(k) ?? false);
  return jsonEncode({...root, 'data': data});
}

void main() {
  final now = DateTime.utc(2026, 11, 21, 10);
  late MeskDb db;

  setUp(() async => db = await MeskDb.openMemory());
  tearDown(() => db.close());

  test('exam repos round trip', () async {
    final meta = ExamMetaRepo(db);
    expect(await meta.settings(), isNull);
    final seen = <ExamSettings?>[];
    final sub = meta.watchSettings().listen(seen.add);
    await meta.putSettings(_settings);
    await pumpEventQueue();
    await sub.cancel();
    expect(seen.last!.toJson(), _settings.toJson());
    expect((await meta.settings())!.toJson(), _settings.toJson());

    final exams = MockExamsRepo(db);
    await exams.put(_exam('x1'));
    await exams.put(_exam('x2'));
    expect((await exams.all()).map((e) => e.id), unorderedEquals(['x1', 'x2']));

    final logs = QuestionLogsRepo(db);
    await logs.put(_log('q1', entryId: 'e1'));
    await logs.put(_log('q2', entryId: 'e2'));
    await logs.put(_log('q3'));
    await logs.deleteForEntry('e1');
    expect((await logs.all()).map((l) => l.id), unorderedEquals(['q2', 'q3']));
  });

  test('backup includes exam stores', () async {
    await _seed(db);
    final backup = await exportBackup(db, now);
    final fresh = await MeskDb.openMemory('fresh');
    addTearDown(fresh.close);
    await importBackup(fresh, backup);
    expect(
      (await ExamMetaRepo(fresh).settings())!.toJson(),
      _settings.toJson(),
    );
    expect((await MockExamsRepo(fresh).all()).single.id, 'x1');
    expect(
      (await QuestionLogsRepo(fresh).all()).single.toJson(),
      _log('q1', entryId: 'e1').toJson(),
    );
    expect(_dataOf(await exportBackup(fresh, now)), _dataOf(backup));
  });

  test('inspectBackup counts denemes and question logs', () async {
    await _seed(db);
    await QuestionLogsRepo(db).put(_log('q2'));
    final backup = await exportBackup(db, now);
    final summary = inspectBackup(backup);
    expect(summary.hasExam, isTrue);
    expect(summary.mockExams, 1);
    expect(summary.questionLogs, 2);
    expect(summary.examSetUp, isTrue);

    final old = inspectBackup(
      _with(backup, {}, drop: ['examMeta', 'mockExams', 'questionLogs']),
    );
    expect(old.hasExam, isFalse);
    expect(old.mockExams, 0);
    expect(old.questionLogs, 0);
    expect(old.examSetUp, isFalse);
  });

  test('old backup keeps exam data', () async {
    await _seed(db);
    final old = _with(
      await exportBackup(db, now),
      {},
      drop: ['examMeta', 'mockExams', 'questionLogs'],
    );
    await MockExamsRepo(db).put(_exam('x2'));

    await importBackup(db, old);

    expect((await ExamMetaRepo(db).settings())!.toJson(), _settings.toJson());
    expect((await MockExamsRepo(db).all()).map((e) => e.id), hasLength(2));
    expect(await QuestionLogsRepo(db).all(), hasLength(1));
  });

  test('backup with exam stores replaces', () async {
    await _seed(db);
    final backup = _with(await exportBackup(db, now), {'mockExams': []});

    await importBackup(db, backup);

    expect(await MockExamsRepo(db).all(), isEmpty);
    expect(await QuestionLogsRepo(db).all(), hasLength(1));
  });

  test('invalid deneme in backup is rejected', () async {
    await _seed(db);
    final before = await exportBackup(db, now);
    final bad = _exam('bad').toJson();
    final section = (bad['sections']! as List).first as Map;
    section['correct'] = 38;
    section['wrong'] = 5;
    final text = _with(before, {
      'mockExams': [
        {'key': 'bad', 'value': bad},
      ],
    });
    expect(() => inspectBackup(text), throwsA(isA<BackupException>()));
    await expectLater(importBackup(db, text), throwsA(isA<BackupException>()));
    expect(await exportBackup(db, now), before);
  });

  test('invalid exam settings in backup is rejected', () async {
    await _seed(db);
    final text = _with(await exportBackup(db, now), {
      'examMeta': [
        {
          'key': 'settings',
          'value': {'enabled': 'yes'},
        },
      ],
    });
    expect(() => inspectBackup(text), throwsA(isA<BackupException>()));
  });

  test('topic state and mistake repos round trip', () async {
    final topics = TopicStatesRepo(db);
    final seen = <List<TopicState>>[];
    final sub = topics.watchAll().listen(seen.add);
    await topics.put(_topic('tarih.7'));
    await pumpEventQueue();
    await sub.cancel();
    expect(seen.last.single.id, 'tarih.7');

    final mistakes = MistakesRepo(db);
    await mistakes.put(_mistake('m1'));
    expect((await mistakes.get('m1'))!.toJson(), _mistake('m1').toJson());
    await mistakes.delete('m1');
    expect(await mistakes.get('m1'), isNull);
  });

  Future<void> seedPhase2(MeskDb d) async {
    await TopicStatesRepo(d).put(_topic('tarih.7'));
    await MistakesRepo(d).put(_mistake('m1'));
  }

  test('backup includes topic states and mistakes', () async {
    await seedPhase2(db);
    final backup = await exportBackup(db, now);
    final fresh = await MeskDb.openMemory('fresh2');
    addTearDown(fresh.close);
    await importBackup(fresh, backup);
    expect((await TopicStatesRepo(fresh).all()).single.id, 'tarih.7');
    expect(
      (await MistakesRepo(fresh).all()).single.toJson(),
      _mistake('m1').toJson(),
    );
    final summary = inspectBackup(backup);
    expect(summary.mistakes, 1);
  });

  test('v1.7 backup keeps topics and mistakes, replaces exam stores', () async {
    await _seed(db);
    await seedPhase2(db);
    final v17 = _with(
      await exportBackup(db, now),
      {'mockExams': []},
      drop: ['topicStates', 'mistakes'],
    );
    await MistakesRepo(db).put(_mistake('m2'));

    await importBackup(db, v17);

    expect(await TopicStatesRepo(db).all(), hasLength(1));
    expect(
      (await MistakesRepo(db).all()).map((m) => m.id),
      unorderedEquals(['m1', 'm2']),
    );
    expect(await MockExamsRepo(db).all(), isEmpty);
    expect(inspectBackup(v17).mistakes, 0);
  });

  test('v1.8 backup replaces mistakes', () async {
    await seedPhase2(db);
    final backup = _with(await exportBackup(db, now), {'mistakes': []});
    await importBackup(db, backup);
    expect(await MistakesRepo(db).all(), isEmpty);
    expect(await TopicStatesRepo(db).all(), hasLength(1));
  });

  test('invalid mistake in backup is rejected', () async {
    await seedPhase2(db);
    final before = await exportBackup(db, now);
    final bad = _mistake('bad').toJson()..['note'] = 'x' * 300;
    final text = _with(before, {
      'mistakes': [
        {'key': 'bad', 'value': bad},
      ],
    });
    expect(() => inspectBackup(text), throwsA(isA<BackupException>()));
    await expectLater(importBackup(db, text), throwsA(isA<BackupException>()));
    expect(await exportBackup(db, now), before);
  });
}
