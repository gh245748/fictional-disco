import '../day.dart';
import 'exam_template.dart';
import 'net.dart';

const Object _keep = Object();

DateTime _dt(Object? v) => DateTime.parse(v! as String).toUtc();

int _int(Object? v, String what) {
  if (v is int) return v;
  throw FormatException('Invalid $what', v);
}

LocalDay? _dayN(Object? v) => v == null ? null : LocalDay.parse(v as String);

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
      sectionId: j['sectionId']! as String,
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
      id: j['id']! as String,
      type: _enum(ExamTestType.values, j['type'], 'exam type'),
      day: LocalDay.parse(j['day']! as String),
      name: j['name'] as String?,
      sections: [
        for (final s in (j['sections'] as List? ?? const []))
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

class ExamSettings {
  const ExamSettings({
    this.enabled = false,
    this.field = ExamField.soz,
    this.examDate,
    this.targetTyt,
    this.targetAyt,
    this.links = const {},
    this.countOverrides = const {},
  });

  factory ExamSettings.fromJson(Map<String, Object?> j) {
    final links = <ExamCourse, String>{
      for (final e in _map(j['links'] ?? const {}, 'links').entries)
        _enum(ExamCourse.values, e.key, 'course'): e.value! as String,
    };
    if (links.values.toSet().length != links.length) {
      throw const FormatException('A skill is linked to two courses');
    }
    return ExamSettings(
      enabled: j['enabled'] as bool? ?? false,
      field: _enum(ExamField.values, j['field'] ?? 'soz', 'field'),
      examDate: _dayN(j['examDate']),
      targetTyt: (j['targetTyt'] as num?)?.toDouble(),
      targetAyt: (j['targetAyt'] as num?)?.toDouble(),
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
    id: j['id']! as String,
    day: LocalDay.parse(j['day']! as String),
    course: _enum(ExamCourse.values, j['course'], 'course'),
    solved: _int(j['solved'], 'solved'),
    correct: j['correct'] == null ? null : _int(j['correct'], 'correct'),
    entryId: j['entryId'] as String?,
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
