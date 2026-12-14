import 'package:flutter_test/flutter_test.dart';
import 'package:mesk/domain/day.dart';
import 'package:mesk/domain/exam/exam_template.dart';
import 'package:mesk/domain/exam/mistakes.dart';

const d0 = LocalDay(2026, 12, 14);

Mistake mk({
  String id = 'm',
  LocalDay today = d0,
  DateTime? at,
  String note = 'not',
}) => Mistake.create(
  id: id,
  course: ExamCourse.tarih,
  topicId: 'tarih.1',
  note: note,
  source: MistakeSource.deneme,
  createdAt: at ?? DateTime.utc(2026, 12, 14, 10),
  today: today,
);

Mistake raw({
  String note = 'not',
  int step = 0,
  LocalDay? dueDay = d0,
  LocalDay? doneDay,
}) => Mistake(
  id: 'm',
  course: ExamCourse.tarih,
  note: note,
  source: MistakeSource.kitap,
  createdAt: DateTime.utc(2026, 12, 14),
  createdDay: d0,
  step: step,
  dueDay: dueDay,
  doneDay: doneDay,
);

void main() {
  test('intervals', () {
    expect(reviewIntervals, [1, 3, 7, 15]);
    expect(MistakeSource.kitap.label, 'Kitap');
  });

  test('mistake steps', () {
    var m = mk();
    expect(m.step, 0);
    expect(m.createdDay, d0);
    expect(m.dueDay, d0.addDays(1));
    expect(m.done, isFalse);
    final x = d0.addDays(2);
    m = m.reviewed(x);
    expect((m.step, m.dueDay), (1, x.addDays(3)));
    final y = d0.addDays(6);
    m = m.reviewed(y);
    expect((m.step, m.dueDay), (2, y.addDays(7)));
    final z = d0.addDays(14);
    m = m.reviewed(z);
    expect((m.step, m.dueDay), (3, z.addDays(15)));
    final w = d0.addDays(30);
    m = m.reviewed(w);
    expect(m.done, isTrue);
    expect(m.doneDay, w);
    expect(m.dueDay, isNull);
    expect(m.step, 3);
    expect(m.isDueOn(w.addDays(100)), isFalse);
  });

  test('failed resets', () {
    var m = mk().reviewed(d0.addDays(1)).reviewed(d0.addDays(4));
    expect(m.step, 2);
    final x = d0.addDays(10);
    m = m.failed(x);
    expect((m.step, m.dueDay), (0, x.addDays(1)));
    expect(m.done, isFalse);
  });

  test('overdue is due', () {
    final m = mk();
    final late = d0.addDays(5);
    expect(m.isDueOn(d0), isFalse);
    expect(m.isDueOn(d0.addDays(1)), isTrue);
    expect(m.isDueOn(late), isTrue);
    expect(m.reviewed(late).dueDay, late.addDays(3));
  });

  test('dueOn order', () {
    final a = mk(id: 'a', today: d0.addDays(1), at: DateTime.utc(2026, 12, 15));
    final b = mk(id: 'b', today: d0, at: DateTime.utc(2026, 12, 16));
    final c = mk(id: 'c', today: d0, at: DateTime.utc(2026, 12, 14));
    final future = mk(id: 'f', today: d0.addDays(9));
    final fin = mk(id: 'e')
        .reviewed(d0.addDays(1))
        .reviewed(d0.addDays(2))
        .reviewed(d0.addDays(3))
        .reviewed(d0.addDays(4));
    expect(fin.done, isTrue);
    final r = dueOn([a, future, b, fin, c], d0.addDays(3));
    expect(r.map((m) => m.id), ['c', 'b', 'a']);
  });

  test('mistake validation', () {
    expect(() => raw(note: ''), throwsFormatException);
    expect(() => raw(note: '   '), throwsFormatException);
    expect(() => raw(note: 'a' * 281), throwsFormatException);
    expect(raw(note: 'a' * 280).note.length, 280);
    expect(() => raw(step: 4), throwsFormatException);
    expect(() => raw(step: -1), throwsFormatException);
    expect(() => raw(doneDay: d0), throwsFormatException);
    expect(() => raw(dueDay: null), throwsFormatException);
    expect(raw(dueDay: null, doneDay: d0).done, isTrue);
  });

  test('mistake json', () {
    final m = mk().reviewed(d0.addDays(1));
    final j = m.toJson();
    final back = Mistake.fromJson(j);
    expect(back.id, 'm');
    expect(back.course, ExamCourse.tarih);
    expect(back.topicId, 'tarih.1');
    expect(back.note, 'not');
    expect(back.source, MistakeSource.deneme);
    expect(back.createdAt, m.createdAt);
    expect(back.createdDay, d0);
    expect(back.step, 1);
    expect(back.dueDay, m.dueDay);
    expect(back.doneDay, isNull);
    final noTopic = Mistake.fromJson({...j, 'topicId': null});
    expect(noTopic.topicId, isNull);
    for (final k in [
      'id',
      'course',
      'note',
      'source',
      'createdAt',
      'createdDay',
      'step',
    ]) {
      expect(
        () => Mistake.fromJson({...j}..remove(k)),
        throwsFormatException,
        reason: k,
      );
    }
    expect(() => Mistake.fromJson({...j, 'step': '1'}), throwsFormatException);
    expect(() => Mistake.fromJson({...j, 'note': 5}), throwsFormatException);
    expect(
      () => Mistake.fromJson({...j, 'dueDay': 'x'}),
      throwsFormatException,
    );
    expect(() => Mistake.fromJson({...j, 'topicId': 3}), throwsFormatException);
  });

  test('copyWith edits content only', () {
    final m = mk().reviewed(d0.addDays(1));
    final c = m.copyWith(note: 'yeni', course: ExamCourse.din, topicId: null);
    expect(c.note, 'yeni');
    expect(c.course, ExamCourse.din);
    expect(c.topicId, isNull);
    expect(c.step, m.step);
    expect(c.dueDay, m.dueDay);
    expect(c.createdDay, m.createdDay);
    final keep = m.copyWith(source: MistakeSource.kitap);
    expect(keep.topicId, 'tarih.1');
    expect(keep.source, MistakeSource.kitap);
    expect(() => m.copyWith(note: ' '), throwsFormatException);
  });
}
