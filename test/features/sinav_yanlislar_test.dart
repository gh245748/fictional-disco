import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mesk/data/db.dart';
import 'package:mesk/data/exam_repos.dart';
import 'package:mesk/domain/day.dart';
import 'package:mesk/domain/exam/exam_models.dart';
import 'package:mesk/domain/exam/exam_template.dart';
import 'package:mesk/domain/exam/mistakes.dart';
import 'package:mesk/domain/exam/topic_models.dart';
import 'package:mesk/domain/exam/topics_soz.dart';
import 'package:mesk/domain/format.dart' show trUpper;
import 'package:mesk/features/sinav/yanlis_form_screen.dart';
import 'package:mesk/features/sinav/yanlislar_screen.dart';

import '../support/app_harness.dart';
import '../support/demo_data.dart';
import '../support/golden.dart';
import '../support/text_scale.dart';

Finder _key(String k) => find.byKey(ValueKey(k));

const _today = LocalDay(2026, 11, 21);

Mistake _m(
  String id, {
  required LocalDay? due,
  int step = 0,
  ExamCourse course = ExamCourse.tarih,
  String? topicId,
  String note = 'Not',
  MistakeSource source = MistakeSource.deneme,
  LocalDay? done,
  int hour = 12,
}) => Mistake(
  id: id,
  course: course,
  topicId: topicId,
  note: note,
  source: source,
  createdAt: DateTime.utc(2026, 11, 10, hour),
  createdDay: const LocalDay(2026, 11, 10),
  step: step,
  dueDay: due,
  doneDay: done,
);

final _tarih1 = builtInTopicId(ExamCourse.tarih, 0);
final _tarih2 = builtInTopicId(ExamCourse.tarih, 1);

String _topicName(ExamCourse c, int i) => topicsFor(c, const {})[i].name;

/// Due today (step 1), overdue by 4 days (step 0), due in 3 days (step 2).
final _three = [
  _m('today', due: _today, step: 1, note: 'Bugün vadeli not', topicId: _tarih1),
  _m(
    'over',
    due: const LocalDay(2026, 11, 17),
    note: 'Gecikmiş not',
    course: ExamCourse.felsefe,
    source: MistakeSource.kitap,
  ),
  _m(
    'later',
    due: const LocalDay(2026, 11, 24),
    step: 2,
    note: 'Sonraki not',
    hour: 13,
  ),
];

Future<void> Function(MeskDb) _seed({
  List<Mistake> mistakes = const [],
  List<TopicState> topics = const [],
  List<MockExam> exams = const [],
}) => (db) async {
  await seedDemo(db);
  for (final m in mistakes) {
    await MistakesRepo(db).put(m);
  }
  for (final s in topics) {
    await TopicStatesRepo(db).put(s);
  }
  for (final e in exams) {
    await MockExamsRepo(db).put(e);
  }
};

Future<void> _open(
  WidgetTester t,
  MeskDb db,
  String location, {
  double height = 1600,
}) async {
  await pumpMeskApp(t, db, location);
  setPhoneView(t, height: height);
  await settleUntil(
    t,
    () =>
        _key('yanlislar-screen').evaluate().isNotEmpty ||
        _key('yanlis-form').evaluate().isNotEmpty ||
        _key('sinav-screen').evaluate().isNotEmpty ||
        find.text('Deneme').evaluate().isNotEmpty,
  );
  await t.pumpAndSettle();
}

/// Lets the database stream deliver, then rebuilds.
Future<void> _settle(WidgetTester t) async {
  await t.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 50)),
  );
  await t.pumpAndSettle();
}

Future<void> _tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await _settle(t);
}

Future<void> _enter(WidgetTester t, String key, String text) async {
  await t.enterText(_key(key), text);
  await t.pump();
}

Future<List<Mistake>> _saved(WidgetTester t, MeskDb db) async =>
    (await t.runAsync(() => MistakesRepo(db).all()))!;

Future<Mistake> _one(WidgetTester t, MeskDb db, String id) async =>
    (await _saved(t, db)).singleWhere((m) => m.id == id);

/// The ids of the rows under [label], in order.
List<String> _rowsUnder(WidgetTester t, String label) {
  final labels = ['Bugün tekrar', 'Sıradakiler'];
  final y = t.getTopLeft(find.text(trUpper(label))).dy;
  final next = [
    for (final l in labels)
      if (l != label && find.text(trUpper(l)).evaluate().isNotEmpty)
        t.getTopLeft(find.text(trUpper(l))).dy,
  ].where((v) => v > y);
  final end = next.isEmpty
      ? double.infinity
      : next.reduce((a, b) => a < b ? a : b);
  final rows = <MapEntry<double, String>>[];
  for (final e
      in find
          .byWidgetPredicate(
            (w) =>
                w.key is ValueKey<String> &&
                (w.key! as ValueKey<String>).value.startsWith('mistake-') &&
                !(w.key! as ValueKey<String>).value.startsWith(
                  'mistake-review',
                ) &&
                !(w.key! as ValueKey<String>).value.startsWith('mistake-fail'),
          )
          .evaluate()) {
    final top = t.getTopLeft(find.byWidget(e.widget)).dy;
    if (top > y && top < end) {
      rows.add(
        MapEntry(top, (e.widget.key! as ValueKey<String>).value.substring(8)),
      );
    }
  }
  rows.sort((a, b) => a.key.compareTo(b.key));
  return [for (final r in rows) r.value];
}

void main() {
  group('form', () {
    testWidgets('add mistake with topic and default source', (t) async {
      final db = await openTestDb(t, seed: _seed());
      await _open(t, db, '/sinav/yanlis/yeni?kaynak=kitap&ders=felsefe');
      // The course and the source come from the query.
      expect(t.widget<ChoiceChip>(_key('y-course-felsefe')).selected, isTrue);
      expect(t.widget<ChoiceChip>(_key('y-source-kitap')).selected, isTrue);
      await _tap(t, _key('y-course-tarih'));
      await _tap(t, _key('y-source-deneme'));
      await _tap(t, _key('y-topic'));
      await _tap(t, _key('y-topic-$_tarih2'));
      await _enter(t, 'y-note', '  Kanunname-i Âl-i Osman karıştı  ');
      await _tap(t, _key('y-save'));
      final m = (await _saved(t, db)).single;
      expect(m.course, ExamCourse.tarih);
      expect(m.topicId, _tarih2);
      expect(m.note, 'Kanunname-i Âl-i Osman karıştı');
      expect(m.source, MistakeSource.deneme);
      expect(m.step, 0);
      expect(m.dueDay, _today.addDays(1));
      expect(find.text('Yanlış eklendi. Yarın tekrar sırası gelir.'), findsOne);
    });

    testWidgets('default source is deneme and course tarih', (t) async {
      final db = await openTestDb(t, seed: _seed());
      await _open(t, db, '/sinav/yanlis/yeni');
      expect(t.widget<ChoiceChip>(_key('y-course-tarih')).selected, isTrue);
      expect(t.widget<ChoiceChip>(_key('y-source-deneme')).selected, isTrue);
      expect(find.text('Konu yok'), findsOneWidget);
    });

    testWidgets('empty and long note errors', (t) async {
      final db = await openTestDb(t, seed: _seed());
      await _open(t, db, '/sinav/yanlis/yeni');
      expect(find.text('Not yaz'), findsNothing);
      await _tap(t, _key('y-save'));
      expect(find.text('Not yaz'), findsOneWidget);
      expect(await _saved(t, db), isEmpty);
      await _enter(t, 'y-note', '   ');
      await _tap(t, _key('y-save'));
      expect(find.text('Not yaz'), findsOneWidget);
      await _enter(t, 'y-note', 'a' * 281);
      expect(find.text('Not yaz'), findsNothing);
      expect(find.text('En fazla 280 karakter'), findsOneWidget);
      expect(find.text('281/280'), findsOneWidget);
      await _tap(t, _key('y-save'));
      expect(await _saved(t, db), isEmpty);
      await _enter(t, 'y-note', 'a' * 280);
      expect(find.text('En fazla 280 karakter'), findsNothing);
      expect(find.text('280/280'), findsOneWidget);
      await _tap(t, _key('y-save'));
      expect(await _saved(t, db), hasLength(1));
    });

    testWidgets('course change resets topic', (t) async {
      final db = await openTestDb(t, seed: _seed());
      await _open(t, db, '/sinav/yanlis/yeni');
      await _tap(t, _key('y-topic'));
      await _tap(t, _key('y-topic-$_tarih1'));
      expect(find.text(_topicName(ExamCourse.tarih, 0)), findsOneWidget);
      await _tap(t, _key('y-course-felsefe'));
      expect(find.text(_topicName(ExamCourse.tarih, 0)), findsNothing);
      expect(find.text('Konu yok'), findsOneWidget);
      // The picker now offers Felsefe topics only.
      await _tap(t, _key('y-topic'));
      expect(_key('y-topic-$_tarih1'), findsNothing);
      expect(
        _key('y-topic-${builtInTopicId(ExamCourse.felsefe, 0)}'),
        findsOneWidget,
      );
    });

    testWidgets('oturdu topic becomes tekrar lazım after adding', (t) async {
      final db = await openTestDb(
        t,
        seed: _seed(
          topics: [
            TopicState(
              id: _tarih1,
              course: ExamCourse.tarih,
              createdAt: DateTime.utc(2026, 11, 1),
              status: TopicStatus.oturdu,
            ),
          ],
        ),
      );
      await _open(t, db, '/sinav/yanlis/yeni');
      await _tap(t, _key('y-topic'));
      await _tap(t, _key('y-topic-$_tarih1'));
      await _enter(t, 'y-note', 'Yine karıştırdım');
      await _tap(t, _key('y-save'));
      final s = (await t.runAsync(() => TopicStatesRepo(db).get(_tarih1)))!;
      expect(s.status, TopicStatus.tekrarLazim);
    });

    testWidgets('edit keeps schedule', (t) async {
      final db = await openTestDb(
        t,
        seed: _seed(
          mistakes: [
            _m('e', due: const LocalDay(2026, 11, 24), step: 2, note: 'Eski'),
          ],
        ),
      );
      await _open(t, db, '/sinav/yanlis/e');
      expect(find.text('Yanlışı düzenle'), findsOneWidget);
      expect(find.text('Eski'), findsOneWidget);
      await _enter(t, 'y-note', 'Yeni not');
      await _tap(t, _key('y-source-kitap'));
      await _tap(t, _key('y-course-din'));
      await _tap(t, _key('y-save'));
      final m = await _one(t, db, 'e');
      expect(m.note, 'Yeni not');
      expect(m.source, MistakeSource.kitap);
      expect(m.course, ExamCourse.din);
      expect(m.step, 2);
      expect(m.dueDay, const LocalDay(2026, 11, 24));
    });

    testWidgets('edit builds on the latest stored mistake', (t) async {
      final db = await openTestDb(
        t,
        seed: _seed(
          mistakes: [_m('e', due: _today, step: 1, note: 'Eski')],
        ),
      );
      await _open(t, db, '/sinav/yanlis/e');
      // The mistake is reviewed while the form is open.
      await t.runAsync(
        () => MistakesRepo(db).put(_m('e', due: _today.addDays(7), step: 2)),
      );
      await _enter(t, 'y-note', 'Düzeltildi');
      await _tap(t, _key('y-save'));
      final m = await _one(t, db, 'e');
      expect(m.note, 'Düzeltildi');
      expect(m.step, 2);
      expect(m.dueDay, _today.addDays(7));
    });

    testWidgets('a hidden current topic stays selectable on edit', (t) async {
      final db = await openTestDb(
        t,
        seed: _seed(
          mistakes: [_m('e', due: _today, topicId: _tarih1)],
          topics: [
            TopicState(
              id: _tarih1,
              course: ExamCourse.tarih,
              createdAt: DateTime.utc(2026, 11, 1),
              hidden: true,
            ),
          ],
        ),
      );
      await _open(t, db, '/sinav/yanlis/e');
      expect(find.text(_topicName(ExamCourse.tarih, 0)), findsOneWidget);
      await _tap(t, _key('y-topic'));
      expect(_key('y-topic-$_tarih1'), findsOneWidget);
      expect(_key('y-topic-$_tarih2'), findsOneWidget);
      await _tap(t, _key('y-topic-none'));
      await _tap(t, _key('y-save'));
      expect((await _one(t, db, 'e')).topicId, isNull);
    });

    testWidgets('delete asks and removes', (t) async {
      final db = await openTestDb(
        t,
        seed: _seed(mistakes: [_m('d', due: _today)]),
      );
      await _open(t, db, '/sinav/yanlis/d');
      expect(_key('y-delete'), findsOneWidget);
      await _tap(t, _key('y-delete'));
      expect(find.text('Yanlışı sil?'), findsOneWidget);
      await _tap(t, find.text('Vazgeç'));
      expect(await _saved(t, db), hasLength(1));
      await _tap(t, _key('y-delete'));
      await _tap(t, find.text('Sil').last);
      expect(await _saved(t, db), isEmpty);
      // Opened by `go`, with nothing under it: back on the list, not on
      // "Yanlış bulunamadı.".
      expect(currentLocation(t), '/sinav/yanlislar');
      expect(find.text('Yanlış bulunamadı.'), findsNothing);
      expect(_key('yanlislar-screen'), findsOneWidget);
    });

    testWidgets('new form has no delete', (t) async {
      final db = await openTestDb(t, seed: _seed());
      await _open(t, db, '/sinav/yanlis/yeni');
      expect(_key('y-delete'), findsNothing);
    });
  });

  group('list', () {
    testWidgets('due list and actions', (t) async {
      final db = await openTestDb(t, seed: _seed(mistakes: _three));
      await _open(t, db, '/sinav/yanlislar');
      expect(find.text('Yanlış defteri'), findsOneWidget);
      // Oldest due first.
      expect(_rowsUnder(t, 'Bugün tekrar'), ['over', 'today']);
      expect(_rowsUnder(t, 'Sıradakiler'), ['later']);
      expect(find.text('3 gün sonra'), findsOneWidget);
      expect(_key('mistake-review-later'), findsNothing);
      expect(_key('mistake-fail-later'), findsNothing);
      // Overdue at step 0: the next interval counts from today.
      await _tap(t, _key('mistake-review-over'));
      final over = await _one(t, db, 'over');
      expect(over.step, 1);
      expect(over.dueDay, _today.addDays(3));
      expect(_rowsUnder(t, 'Bugün tekrar'), ['today']);
      expect(_rowsUnder(t, 'Sıradakiler'), ['over', 'later']);
      expect(find.text('3 gün sonra'), findsNWidgets(2));
      await _tap(t, _key('mistake-fail-today'));
      final today = await _one(t, db, 'today');
      expect(today.step, 0);
      expect(today.dueDay, _today.addDays(1));
      expect(find.text('Yarın'), findsOneWidget);
      expect(find.text('Bugün tekrar yok.'), findsOneWidget);
    });

    testWidgets('row shows course, topic, note, source and step', (t) async {
      final db = await openTestDb(t, seed: _seed(mistakes: _three));
      await _open(t, db, '/sinav/yanlislar');
      expect(
        find.text('Tarih · ${_topicName(ExamCourse.tarih, 0)}'),
        findsOneWidget,
      );
      // No topic: the course only.
      expect(find.text('Felsefe'), findsOneWidget);
      expect(find.text('Adım 2/4'), findsNWidgets(1));
      expect(find.text('Adım 1/4'), findsOneWidget);
      expect(find.text('Adım 3/4'), findsOneWidget);
      expect(find.text('Kitap'), findsOneWidget);
    });

    testWidgets('last step completes', (t) async {
      final db = await openTestDb(
        t,
        seed: _seed(mistakes: [_m('last', due: _today, step: 3)]),
      );
      await _open(t, db, '/sinav/yanlislar');
      expect(find.text('Tamamlananlar (1)'), findsNothing);
      await _tap(t, _key('mistake-review-last'));
      expect(
        find.text('Tamamlandı. Bu yanlış artık sorulmayacak.'),
        findsOneWidget,
      );
      final m = await _one(t, db, 'last');
      expect(m.done, isTrue);
      expect(m.doneDay, _today);
      expect(find.text('Tamamlananlar (1)'), findsOneWidget);
      // Collapsed by default; a tap opens it.
      expect(_key('mistake-last'), findsNothing);
      await _tap(t, find.text('Tamamlananlar (1)'));
      expect(_key('mistake-last'), findsOneWidget);
      expect(_key('mistake-review-last'), findsNothing);
    });

    testWidgets('a step before the last says nothing', (t) async {
      final db = await openTestDb(
        t,
        seed: _seed(mistakes: [_m('x', due: _today, step: 2)]),
      );
      await _open(t, db, '/sinav/yanlislar');
      await _tap(t, _key('mistake-review-x'));
      expect(find.textContaining('Tamamlandı'), findsNothing);
    });

    testWidgets('empty state', (t) async {
      final db = await openTestDb(t, seed: _seed());
      await _open(t, db, '/sinav/yanlislar');
      expect(find.text('Henüz yanlış yok.'), findsOneWidget);
      await _tap(t, _key('yanlis-add'));
      expect(currentLocation(t), '/sinav/yanlis/yeni');
    });

    testWidgets('tapping a row opens it', (t) async {
      final db = await openTestDb(t, seed: _seed(mistakes: _three));
      await _open(t, db, '/sinav/yanlislar');
      await _tap(t, find.text('Sonraki not'));
      expect(currentLocation(t), '/sinav/yanlis/later');
    });
  });

  group('sinav and deneme', () {
    testWidgets('sinav section shows due count and empty copy', (t) async {
      final db = await openTestDb(t, seed: _seed());
      await _open(t, db, '/sinav');
      expect(find.text('TEKRAR'), findsOneWidget);
      expect(find.text('Bugün tekrar yok.'), findsOneWidget);
      await _tap(t, _key('tekrar-defter'));
      expect(currentLocation(t), '/sinav/yanlislar');
    });

    testWidgets('sinav section lists up to three due rows', (t) async {
      final db = await openTestDb(
        t,
        seed: _seed(
          mistakes: [
            for (var i = 0; i < 4; i++)
              _m('d$i', due: _today.addDays(-i), hour: 10 + i),
            _m('later', due: _today.addDays(2)),
          ],
        ),
      );
      await _open(t, db, '/sinav', height: 3200);
      expect(find.text('Bugün 4 tekrar'), findsOneWidget);
      expect(_key('mistake-d3'), findsOneWidget);
      expect(_key('mistake-d2'), findsOneWidget);
      expect(_key('mistake-d1'), findsOneWidget);
      expect(_key('mistake-d0'), findsNothing);
      expect(_key('mistake-later'), findsNothing);
      await _tap(t, _key('mistake-review-d3'));
      expect((await _one(t, db, 'd3')).step, 1);
      expect(find.text('Bugün 3 tekrar'), findsOneWidget);
      await _tap(t, _key('tekrar-add'));
      expect(currentLocation(t), '/sinav/yanlis/yeni');
    });

    testWidgets('deneme detail opens form with kaynak deneme', (t) async {
      final tyt = MockExam(
        id: 'tyt1',
        type: ExamTestType.tyt,
        day: _today,
        sections: const [
          SectionResult(
            sectionId: 'tyt-turkce',
            questions: 40,
            correct: 30,
            wrong: 8,
          ),
        ],
        createdAt: DateTime.utc(2026, 11, 20, 12),
      );
      final brans = MockExam(
        id: 'br1',
        type: ExamTestType.brans,
        day: _today,
        sections: const [],
        course: ExamCourse.felsefe,
        result: const CourseResult(questions: 20, correct: 12, wrong: 4),
        createdAt: DateTime.utc(2026, 11, 20, 13),
      );
      final db = await openTestDb(t, seed: _seed(exams: [tyt, brans]));
      await _open(t, db, '/sinav/deneme/tyt1');
      await _tap(t, _key('deneme-yanlis'));
      expect(currentLocation(t), '/sinav/yanlis/yeni?kaynak=deneme');
      await _open(t, db, '/sinav/deneme/br1');
      await _tap(t, _key('deneme-yanlis'));
      expect(
        currentLocation(t),
        '/sinav/yanlis/yeni?kaynak=deneme&ders=felsefe',
      );
      expect(t.widget<ChoiceChip>(_key('y-course-felsefe')).selected, isTrue);
    });
  });

  group('text scale', () {
    testWidgets('screens fit at 1.3', (t) async {
      setTextScale13(t);
      final db = await openTestDb(
        t,
        seed: _seed(
          mistakes: [
            ..._three,
            _m('long', due: _today, note: 'Uzun not ' * 30),
            _m('done', due: null, done: _today, step: 3),
          ],
        ),
      );
      for (final loc in [
        '/sinav/yanlislar',
        '/sinav/yanlis/yeni',
        '/sinav/yanlis/long',
        '/sinav',
      ]) {
        await _open(t, db, loc, height: 844);
        await expectFitsWhileScrolling(t, reason: loc);
      }
      await _open(t, db, '/sinav/yanlislar', height: 844);
      await tapVisible(t, find.textContaining('Tamamlananlar'));
      await expectFitsWhileScrolling(t, reason: 'done open');
    });
  });

  group('goldens', () {
    testWidgets('yanlislar', (t) async {
      final db = await openTestDb(
        t,
        seed: _seed(
          mistakes: [
            ..._three,
            _m(
              'long',
              due: _today,
              step: 2,
              course: ExamCourse.din,
              note:
                  'Kader ile cebir arasındaki farkı karıştırdım; Mutezile ve '
                  'Cebriyye görüşlerini yanlış eşleştirdim, tekrar bakmalıyım.',
              source: MistakeSource.kitap,
            ),
            _m('done', due: null, done: _today, step: 3),
          ],
        ),
      );
      await pumpPhone(
        t,
        const YanlislarScreen(),
        overrides: appOverrides(db, demoClock()),
        height: 1300,
      );
      await _settle(t);
      await expectGolden(t, 'yanlislar');
    }, tags: 'golden');

    testWidgets('yanlis_form', (t) async {
      final db = await openTestDb(t, seed: _seed());
      await pumpPhone(
        t,
        const YanlisFormScreen(source: MistakeSource.kitap),
        overrides: appOverrides(db, demoClock()),
        height: 900,
      );
      await _settle(t);
      await t.tap(_key('y-topic'));
      await t.pumpAndSettle();
      await t.tap(_key('y-topic-$_tarih2'));
      await t.pumpAndSettle();
      await t.enterText(_key('y-note'), 'Lale Devri ile Tanzimat karıştı');
      await t.pumpAndSettle();
      await expectGolden(t, 'yanlis_form');
    }, tags: 'golden');
  });
}
