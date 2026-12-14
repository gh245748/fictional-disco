import 'dart:convert';

import 'package:sembast/sembast.dart';

import '../domain/day.dart';
import '../domain/exam/exam_models.dart';
import '../domain/exam/mistakes.dart';
import '../domain/exam/topic_models.dart';
import '../domain/finance/money.dart';
import '../domain/models.dart';
import '../domain/timer_machine.dart';
import 'db.dart';
import 'exam_repos.dart' show ExamMetaRepo;

const String backupFormat = 'mesk-backup';
const int backupVersion = 1;

/// A backup file was rejected; [message] is user-facing Turkish text.
class BackupException implements Exception {
  const BackupException(this.message);

  final String message;

  @override
  String toString() => 'BackupException: $message';
}

const _unreadable = 'Yedek dosyası okunamadı.';

/// Store name -> (sembast store, model validator). The validator throws when a
/// record value is not a valid model.
final Map<String, StoreRef<String, Object?>> _stores = {
  'skills': MeskDb.skills.cast<String, Object?>(),
  'links': MeskDb.links.cast<String, Object?>(),
  'entries': MeskDb.entries.cast<String, Object?>(),
  'awards': MeskDb.awards.cast<String, Object?>(),
  'levelReached': MeskDb.levelReached.cast<String, Object?>(),
  'tierReached': MeskDb.tierReached.cast<String, Object?>(),
  'achievements': MeskDb.achievements.cast<String, Object?>(),
  'habits': MeskDb.habits.cast<String, Object?>(),
  'habitChecks': MeskDb.habitChecks.cast<String, Object?>(),
  'goals': MeskDb.goals.cast<String, Object?>(),
  'presets': MeskDb.presets.cast<String, Object?>(),
  'kv': MeskDb.kv,
  'moneyRecords': MeskDb.moneyRecords.cast<String, Object?>(),
  'recurring': MeskDb.recurring.cast<String, Object?>(),
  'moneyGoals': MeskDb.moneyGoals.cast<String, Object?>(),
  'teraziItems': MeskDb.teraziItems.cast<String, Object?>(),
  'moneyMeta': MeskDb.moneyMeta.cast<String, Object?>(),
  'examMeta': MeskDb.examMeta.cast<String, Object?>(),
  'mockExams': MeskDb.mockExams.cast<String, Object?>(),
  'questionLogs': MeskDb.questionLogs.cast<String, Object?>(),
  'topicStates': MeskDb.topicStates.cast<String, Object?>(),
  'mistakes': MeskDb.mistakes.cast<String, Object?>(),
};

/// The Kese stores. A backup holding none of them (one made before Kese)
/// keeps the current ones; a backup holding any of them replaces all five.
const Set<String> _moneyStores = {
  'moneyRecords',
  'recurring',
  'moneyGoals',
  'teraziItems',
  'moneyMeta',
};

/// The Sınav stores, with the same rule as [_moneyStores]: a backup made
/// before Sınav keeps the current ones; one holding any of them replaces all
/// three.
const Set<String> _examStores = {'examMeta', 'mockExams', 'questionLogs'};

/// The phase-2 Sınav stores (topic map, mistake notebook). Their own group,
/// so a backup made before them (a v1.7 one, which still holds the exam
/// stores) keeps the current topics and mistakes; one holding either replaces
/// both.
const Set<String> _examTopicStores = {'topicStates', 'mistakes'};

/// Stores whose records are validated per key; unknown keys are skipped.
const Set<String> _keyedStores = {'kv', 'moneyMeta', 'examMeta'};

typedef _Validator = void Function(Map<String, Object?> json);

final Map<String, _Validator> _validators = {
  'skills': Skill.fromJson,
  'links': SkillLink.fromJson,
  'entries': TimeEntry.fromJson,
  'awards': XpAward.fromJson,
  'levelReached': LevelReached.fromJson,
  'tierReached': TierReached.fromJson,
  'achievements': AchievementUnlock.fromJson,
  'habits': Habit.fromJson,
  'habitChecks': HabitCheck.fromJson,
  'goals': Goal.fromJson,
  'presets': TimerPreset.fromJson,
  'moneyRecords': MoneyRecord.fromJson,
  'recurring': RecurringPayment.fromJson,
  'moneyGoals': MoneyGoal.fromJson,
  'teraziItems': TeraziItem.fromJson,
  'mockExams': MockExam.fromJson,
  'questionLogs': QuestionLog.fromJson,
  'topicStates': TopicState.fromJson,
  'mistakes': Mistake.fromJson,
};

final Map<String, _Validator> _kvValidators = {
  'settings': AppSettings.fromJson,
  'character': Character.fromJson,
  'timer': TimerState.fromJson,
};

final Map<String, _Validator> _moneyMetaValidators = {
  'settings': KeseSettings.fromJson,
  'meta': KeseMeta.fromJson,
};

final Map<String, _Validator> _examMetaValidators = {
  'settings': ExamSettings.fromJson,
};

/// Serialises every store to the JSON backup format.
///
/// All stores are read in one transaction, so a write that lands meanwhile
/// cannot split an entry from its awards.
Future<String> exportBackup(MeskDb db, DateTime nowUtc) async {
  final data = await db.database.transaction((txn) async {
    final out = <String, Object?>{};
    for (final e in _stores.entries) {
      final records = await e.value.find(txn);
      out[e.key] = [
        for (final r in records) {'key': r.key, 'value': r.value},
      ];
    }
    return out;
  });
  return jsonEncode({
    'format': backupFormat,
    'version': backupVersion,
    'exportedAt': nowUtc.toUtc().toIso8601String(),
    'data': data,
  });
}

/// What a backup file holds, for the confirmation before restoring it.
class BackupSummary {
  const BackupSummary({
    required this.exportedAt,
    required this.skills,
    required this.entries,
    required this.habits,
    this.hasKese = false,
    this.keseRecords = 0,
    this.keseSetUp = false,
    this.hasExam = false,
    this.mockExams = 0,
    this.questionLogs = 0,
    this.examSetUp = false,
    this.mistakes = 0,
  });

  /// When the file was made; null when the file does not say.
  final DateTime? exportedAt;
  final int skills;
  final int entries;
  final int habits;

  /// Whether the file holds any Kese store. Without one (a file made before
  /// Kese) a restore keeps the current Kese; with one it replaces it.
  final bool hasKese;

  /// Kese records (income, expenses, transfers) in the file.
  final int keseRecords;

  /// Whether the file holds Kese settings, i.e. Kese was set up.
  final bool keseSetUp;

  /// Whether the file holds any Sınav store. Without one (a file made before
  /// Sınav) a restore keeps the current Sınav data; with one it replaces it.
  final bool hasExam;

  /// Denemes (mock exams) in the file.
  final int mockExams;

  /// Question logs in the file.
  final int questionLogs;

  /// Whether the file holds Sınav settings, i.e. Sınav was set up.
  final bool examSetUp;

  /// Mistakes (yanlış defteri) in the file.
  final int mistakes;
}

/// Validates [jsonText] like [importBackup] does, without writing anything,
/// and counts what it holds. Throws [BackupException] for a rejected file.
BackupSummary inspectBackup(String jsonText) {
  final parsed = _parse(jsonText);
  return BackupSummary(
    exportedAt: _exportedAt(jsonText),
    skills: parsed['skills']?.length ?? 0,
    entries: parsed['entries']?.length ?? 0,
    habits: parsed['habits']?.length ?? 0,
    hasKese: _moneyStores.any(parsed.containsKey),
    keseRecords: parsed['moneyRecords']?.length ?? 0,
    keseSetUp: (parsed['moneyMeta'] ?? const []).any(
      (r) => r.key == 'settings',
    ),
    hasExam: _examStores.any(parsed.containsKey),
    mockExams: parsed['mockExams']?.length ?? 0,
    questionLogs: parsed['questionLogs']?.length ?? 0,
    examSetUp: (parsed['examMeta'] ?? const []).any(
      (r) => r.key == ExamMetaRepo.settingsKey,
    ),
    mistakes: parsed['mistakes']?.length ?? 0,
  );
}

DateTime? _exportedAt(String jsonText) {
  try {
    final raw = (jsonDecode(jsonText) as Map<String, Object?>)['exportedAt'];
    return raw is String ? DateTime.tryParse(raw)?.toUtc() : null;
  } on Object {
    return null;
  }
}

/// Replaces the whole database with the backup in [jsonText]. Everything is
/// validated first; the write itself is one transaction, so a rejected file
/// leaves the database untouched. The caller runs `recomputeAll()` afterwards.
///
/// A running session never moves across a restore: the stored timer is
/// reset to idle, whatever the file says.
///
/// A file without any Kese store (made before Kese existed) keeps the
/// current Kese data, settings included; a file with any of them replaces
/// all five. The same holds for the three Sınav stores, and separately for
/// the two phase-2 Sınav stores (topic states and mistakes).
Future<void> importBackup(MeskDb db, String jsonText) async {
  final parsed = _parse(jsonText);
  final keepMoney = !_moneyStores.any(parsed.containsKey);
  final keepExam = !_examStores.any(parsed.containsKey);
  final keepExamTopics = !_examTopicStores.any(parsed.containsKey);

  await db.database.transaction((txn) async {
    for (final e in _stores.entries) {
      if (keepMoney && _moneyStores.contains(e.key)) continue;
      if (keepExam && _examStores.contains(e.key)) continue;
      if (keepExamTopics && _examTopicStores.contains(e.key)) continue;
      await e.value.delete(txn);
      for (final r in parsed[e.key] ?? const <MapEntry<String, Object?>>[]) {
        await e.value.record(r.key).put(txn, r.value);
      }
    }
  });
}

Map<String, List<MapEntry<String, Object?>>> _parse(String jsonText) {
  final Object? root;
  try {
    root = jsonDecode(jsonText);
  } on FormatException {
    throw const BackupException(_unreadable);
  }
  if (root is! Map<String, Object?>) {
    throw const BackupException(_unreadable);
  }
  if (root['format'] != backupFormat) {
    throw const BackupException('Bu dosya bir Meşk yedeği değil.');
  }
  final version = root['version'];
  if (version is! int) throw const BackupException(_unreadable);
  if (version > backupVersion) {
    throw const BackupException(
      'Bu yedek daha yeni bir Meşk sürümüyle alınmış. '
      'Önce uygulamayı güncelle.',
    );
  }

  try {
    final data = root['data']! as Map<String, Object?>;
    final out = <String, List<MapEntry<String, Object?>>>{};
    for (final name in _stores.keys) {
      final raw = data[name];
      if (raw == null) continue;
      final records = <MapEntry<String, Object?>>[];
      for (final item in raw as List<Object?>) {
        final rec = item! as Map<String, Object?>;
        final key = rec['key']! as String;
        final value = rec['value'];
        final validate = switch (name) {
          'kv' => _kvValidators[key],
          'moneyMeta' => _moneyMetaValidators[key],
          'examMeta' => _examMetaValidators[key],
          _ => _validators[name],
        };
        if (validate != null) {
          validate(Map<String, Object?>.from(value! as Map));
        } else if (_keyedStores.contains(name)) {
          // Unknown key: not ours to restore.
          continue;
        }
        records.add(
          MapEntry(
            key,
            name == 'kv' && key == 'timer' ? TimerState.idle.toJson() : value,
          ),
        );
      }
      out[name] = records;
    }
    return out;
  } on Object {
    throw const BackupException(_unreadable);
  }
}

/// `mesk-yedek-YYYY-MM-DD.json`.
String backupFileName(LocalDay day) => 'mesk-yedek-${day.toIso()}.json';
