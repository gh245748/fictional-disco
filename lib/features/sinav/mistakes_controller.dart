import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sembast/sembast.dart' show DatabaseClient;

import '../../app/providers.dart';
import '../../data/db.dart';
import '../../data/exam_repos.dart';
import '../../data/kv_repo.dart';
import '../../domain/day.dart';
import '../../domain/exam/exam_template.dart';
import '../../domain/exam/mistakes.dart';
import '../../domain/exam/topic_models.dart';
import '../../domain/models.dart' show newId;

/// Writes the mistake notebook and the topic map.
///
/// A change that touches both a mistake and a topic runs in one transaction.
class MistakesController {
  MistakesController(this.db, this.clock)
    : _topics = TopicStatesRepo(db),
      _mistakes = MistakesRepo(db);

  final MeskDb db;
  final Clock clock;
  final TopicStatesRepo _topics;
  final MistakesRepo _mistakes;

  Future<LocalDay> _today(DatabaseClient txn) async =>
      todayOf(clock, (await KvRepo(db).settings(txn: txn)).dayStartHour);

  /// Logs a mistake. A note outside 1..280 characters (trimmed) throws
  /// [FormatException].
  Future<Mistake> add({
    required ExamCourse course,
    String? topicId,
    required String note,
    required MistakeSource source,
  }) => db.database.transaction((txn) async {
    final m = Mistake.create(
      id: newId(),
      course: course,
      topicId: topicId,
      note: note.trim(),
      source: source,
      createdAt: clock.nowUtc(),
      today: await _today(txn),
    );
    await _mistakes.put(m, txn: txn);
    await _demoteOturdu(topicId, course, txn);
    return m;
  });

  Future<void> update(Mistake m) => db.database.transaction((txn) async {
    final old = await _mistakes.get(m.id, txn: txn);
    final edited = m.copyWith(note: m.note.trim());
    await _mistakes.put(edited, txn: txn);
    if (old?.topicId != edited.topicId) {
      await _demoteOturdu(edited.topicId, edited.course, txn);
    }
  });

  Future<void> delete(String id) => _mistakes.delete(id);

  Future<Mistake> reviewed(String id) => _move(id, (m, d) => m.reviewed(d));

  Future<Mistake> failed(String id) => _move(id, (m, d) => m.failed(d));

  Future<Mistake> _move(String id, Mistake Function(Mistake, LocalDay) f) =>
      db.database.transaction((txn) async {
        final m = await _mistakes.get(id, txn: txn);
        if (m == null) throw StateError('No mistake $id');
        final next = f(m, await _today(txn));
        await _mistakes.put(next, txn: txn);
        return next;
      });

  /// An "oturdu" topic with a new mistake needs another look.
  Future<void> _demoteOturdu(
    String? topicId,
    ExamCourse course,
    DatabaseClient txn,
  ) async {
    if (topicId == null) return;
    final s = await _topics.get(topicId, txn: txn);
    if (s != null && s.status == TopicStatus.oturdu) {
      await _topics.put(_with(s, status: TopicStatus.tekrarLazim), txn: txn);
    }
  }

  Future<void> setTopicStatus(
    String topicId,
    ExamCourse course,
    TopicStatus s,
  ) => _edit(topicId, course, (t) => _with(t, status: s));

  /// Throws [FormatException] for a blank [name].
  Future<void> renameTopic(
    String topicId,
    ExamCourse course,
    String name,
  ) async {
    final n = name.trim();
    if (n.isEmpty) throw FormatException('Invalid topic name', name);
    await _edit(topicId, course, (t) => _with(t, name: n));
  }

  Future<void> setTopicHidden(String topicId, ExamCourse course, bool hidden) =>
      _edit(topicId, course, (t) => _with(t, hidden: hidden));

  Future<TopicState> addCustomTopic(ExamCourse course, String name) async {
    final n = name.trim();
    if (n.isEmpty) throw FormatException('Invalid topic name', name);
    final at = clock.nowUtc();
    final s = TopicState(
      id: '${course.name}.c${at.microsecondsSinceEpoch}',
      course: course,
      createdAt: at,
      name: n,
      custom: true,
    );
    await _topics.put(s);
    return s;
  }

  Future<void> _edit(
    String topicId,
    ExamCourse course,
    TopicState Function(TopicState) f,
  ) => db.database.transaction((txn) async {
    final s =
        await _topics.get(topicId, txn: txn) ??
        TopicState(id: topicId, course: course, createdAt: clock.nowUtc());
    await _topics.put(f(s), txn: txn);
  });

  TopicState _with(
    TopicState s, {
    TopicStatus? status,
    String? name,
    bool? hidden,
  }) => TopicState(
    id: s.id,
    course: s.course,
    createdAt: s.createdAt,
    status: status ?? s.status,
    name: name ?? s.name,
    hidden: hidden ?? s.hidden,
    custom: s.custom,
  );
}

final mistakesControllerProvider = Provider<MistakesController>(
  (ref) => MistakesController(ref.watch(dbProvider), ref.watch(clockProvider)),
);
