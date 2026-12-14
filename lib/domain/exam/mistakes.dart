import '../day.dart';
import 'exam_template.dart';
import 'json_helpers.dart';

enum MistakeSource {
  deneme('Deneme'),
  kitap('Kitap');

  const MistakeSource(this.label);

  final String label;
}

/// Days after a mistake's last (re)start until each review step is due.
const reviewIntervals = [1, 3, 7, 15];

/// The longest note, in characters.
const int maxMistakeNote = 280;

const Object _keep = Object();

class Mistake {
  /// Throws [FormatException] for a note whose trimmed length is outside
  /// 1..[maxMistakeNote], a step outside 0..3, or when not exactly one of
  /// [dueDay] and [doneDay] is set.
  Mistake({
    required this.id,
    required this.course,
    required this.note,
    required this.source,
    required this.createdAt,
    required this.createdDay,
    required this.step,
    this.topicId,
    this.dueDay,
    this.doneDay,
  }) {
    final n = note.trim().length;
    if (n < 1 || n > maxMistakeNote) {
      throw FormatException('Invalid note', note);
    }
    if (step < 0 || step >= reviewIntervals.length) {
      throw FormatException('Invalid step', step);
    }
    if ((dueDay == null) == (doneDay == null)) {
      throw const FormatException('A mistake is either due or done');
    }
  }

  /// A new mistake: step 0, due the day after [today].
  factory Mistake.create({
    required String id,
    required ExamCourse course,
    required String note,
    required MistakeSource source,
    required DateTime createdAt,
    required LocalDay today,
    String? topicId,
  }) => Mistake(
    id: id,
    course: course,
    topicId: topicId,
    note: note,
    source: source,
    createdAt: createdAt,
    createdDay: today,
    step: 0,
    dueDay: today.addDays(reviewIntervals[0]),
  );

  factory Mistake.fromJson(Map<String, Object?> j) => Mistake(
    id: jStr(j['id'], 'id'),
    course: jEnum(ExamCourse.values, j['course'], 'course'),
    topicId: jStrN(j['topicId'], 'topicId'),
    note: jStr(j['note'], 'note'),
    source: jEnum(MistakeSource.values, j['source'], 'source'),
    createdAt: jDt(j['createdAt']),
    createdDay: jDay(j['createdDay'], 'createdDay'),
    step: jInt(j['step'], 'step'),
    dueDay: jDayN(j['dueDay'], 'dueDay'),
    doneDay: jDayN(j['doneDay'], 'doneDay'),
  );

  final String id;
  final ExamCourse course;
  final String? topicId;
  final String note;
  final MistakeSource source;
  final DateTime createdAt;
  final LocalDay createdDay;
  final int step;
  final LocalDay? dueDay;
  final LocalDay? doneDay;

  bool get done => doneDay != null;

  /// Due on [today] or earlier, and not done, so overdue ones count.
  bool isDueOn(LocalDay today) =>
      dueDay != null && dueDay!.compareTo(today) <= 0;

  /// "Tekrar ettim": the next step, counted from [today]; done after the last.
  Mistake reviewed(LocalDay today) {
    if (step >= reviewIntervals.length - 1) {
      return _moved(step, null, today);
    }
    final next = step + 1;
    return _moved(next, today.addDays(reviewIntervals[next]), null);
  }

  /// "Yine yapamadım": back to step 0, due the day after [today].
  Mistake failed(LocalDay today) =>
      _moved(0, today.addDays(reviewIntervals[0]), null);

  Mistake _moved(int step, LocalDay? due, LocalDay? done) => Mistake(
    id: id,
    course: course,
    topicId: topicId,
    note: note,
    source: source,
    createdAt: createdAt,
    createdDay: createdDay,
    step: step,
    dueDay: due,
    doneDay: done,
  );

  /// Edits the content only; step and days never change. Pass `topicId: null`
  /// to clear the topic.
  Mistake copyWith({
    ExamCourse? course,
    Object? topicId = _keep,
    String? note,
    MistakeSource? source,
  }) => Mistake(
    id: id,
    course: course ?? this.course,
    topicId: identical(topicId, _keep) ? this.topicId : topicId as String?,
    note: note ?? this.note,
    source: source ?? this.source,
    createdAt: createdAt,
    createdDay: createdDay,
    step: step,
    dueDay: dueDay,
    doneDay: doneDay,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'course': course.name,
    'topicId': topicId,
    'note': note,
    'source': source.name,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'createdDay': createdDay.toIso(),
    'step': step,
    'dueDay': dueDay?.toIso(),
    'doneDay': doneDay?.toIso(),
  };
}

/// The mistakes due on [today], earliest due day first, then oldest first.
List<Mistake> dueOn(Iterable<Mistake> all, LocalDay today) =>
    all.where((m) => m.isDueOn(today)).toList()..sort((a, b) {
      final d = a.dueDay!.compareTo(b.dueDay!);
      return d != 0 ? d : a.createdAt.compareTo(b.createdAt);
    });
