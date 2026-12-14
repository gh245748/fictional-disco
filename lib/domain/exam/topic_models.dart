import 'exam_template.dart';
import 'json_helpers.dart';
import 'topics_soz.dart';

enum TopicStatus {
  calisilmadi('Çalışılmadı'),
  calisildi('Çalışıldı'),
  tekrarLazim('Tekrar lazım'),
  oturdu('Oturdu');

  const TopicStatus(this.label);

  final String label;

  /// The next status in declaration order, wrapping around.
  TopicStatus get next => values[(index + 1) % values.length];
}

/// What the user changed about one topic. Built-in topics have a state only
/// once edited; custom topics always have one.
class TopicState {
  /// Throws [FormatException] for a blank [name], or a custom topic without
  /// one.
  TopicState({
    required this.id,
    required this.course,
    required this.createdAt,
    this.status = TopicStatus.calisilmadi,
    this.name,
    this.hidden = false,
    this.custom = false,
  }) {
    if (name != null && name!.trim().isEmpty) {
      throw FormatException('Invalid topic name', name);
    }
    if (custom && name == null) {
      throw const FormatException('A custom topic needs a name');
    }
  }

  factory TopicState.fromJson(Map<String, Object?> j) => TopicState(
    id: jStr(j['id'], 'id'),
    course: jEnum(ExamCourse.values, j['course'], 'course'),
    status: jEnum(TopicStatus.values, j['status'], 'status'),
    name: jStrN(j['name'], 'name'),
    hidden: jBool(j['hidden']),
    custom: jBool(j['custom']),
    createdAt: jDt(j['createdAt']),
  );

  final String id;
  final ExamCourse course;
  final TopicStatus status;
  final String? name;
  final bool hidden;
  final bool custom;
  final DateTime createdAt;

  Map<String, Object?> toJson() => {
    'id': id,
    'course': course.name,
    'status': status.name,
    'name': name,
    'hidden': hidden,
    'custom': custom,
    'createdAt': createdAt.toUtc().toIso8601String(),
  };
}

/// A topic as the screens show it: built-in or custom, with edits applied.
class TopicView {
  const TopicView({
    required this.id,
    required this.course,
    required this.name,
    required this.status,
    required this.hidden,
    required this.custom,
  });

  final String id;
  final ExamCourse course;
  final String name;
  final TopicStatus status;
  final bool hidden;
  final bool custom;
}

/// The topics of [c]: built-ins in list order, then custom ones by creation.
List<TopicView> topicsFor(ExamCourse c, Map<String, TopicState> states) {
  final names = sozTopicNames[c] ?? const <String>[];
  final out = <TopicView>[];
  for (var i = 0; i < names.length; i++) {
    final id = builtInTopicId(c, i);
    final s = states[id];
    out.add(
      TopicView(
        id: id,
        course: c,
        name: s?.name ?? names[i],
        status: s?.status ?? TopicStatus.calisilmadi,
        hidden: s?.hidden ?? false,
        custom: false,
      ),
    );
  }
  final custom = states.values.where((s) => s.custom && s.course == c).toList()
    ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
  for (final s in custom) {
    out.add(
      TopicView(
        id: s.id,
        course: c,
        name: s.name!,
        status: s.status,
        hidden: s.hidden,
        custom: true,
      ),
    );
  }
  return out;
}

class Coverage {
  const Coverage({
    required this.total,
    required this.calisildi,
    required this.tekrarLazim,
    required this.oturdu,
  });

  /// The visible topics.
  final int total;
  final int calisildi;
  final int tekrarLazim;
  final int oturdu;

  /// The share of visible topics that are not untouched.
  double get ratio =>
      total == 0 ? 0 : (calisildi + tekrarLazim + oturdu) / total;
}

/// Coverage of [topics], ignoring hidden ones.
Coverage coverageOf(Iterable<TopicView> topics) {
  var total = 0, a = 0, b = 0, c = 0;
  for (final t in topics) {
    if (t.hidden) continue;
    total++;
    switch (t.status) {
      case TopicStatus.calisilmadi:
        break;
      case TopicStatus.calisildi:
        a++;
      case TopicStatus.tekrarLazim:
        b++;
      case TopicStatus.oturdu:
        c++;
    }
  }
  return Coverage(total: total, calisildi: a, tekrarLazim: b, oturdu: c);
}
