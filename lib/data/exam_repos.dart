import 'package:sembast/sembast.dart';

import '../domain/exam/exam_models.dart';
import '../domain/exam/mistakes.dart';
import '../domain/exam/topic_models.dart';
import 'db.dart';

/// The exam settings (null until setup is saved).
class ExamMetaRepo {
  ExamMetaRepo(this.db);

  final MeskDb db;

  static const settingsKey = 'settings';

  RecordRef<String, Map<String, Object?>> get _ref =>
      MeskDb.examMeta.record(settingsKey);

  ExamSettings? _settings(Map<String, Object?>? v) =>
      v == null ? null : ExamSettings.fromJson(Map<String, Object?>.from(v));

  Future<ExamSettings?> settings({DatabaseClient? txn}) async =>
      _settings(await _ref.get(txn ?? db.database));

  Stream<ExamSettings?> watchSettings() =>
      _ref.onSnapshot(db.database).map((s) => _settings(s?.value));

  Future<void> putSettings(ExamSettings s, {DatabaseClient? txn}) async {
    await _ref.put(txn ?? db.database, s.toJson());
  }
}

class MockExamsRepo extends JsonRepo<MockExam> {
  MockExamsRepo(MeskDb db) : super(db, MeskDb.mockExams);

  @override
  MockExam fromJson(Map<String, Object?> json) => MockExam.fromJson(json);
  @override
  Map<String, Object?> toJson(MockExam value) => value.toJson();
  @override
  String keyOf(MockExam value) => value.id;
}

class QuestionLogsRepo extends JsonRepo<QuestionLog> {
  QuestionLogsRepo(MeskDb db) : super(db, MeskDb.questionLogs);

  @override
  QuestionLog fromJson(Map<String, Object?> json) => QuestionLog.fromJson(json);
  @override
  Map<String, Object?> toJson(QuestionLog value) => value.toJson();
  @override
  String keyOf(QuestionLog value) => value.id;

  Future<void> deleteForEntry(String entryId, {DatabaseClient? txn}) async {
    await store.delete(
      txn ?? db.database,
      finder: Finder(filter: Filter.equals('entryId', entryId)),
    );
  }
}

class TopicStatesRepo extends JsonRepo<TopicState> {
  TopicStatesRepo(MeskDb db) : super(db, MeskDb.topicStates);

  @override
  TopicState fromJson(Map<String, Object?> json) => TopicState.fromJson(json);
  @override
  Map<String, Object?> toJson(TopicState value) => value.toJson();
  @override
  String keyOf(TopicState value) => value.id;
}

class MistakesRepo extends JsonRepo<Mistake> {
  MistakesRepo(MeskDb db) : super(db, MeskDb.mistakes);

  @override
  Mistake fromJson(Map<String, Object?> json) => Mistake.fromJson(json);
  @override
  Map<String, Object?> toJson(Mistake value) => value.toJson();
  @override
  String keyOf(Mistake value) => value.id;
}
