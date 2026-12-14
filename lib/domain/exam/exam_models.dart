import '../day.dart';
import 'json_helpers.dart';
import 'exam_template.dart';
import 'net.dart';

const Object _keep = Object();

void _checkCounts(int questions, int correct, int wrong, String what) {
  if (questions < 0 ||
      correct < 0 ||
      wrong < 0 ||
      correct + wrong > questions) {
    throw FormatException('Invalid $what counts', '$correct/$wrong/$questions');
  }
}

class CourseResult {
  const CourseResult({
    required this.questions,
    required this.correct,
    required this.wrong,
  });

  factory CourseResult.fromJson(Map<String, Object?> j) {
    final q = jInt(j['questions'], 'questions');
    final c = jInt(j['correct'], 'correct');
    final w = jInt(j['wrong'], 'wrong');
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
    final q = jInt(j['questions'], 'questions');
    final c = jInt(j['correct'], 'correct');
    final w = jInt(j['wrong'], 'wrong');
    _checkCounts(q, c, w, 'section');
    Map<ExamCourse, CourseResult>? split;
    final raw = j['split'];
    if (raw != null) {
      split = {
        for (final e in jMap(raw, 'split').entries)
          jEnum(ExamCourse.values, e.key, 'course'): CourseResult.fromJson(
            jMap(e.value, 'course result'),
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
      sectionId: jStr(j['sectionId'], 'sectionId'),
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
      id: jStr(j['id'], 'id'),
      type: jEnum(ExamTestType.values, j['type'], 'exam type'),
      day: jDay(j['day'], 'day'),
      name: jStrN(j['name'], 'name'),
      sections: [
        for (final s in jList(j['sections']))
          SectionResult.fromJson(jMap(s, 'section')),
      ],
      course: j['course'] == null
          ? null
          : jEnum(ExamCourse.values, j['course'], 'course'),
      result: res == null ? null : CourseResult.fromJson(jMap(res, 'result')),
      createdAt: jDt(j['createdAt']),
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

/// The default review reminder time, 20:00, as minutes after midnight.
const int defaultReviewReminderMinute = 1200;

class ExamSettings {
  /// Throws [FormatException] for a target outside 0..[maxTargetTyt] or
  /// 0..[maxTargetAyt], a count override outside 1..[maxCountOverride], or a
  /// reminder minute outside 0..1439.
  ExamSettings({
    this.enabled = false,
    this.field = ExamField.soz,
    this.examDate,
    this.targetTyt,
    this.targetAyt,
    this.links = const {},
    this.countOverrides = const {},
    this.reviewRemindersOn = true,
    this.reviewReminderMinute = defaultReviewReminderMinute,
  }) {
    if (reviewReminderMinute < 0 || reviewReminderMinute > 1439) {
      throw FormatException('Invalid reminder minute', reviewReminderMinute);
    }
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
      for (final e in jMap(j['links'] ?? const {}, 'links').entries)
        jEnum(ExamCourse.values, e.key, 'course'): jStr(e.value, 'skill id'),
    };
    if (links.values.toSet().length != links.length) {
      throw const FormatException('A skill is linked to two courses');
    }
    return ExamSettings(
      enabled: jBool(j['enabled']),
      field: jEnum(ExamField.values, j['field'] ?? 'soz', 'field'),
      examDate: jDayN(j['examDate'], 'examDate'),
      targetTyt: jNumN(j['targetTyt'], 'targetTyt'),
      targetAyt: jNumN(j['targetAyt'], 'targetAyt'),
      links: links,
      countOverrides: {
        for (final e in jMap(
          j['countOverrides'] ?? const {},
          'overrides',
        ).entries)
          e.key: jInt(e.value, 'override'),
      },
      reviewRemindersOn: j['reviewRemindersOn'] == null
          ? true
          : jBool(j['reviewRemindersOn']),
      reviewReminderMinute: j['reviewReminderMinute'] == null
          ? defaultReviewReminderMinute
          : jInt(j['reviewReminderMinute'], 'reviewReminderMinute'),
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

  /// Whether the daily review reminder is on.
  final bool reviewRemindersOn;

  /// The reminder time, minutes after midnight (0..1439).
  final int reviewReminderMinute;

  ExamSettings copyWith({
    bool? enabled,
    ExamField? field,
    Object? examDate = _keep,
    Object? targetTyt = _keep,
    Object? targetAyt = _keep,
    Map<ExamCourse, String>? links,
    Map<String, int>? countOverrides,
    bool? reviewRemindersOn,
    int? reviewReminderMinute,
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
    reviewRemindersOn: reviewRemindersOn ?? this.reviewRemindersOn,
    reviewReminderMinute: reviewReminderMinute ?? this.reviewReminderMinute,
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
    'reviewRemindersOn': reviewRemindersOn,
    'reviewReminderMinute': reviewReminderMinute,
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
    id: jStr(j['id'], 'id'),
    day: jDay(j['day'], 'day'),
    course: jEnum(ExamCourse.values, j['course'], 'course'),
    solved: jInt(j['solved'], 'solved'),
    correct: j['correct'] == null ? null : jInt(j['correct'], 'correct'),
    entryId: jStrN(j['entryId'], 'entryId'),
    createdAt: jDt(j['createdAt']),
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
