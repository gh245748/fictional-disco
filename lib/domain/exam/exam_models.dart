import '../day.dart';
import 'exam_template.dart';
import 'net.dart';

const Object _keep = Object();

int _int(Object? v, String what) {
  if (v is int) return v;
  throw FormatException('Invalid $what', v);
}

String _str(Object? v, String what) {
  if (v is String) return v;
  throw FormatException('Invalid $what', v);
}

String? _strN(Object? v, String what) => v == null ? null : _str(v, what);

double? _numN(Object? v, String what) {
  if (v == null) return null;
  if (v is num) return v.toDouble();
  throw FormatException('Invalid $what', v);
}

LocalDay _day(Object? v, String what) {
  try {
    return LocalDay.parse(_str(v, what));
  } on FormatException {
    rethrow;
  } on Object {
    throw FormatException('Invalid $what', v);
  }
}

LocalDay? _dayN(Object? v, String what) => v == null ? null : _day(v, what);

DateTime _dt(Object? v) {
  try {
    return DateTime.parse(_str(v, 'date')).toUtc();
  } on FormatException {
    rethrow;
  } on Object {
    throw FormatException('Invalid date', v);
  }
}

T _enum<T extends Enum>(List<T> values, Object? name, String what) {
  for (final v in values) {
    if (v.name == name) return v;
  }
  throw FormatException('Invalid $what', name);
}

void _checkCounts(int questions, int correct, int wrong, String what) {
  if (questions < 0 ||
      correct < 0 ||
      wrong < 0 ||
      correct + wrong > questions) {
    throw FormatException('Invalid $what counts', '$correct/$wrong/$questions');
  }
}

List<Object?> _list(Object? v) {
  if (v == null) return const [];
  if (v is List) return v.cast<Object?>();
  throw FormatException('Invalid list', v);
}

bool _bool(Object? v) {
  if (v == null) return false;
  if (v is bool) return v;
  throw FormatException('Invalid bool', v);
}

Map<String, Object?> _map(Object? v, String what) {
  if (v is Map) return v.cast<String, Object?>();
  throw FormatException('Invalid $what', v);
}

class CourseResult {
  const CourseResult({
    required this.questions,
    required this.correct,
    required this.wrong,
  });

  factory CourseResult.fromJson(Map<String, Object?> j) {
    final q = _int(j['questions'], 'questions');
    final c = _int(j['correct'], 'correct');
    final w = _int(j['wrong'], 'wrong');
    _checkCounts(q, c, w, 'course');
    return CourseResult(questions: q, correct: c, wrong: w);
  }

  final int questions;
  final int correct;
  final int wrong;

  int get blank => questions - correct - wrong;
  double get net => examNet(correct, wrong);

  Map<String, Object?> toJson() => {
    'questions': questions,
    'correct': correct,
    'wrong': wrong,
  };
}

class SectionResult {
  const SectionResult({
    required this.sectionId,
    required this.questions,
    required this.correct,
    required this.wrong,
    this.split,
  });

  factory SectionResult.fromJson(Map<String, Object?> j) {
    final q = _int(j['questions'], 'questions');
    final c = _int(j['correct'], 'correct');
    final w = _int(j['wrong'], 'wrong');
    _checkCounts(q, c, w, 'section');
    Map<ExamCourse, CourseResult>? split;
    final raw = j['split'];
    if (raw != null) {
      split = {
        for (final e in _map(raw, 'split').entries)
          _enum(ExamCourse.values, e.key, 'course'): CourseResult.fromJson(
            _map(e.value, 'course result'),
          ),
      };
      final sq = split.values.fold(0, (a, r) => a + r.questions);
      final sc = split.values.fold(0, (a, r) => a + r.correct);
      final sw = split.values.fold(0, (a, r) => a + r.wrong);
      if (sq != q || sc != c || sw != w) {
        throw FormatException('Split does not match section', '$sc/$sw/$sq');
      }
    }
    return SectionResult(
      sectionId: _str(j['sectionId'], 'sectionId'),
      questions: q,
      correct: c,
      wrong: w,
      split: split,
    );
  }

  final String sectionId;
  final int questions;
  final int correct;
  final int wrong;
  final Map<ExamCourse, CourseResult>? split;

  int get blank => questions - correct - wrong;
  double get net => examNet(correct, wrong);

  Map<String, Object?> toJson() => {
    'sectionId': sectionId,
    'questions': questions,
    'correct': correct,
    'wrong': wrong,
    'split': split == null
        ? null
        : {for (final e in split!.entries) e.key.name: e.value.toJson()},
  };
}

class MockExam {
  MockExam({
    required this.id,
    required this.type,
    required this.day,
    required this.sections,
    required this.createdAt,
    this.name,
    this.course,
    this.result,
  }) {
    final brans = type == ExamTestType.brans;
    if (brans) {
      if (sections.isNotEmpty || course == null || result == null) {
        throw const FormatException('Invalid branş exam');
      }
    } else if (sections.isEmpty || course != null || result != null) {
      throw const FormatException('Invalid exam sections');
    }
  }

  factory MockExam.fromJson(Map<String, Object?> j) {
    final res = j['result'];
    return MockExam(
      id: _str(j['id'], 'id'),
      type: _enum(ExamTestType.values, j['type'], 'exam type'),
      day: _day(j['day'], 'day'),
      name: _strN(j['name'], 'name'),
      sections: [
        for (final s in _list(j['sections']))
          SectionResult.fromJson(_map(s, 'section')),
      ],
      course: j['course'] == null
          ? null
          : _enum(ExamCourse.values, j['course'], 'course'),
      result: res == null ? null : CourseResult.fromJson(_map(res, 'result')),
      createdAt: _dt(j['createdAt']),
    );
  }

  final String id;
  final ExamTestType type;
  final LocalDay day;
  final String? name;
  final List<SectionResult> sections;
  final ExamCourse? course;
  final CourseResult? result;
  final DateTime createdAt;

  double get net => result?.net ?? sections.fold(0.0, (a, s) => a + s.net);

  Map<String, Object?> toJson() => {
    'id': id,
    'type': type.name,
    'day': day.toIso(),
    'name': name,
    'sections': [for (final s in sections) s.toJson()],
    'course': course?.name,
    'result': result?.toJson(),
    'createdAt': createdAt.toUtc().toIso8601String(),
  };
}

/// The highest TYT target net (120 questions).
const int maxTargetTyt = 120;

/// The highest AYT target net (80 questions).
const int maxTargetAyt = 80;

/// The highest question count of one course in a section.
const int maxCountOverride = 99;

void _checkTarget(double? v, int max, String what) {
  if (v != null && !(v >= 0 && v <= max)) {
    throw FormatException('Invalid $what', v);
  }
}

class ExamSettings {
  /// Throws [FormatException] for a target outside 0..[maxTargetTyt] or
  /// 0..[maxTargetAyt], or a count override outside 1..[maxCountOverride].
  ExamSettings({
    this.enabled = false,
    this.field = ExamField.soz,
    this.examDate,
    this.targetTyt,
    this.targetAyt,
    this.links = const {},
    this.countOverrides = const {},
  }) {
    _checkTarget(targetTyt, maxTargetTyt, 'targetTyt');
    _checkTarget(targetAyt, maxTargetAyt, 'targetAyt');
    for (final e in countOverrides.entries) {
      if (e.value < 1 || e.value > maxCountOverride) {
        throw FormatException('Invalid override', '${e.key}=${e.value}');
      }
    }
  }

  factory ExamSettings.fromJson(Map<String, Object?> j) {
    final links = <ExamCourse, String>{
      for (final e in _map(j['links'] ?? const {}, 'links').entries)
        _enum(ExamCourse.values, e.key, 'course'): _str(e.value, 'skill id'),
    };
    if (links.values.toSet().length != links.length) {
      throw const FormatException('A skill is linked to two courses');
    }
    return ExamSettings(
      enabled: _bool(j['enabled']),
      field: _enum(ExamField.values, j['field'] ?? 'soz', 'field'),
      examDate: _dayN(j['examDate'], 'examDate'),
      targetTyt: _numN(j['targetTyt'], 'targetTyt'),
      targetAyt: _numN(j['targetAyt'], 'targetAyt'),
      links: links,
      countOverrides: {
        for (final e in _map(
          j['countOverrides'] ?? const {},
          'overrides',
        ).entries)
          e.key: _int(e.value, 'override'),
      },
    );
  }

  final bool enabled;
  final ExamField field;
  final LocalDay? examDate;
  final double? targetTyt;
  final double? targetAyt;

  /// Course -> skill id, one-to-one.
  final Map<ExamCourse, String> links;

  /// Question-count overrides keyed `'<sectionId>.<course.name>'`.
  final Map<String, int> countOverrides;

  ExamSettings copyWith({
    bool? enabled,
    ExamField? field,
    Object? examDate = _keep,
    Object? targetTyt = _keep,
    Object? targetAyt = _keep,
    Map<ExamCourse, String>? links,
    Map<String, int>? countOverrides,
  }) => ExamSettings(
    enabled: enabled ?? this.enabled,
    field: field ?? this.field,
    examDate: identical(examDate, _keep)
        ? this.examDate
        : examDate as LocalDay?,
    targetTyt: identical(targetTyt, _keep)
        ? this.targetTyt
        : targetTyt as double?,
    targetAyt: identical(targetAyt, _keep)
        ? this.targetAyt
        : targetAyt as double?,
    links: links ?? this.links,
    countOverrides: countOverrides ?? this.countOverrides,
  );

  ExamCourse? courseForSkill(String skillId) {
    for (final e in links.entries) {
      if (e.value == skillId) return e.key;
    }
    return null;
  }

  Map<String, Object?> toJson() => {
    'enabled': enabled,
    'field': field.name,
    'examDate': examDate?.toIso(),
    'targetTyt': targetTyt,
    'targetAyt': targetAyt,
    'links': {for (final e in links.entries) e.key.name: e.value},
    'countOverrides': countOverrides,
  };
}

class QuestionLog {
  QuestionLog({
    required this.id,
    required this.day,
    required this.course,
    required this.solved,
    required this.createdAt,
    this.correct,
    this.entryId,
  }) {
    if (solved <= 0) throw FormatException('Invalid solved', solved);
    if (correct != null && (correct! < 0 || correct! > solved)) {
      throw FormatException('Invalid correct', correct);
    }
  }

  factory QuestionLog.fromJson(Map<String, Object?> j) => QuestionLog(
    id: _str(j['id'], 'id'),
    day: _day(j['day'], 'day'),
    course: _enum(ExamCourse.values, j['course'], 'course'),
    solved: _int(j['solved'], 'solved'),
    correct: j['correct'] == null ? null : _int(j['correct'], 'correct'),
    entryId: _strN(j['entryId'], 'entryId'),
    createdAt: _dt(j['createdAt']),
  );

  final String id;
  final LocalDay day;
  final ExamCourse course;
  final int solved;
  final int? correct;
  final String? entryId;
  final DateTime createdAt;

  Map<String, Object?> toJson() => {
    'id': id,
    'day': day.toIso(),
    'course': course.name,
    'solved': solved,
    'correct': correct,
    'entryId': entryId,
    'createdAt': createdAt.toUtc().toIso8601String(),
  };
}
