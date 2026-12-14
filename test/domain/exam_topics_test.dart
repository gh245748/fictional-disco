import 'package:flutter_test/flutter_test.dart';
import 'package:mesk/domain/exam/exam_template.dart';
import 'package:mesk/domain/exam/topic_models.dart';
import 'package:mesk/domain/exam/topics_soz.dart';

TopicState st(
  String id,
  ExamCourse c, {
  TopicStatus status = TopicStatus.calisilmadi,
  String? name,
  bool hidden = false,
  bool custom = false,
  DateTime? at,
}) => TopicState(
  id: id,
  course: c,
  status: status,
  name: name,
  hidden: hidden,
  custom: custom,
  createdAt: at ?? DateTime.utc(2026, 12, 14),
);

TopicView tv(TopicStatus s, {bool hidden = false}) => TopicView(
  id: 'x',
  course: ExamCourse.tarih,
  name: 'x',
  status: s,
  hidden: hidden,
  custom: false,
);

void main() {
  test('starter list', () {
    const counts = {
      ExamCourse.turkce: 17,
      ExamCourse.temelMatematik: 24,
      ExamCourse.tarih: 22,
      ExamCourse.cografya: 20,
      ExamCourse.felsefe: 22,
      ExamCourse.din: 12,
      ExamCourse.fizik: 11,
      ExamCourse.kimya: 10,
      ExamCourse.biyoloji: 8,
      ExamCourse.edebiyat: 18,
    };
    for (final c in ExamCourse.values) {
      expect(sozTopicNames[c], isNotNull, reason: c.name);
      expect(sozTopicNames[c]!.length, counts[c], reason: c.name);
    }
    final ids = <String>{};
    for (final e in sozTopicNames.entries) {
      for (var i = 0; i < e.value.length; i++) {
        expect(ids.add(builtInTopicId(e.key, i)), isTrue);
      }
    }
    expect(builtInTopicId(ExamCourse.tarih, 0), 'tarih.1');
    expect(sozTopicNames[ExamCourse.tarih]!.first, 'Tarih ve Zaman');
  });

  test('status cycle', () {
    expect(TopicStatus.calisilmadi.next, TopicStatus.calisildi);
    expect(TopicStatus.calisildi.next, TopicStatus.tekrarLazim);
    expect(TopicStatus.tekrarLazim.next, TopicStatus.oturdu);
    expect(TopicStatus.oturdu.next, TopicStatus.calisilmadi);
    expect(TopicStatus.tekrarLazim.label, 'Tekrar lazım');
  });

  test('topicsFor merges', () {
    final names = sozTopicNames[ExamCourse.tarih]!;
    final states = {
      'tarih.2': st('tarih.2', ExamCourse.tarih, name: 'Yeni Ad'),
      'tarih.3': st(
        'tarih.3',
        ExamCourse.tarih,
        hidden: true,
        status: TopicStatus.oturdu,
      ),
      'c2': st(
        'c2',
        ExamCourse.tarih,
        custom: true,
        name: 'İkinci',
        at: DateTime.utc(2026, 12, 16),
      ),
      'c1': st(
        'c1',
        ExamCourse.tarih,
        custom: true,
        name: 'Birinci',
        at: DateTime.utc(2026, 12, 15),
      ),
      'x1': st('x1', ExamCourse.fizik, custom: true, name: 'Başka'),
    };
    final v = topicsFor(ExamCourse.tarih, states);
    expect(v.length, names.length + 2);
    expect(v[1].id, 'tarih.2');
    expect(v[1].name, 'Yeni Ad');
    expect(v[0].name, names[0]);
    expect(v[0].status, TopicStatus.calisilmadi);
    expect(v[2].hidden, isTrue);
    expect(v[2].status, TopicStatus.oturdu);
    expect(v[2].name, names[2]);
    expect(v[v.length - 2].name, 'Birinci');
    expect(v.last.name, 'İkinci');
    expect(v.last.custom, isTrue);
    expect(v.any((t) => t.name == 'Başka'), isFalse);
  });

  test('coverage', () {
    final c = coverageOf([
      tv(TopicStatus.oturdu),
      tv(TopicStatus.calisildi),
      tv(TopicStatus.calisilmadi),
      tv(TopicStatus.calisilmadi),
      tv(TopicStatus.oturdu, hidden: true),
    ]);
    expect(c.total, 4);
    expect(c.calisildi, 1);
    expect(c.oturdu, 1);
    expect(c.tekrarLazim, 0);
    expect(c.ratio, 0.5);
    final all = coverageOf([tv(TopicStatus.oturdu, hidden: true)]);
    expect(all.total, 0);
    expect(all.ratio, 0);
    expect(coverageOf(const []).ratio, 0);
    final t = coverageOf([tv(TopicStatus.tekrarLazim)]);
    expect(t.tekrarLazim, 1);
    expect(t.ratio, 1);
  });

  test('blank topic name rejected', () {
    expect(() => st('a', ExamCourse.tarih, name: '  '), throwsFormatException);
    expect(
      () => st('a', ExamCourse.tarih, custom: true),
      throwsFormatException,
    );
    expect(st('a', ExamCourse.tarih).name, isNull);
  });

  test('topic state json', () {
    final s = st(
      'c1',
      ExamCourse.din,
      custom: true,
      name: 'Ek',
      status: TopicStatus.tekrarLazim,
      hidden: true,
    );
    final back = TopicState.fromJson(s.toJson());
    expect(back.id, 'c1');
    expect(back.course, ExamCourse.din);
    expect(back.status, TopicStatus.tekrarLazim);
    expect(back.name, 'Ek');
    expect(back.hidden, isTrue);
    expect(back.custom, isTrue);
    expect(back.createdAt, DateTime.utc(2026, 12, 14));
    final j = s.toJson();
    expect(
      () => TopicState.fromJson({...j, 'status': 'zz'}),
      throwsFormatException,
    );
    expect(() => TopicState.fromJson({...j, 'id': 5}), throwsFormatException);
    expect(
      () => TopicState.fromJson({...j, 'name': ' '}),
      throwsFormatException,
    );
    expect(
      () => TopicState.fromJson({...j}..remove('course')),
      throwsFormatException,
    );
  });
}
