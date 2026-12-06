import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast.dart';
import 'package:mesk/data/backup.dart';
import 'package:mesk/data/db.dart';
import 'package:mesk/data/money_repos.dart';
import 'package:mesk/domain/day.dart';
import 'package:mesk/domain/finance/money.dart';
import 'package:mesk/domain/models.dart';
import 'package:mesk/domain/stats.dart';

const int tl = 100;
final _t0 = DateTime.utc(2026, 11, 20, 9);
const _day = LocalDay(2026, 11, 20);

const _moneyStores = [
  'moneyRecords',
  'recurring',
  'moneyGoals',
  'teraziItems',
  'moneyMeta',
];

MoneyRecord _record(String id, int kurus) => MoneyRecord(
  id: id,
  kind: MoneyKind.expense,
  amountKurus: kurus,
  day: _day,
  expenseCategory: ExpenseCategory.keyif,
  createdAt: _t0,
);

const _settings = KeseSettings(
  netSalaryKurus: 45000 * tl,
  payday: 15,
  setupDay: _day,
);

/// A skill plus a record in each of the five money stores.
Future<void> _seed(MeskDb db) async {
  await MeskDb.skills
      .record('s1')
      .put(
        db.database,
        Skill(
          id: 's1',
          name: 'Gitar',
          primary: Stat.yaraticilik,
          createdAt: _t0,
        ).toJson(),
      );
  await MoneyRecordsRepo(db).put(_record('m1', 2400 * tl));
  await RecurringRepo(db).put(
    const RecurringPayment(
      id: 'kira',
      name: 'Kira',
      amountKurus: 15000 * tl,
      category: ExpenseCategory.sabit,
      dayOfMonth: 1,
      createdDay: _day,
    ),
  );
  await MoneyGoalsRepo(db).put(
    const MoneyGoal(
      id: 'yastik',
      name: 'Yastık',
      isYastik: true,
      createdDay: _day,
    ),
  );
  await TeraziRepo(db).put(
    TeraziItem(
      id: 't1',
      name: 'Kulaklık',
      priceKurus: 2400 * tl,
      need: TeraziNeed.isterim,
      frequency: TeraziFrequency.haftada,
      benefit: 4,
      status: TeraziStatus.givenUp,
      decidedAt: _t0,
    ),
  );
  await MoneyMetaRepo(db).putSettings(_settings);
  await MoneyMetaRepo(db).putMeta(const KeseMeta(celebrated: {'yastik:kese'}));
}

Map<String, Object?> _rootOf(String json) =>
    jsonDecode(json) as Map<String, Object?>;

Map<String, Object?> _dataOf(String json) =>
    _rootOf(json)['data']! as Map<String, Object?>;

/// [json] with the money stores removed, as a 0.3.0 backup looks.
String _withoutMoney(String json) {
  final root = _rootOf(json);
  final data = Map<String, Object?>.from(root['data']! as Map)
    ..removeWhere((k, _) => _moneyStores.contains(k));
  return jsonEncode({...root, 'data': data});
}

void main() {
  final now = DateTime.utc(2026, 11, 21, 10);
  late MeskDb db;

  setUp(() async => db = await MeskDb.openMemory());
  tearDown(() => db.close());

  test('the export contains the five money stores', () async {
    await _seed(db);
    final data = _dataOf(await exportBackup(db, now));
    for (final s in _moneyStores) {
      expect(data[s], isNotEmpty, reason: s);
    }
    final meta = (data['moneyMeta']! as List).cast<Map>();
    expect(meta.map((r) => r['key']), unorderedEquals(['settings', 'meta']));
  });

  test('a round trip brings the money stores back', () async {
    await _seed(db);
    final backup = await exportBackup(db, now);
    final fresh = await MeskDb.openMemory('fresh');
    addTearDown(fresh.close);
    await importBackup(fresh, backup);
    final again = _dataOf(await exportBackup(fresh, now));
    for (final s in _moneyStores) {
      expect(again[s], _dataOf(backup)[s], reason: s);
    }
  });

  test('a backup without money stores keeps the current money data', () async {
    await _seed(db);
    final old = _withoutMoney(await exportBackup(db, now));
    // Data the old backup does not know about.
    await MoneyRecordsRepo(db).put(_record('m2', 100 * tl));
    await MeskDb.skills
        .record('extra')
        .put(
          db.database,
          Skill(
            id: 'extra',
            name: 'X',
            primary: Stat.beden,
            createdAt: _t0,
          ).toJson(),
        );

    await importBackup(db, old);

    // The other stores are replaced as before.
    expect(await MeskDb.skills.record('extra').get(db.database), isNull);
    expect(await MeskDb.skills.record('s1').get(db.database), isNotNull);
    // Kese stays: records, settings (so no second setup), meta and the rest.
    final records = await MoneyRecordsRepo(db).all();
    expect(records.map((r) => r.id), unorderedEquals(['m1', 'm2']));
    expect(await MoneyMetaRepo(db).settings(), _settings);
    expect((await MoneyMetaRepo(db).meta()).celebrated, {'yastik:kese'});
    expect(await RecurringRepo(db).all(), hasLength(1));
    expect(await MoneyGoalsRepo(db).all(), hasLength(1));
    expect(await TeraziRepo(db).all(), hasLength(1));
  });

  test('a backup with money stores replaces them', () async {
    await _seed(db);
    final backup = await exportBackup(db, now);
    await MoneyRecordsRepo(db).put(_record('m2', 100 * tl));
    await MoneyMetaRepo(db).putMeta(const KeseMeta(celebrated: {'x'}));

    await importBackup(db, backup);

    final records = await MoneyRecordsRepo(db).all();
    expect(records.map((r) => r.id), ['m1']);
    expect((await MoneyMetaRepo(db).meta()).celebrated, {'yastik:kese'});
  });

  test('any one money store replaces all five', () async {
    await _seed(db);
    final root = _rootOf(_withoutMoney(await exportBackup(db, now)));
    final data = Map<String, Object?>.from(root['data']! as Map);
    data['moneyRecords'] = [
      {'key': 'm9', 'value': _record('m9', 500 * tl).toJson()},
    ];

    await importBackup(db, jsonEncode({...root, 'data': data}));

    expect((await MoneyRecordsRepo(db).all()).map((r) => r.id), ['m9']);
    expect(await RecurringRepo(db).all(), isEmpty);
    expect(await MoneyGoalsRepo(db).all(), isEmpty);
    expect(await TeraziRepo(db).all(), isEmpty);
    expect(await MoneyMetaRepo(db).settings(), isNull);
    expect(await MoneyMetaRepo(db).meta(), const KeseMeta());
  });

  test('inspectBackup still accepts a 0.3.0-shaped file', () async {
    await _seed(db);
    final old = _withoutMoney(await exportBackup(db, now));
    expect(_dataOf(old).keys, isNot(contains('moneyRecords')));
    final summary = inspectBackup(old);
    expect(summary.skills, 1);
    expect(summary.exportedAt, now);
  });

  test('inspectBackup tells whether the file holds Kese and counts its '
      'records', () async {
    await _seed(db);
    final backup = await exportBackup(db, now);
    final summary = inspectBackup(backup);
    expect(summary.hasKese, isTrue);
    expect(summary.keseRecords, 1);
    expect(summary.keseSetUp, isTrue);

    final old = inspectBackup(_withoutMoney(backup));
    expect(old.hasKese, isFalse);
    expect(old.keseRecords, 0);
    expect(old.keseSetUp, isFalse);

    final fresh = await MeskDb.openMemory('fresh');
    addTearDown(fresh.close);
    final empty = inspectBackup(await exportBackup(fresh, now));
    expect(empty.hasKese, isTrue);
    expect(empty.keseRecords, 0);
    expect(empty.keseSetUp, isFalse);
  });

  test('an invalid money record rejects the file and writes nothing', () async {
    await _seed(db);
    final before = await exportBackup(db, now);
    final root = _rootOf(before);
    final data = Map<String, Object?>.from(root['data']! as Map);
    data['moneyRecords'] = [
      {
        'key': 'bad',
        'value': {'id': 'bad', 'kind': 'nope'},
      },
    ];
    final text = jsonEncode({...root, 'data': data});
    expect(() => inspectBackup(text), throwsA(isA<BackupException>()));
    await expectLater(importBackup(db, text), throwsA(isA<BackupException>()));
    expect(await exportBackup(db, now), before);
  });

  test('an invalid Kese settings value rejects the file', () async {
    await _seed(db);
    final root = _rootOf(await exportBackup(db, now));
    final data = Map<String, Object?>.from(root['data']! as Map);
    data['moneyMeta'] = [
      {
        'key': 'settings',
        'value': {'payday': 'x'},
      },
    ];
    expect(
      () => inspectBackup(jsonEncode({...root, 'data': data})),
      throwsA(isA<BackupException>()),
    );
  });
}
