import 'package:sembast/sembast.dart';

import '../domain/finance/money.dart';
import 'db.dart';

class MoneyRecordsRepo extends JsonRepo<MoneyRecord> {
  MoneyRecordsRepo(MeskDb db) : super(db, MeskDb.moneyRecords);

  @override
  MoneyRecord fromJson(Map<String, Object?> json) => MoneyRecord.fromJson(json);
  @override
  Map<String, Object?> toJson(MoneyRecord value) => value.toJson();
  @override
  String keyOf(MoneyRecord value) => value.id;
}

class RecurringRepo extends JsonRepo<RecurringPayment> {
  RecurringRepo(MeskDb db) : super(db, MeskDb.recurring);

  @override
  RecurringPayment fromJson(Map<String, Object?> json) =>
      RecurringPayment.fromJson(json);
  @override
  Map<String, Object?> toJson(RecurringPayment value) => value.toJson();
  @override
  String keyOf(RecurringPayment value) => value.id;
}

class MoneyGoalsRepo extends JsonRepo<MoneyGoal> {
  MoneyGoalsRepo(MeskDb db) : super(db, MeskDb.moneyGoals);

  @override
  MoneyGoal fromJson(Map<String, Object?> json) => MoneyGoal.fromJson(json);
  @override
  Map<String, Object?> toJson(MoneyGoal value) => value.toJson();
  @override
  String keyOf(MoneyGoal value) => value.id;
}

class TeraziRepo extends JsonRepo<TeraziItem> {
  TeraziRepo(MeskDb db) : super(db, MeskDb.teraziItems);

  @override
  TeraziItem fromJson(Map<String, Object?> json) => TeraziItem.fromJson(json);
  @override
  Map<String, Object?> toJson(TeraziItem value) => value.toJson();
  @override
  String keyOf(TeraziItem value) => value.id;
}

/// The Kese settings (null until setup is done) and the Kese meta (seen
/// karnes, celebrated markers, the salary-card snooze).
class MoneyMetaRepo {
  MoneyMetaRepo(this.db);

  final MeskDb db;

  static const settingsKey = 'settings';
  static const metaKey = 'meta';

  RecordRef<String, Map<String, Object?>> _ref(String key) =>
      MeskDb.moneyMeta.record(key);

  KeseSettings? _settings(Map<String, Object?>? v) =>
      v == null ? null : KeseSettings.fromJson(Map<String, Object?>.from(v));

  KeseMeta _meta(Map<String, Object?>? v) => v == null
      ? const KeseMeta()
      : KeseMeta.fromJson(Map<String, Object?>.from(v));

  Future<KeseSettings?> settings({DatabaseClient? txn}) async =>
      _settings(await _ref(settingsKey).get(txn ?? db.database));

  Stream<KeseSettings?> watchSettings() =>
      _ref(settingsKey).onSnapshot(db.database).map((s) => _settings(s?.value));

  Future<void> putSettings(KeseSettings s, {DatabaseClient? txn}) async {
    await _ref(settingsKey).put(txn ?? db.database, s.toJson());
  }

  Future<KeseMeta> meta({DatabaseClient? txn}) async =>
      _meta(await _ref(metaKey).get(txn ?? db.database));

  Stream<KeseMeta> watchMeta() =>
      _ref(metaKey).onSnapshot(db.database).map((s) => _meta(s?.value));

  Future<void> putMeta(KeseMeta m, {DatabaseClient? txn}) async {
    await _ref(metaKey).put(txn ?? db.database, m.toJson());
  }
}
