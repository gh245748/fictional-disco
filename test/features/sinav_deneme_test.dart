import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mesk/data/db.dart';
import 'package:mesk/data/exam_repos.dart';
import 'package:mesk/domain/day.dart';
import 'package:mesk/domain/exam/exam_models.dart';
import 'package:mesk/domain/exam/exam_template.dart';
import 'package:mesk/features/sinav/deneme_detail_screen.dart';
import 'package:mesk/features/sinav/deneme_form_screen.dart';

import '../support/app_harness.dart';
import '../support/demo_data.dart';
import '../support/golden.dart';
import '../support/text_scale.dart';

Finder _key(String k) => find.byKey(ValueKey(k));

MockExam _exam(
  String id, {
  ExamTestType type = ExamTestType.tyt,
  LocalDay day = const LocalDay(2026, 11, 10),
  String? name,
  DateTime? createdAt,
  List<SectionResult>? sections,
  ExamCourse? course,
  CourseResult? result,
}) => MockExam(
  id: id,
  type: type,
  day: day,
  name: name,
  sections:
      sections ??
      (type == ExamTestType.brans
          ? const []
          : const [
              SectionResult(
                sectionId: 'tyt-turkce',
                questions: 40,
                correct: 30,
                wrong: 8,
              ),
            ]),
  course: course,
  result: result,
  createdAt: createdAt ?? DateTime.utc(2026, 11, 10, 12),
);

Future<void> Function(MeskDb) _seed({
  ExamSettings? settings,
  List<MockExam> exams = const [],
}) => (db) async {
  await seedDemo(db);
  if (settings != null) await ExamMetaRepo(db).putSettings(settings);
  for (final e in exams) {
    await MockExamsRepo(db).put(e);
  }
};

Future<List<MockExam>> _saved(WidgetTester t, MeskDb db) async =>
    (await t.runAsync(() => MockExamsRepo(db).all()))!;

Future<void> _open(
  WidgetTester t,
  MeskDb db,
  String location, {
  double height = 3200,
}) async {
  await pumpMeskApp(t, db, location);
  setPhoneView(t, height: height);
  await settleUntil(
    t,
    () =>
        _key('deneme-save').evaluate().isNotEmpty ||
        _key('deneme-edit').evaluate().isNotEmpty ||
        _key('deneme-list').evaluate().isNotEmpty,
  );
}

Future<void> _enter(WidgetTester t, String key, String text) async {
  await t.enterText(_key(key), text);
  await t.pump();
}

Future<void> _tapKey(WidgetTester t, String key) async {
  await t.ensureVisible(_key(key));
  await t.pumpAndSettle();
  await t.tap(_key(key));
  await t.pumpAndSettle();
}

Future<void> _save(WidgetTester t) async {
  await _tapKey(t, 'deneme-save');
  await t.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 50)),
  );
  await t.pumpAndSettle();
}

String _fieldText(WidgetTester t, String key) =>
    t.widget<TextField>(_key(key)).controller!.text;

Future<void> _fillTyt(WidgetTester t) async {
  await _enter(t, 'sec-tyt-turkce-d', '30');
  await _enter(t, 'sec-tyt-turkce-y', '8');
  await _enter(t, 'sec-tyt-sosyal-d', '12');
  await _enter(t, 'sec-tyt-sosyal-y', '4');
  await _enter(t, 'sec-tyt-matematik-d', '20');
  await _enter(t, 'sec-tyt-matematik-y', '4');
  await _enter(t, 'sec-tyt-fen-d', '10');
  await _enter(t, 'sec-tyt-fen-y', '0');
}

void main() {
  group('form', () {
    testWidgets('tyt deneme saves with nets', (t) async {
      final db = await openTestDb(
        t,
        seed: _seed(
          settings: ExamSettings(countOverrides: {'tyt-turkce.turkce': 38}),
        ),
      );
      await _open(t, db, '/sinav/deneme/yeni');
      expect(find.text('38 soru'), findsOneWidget);
      await _fillTyt(t);
      expect(find.text('Boş 0 · Net 28,00'), findsOneWidget);
      expect(find.text('Toplam net 68,00'), findsOneWidget);
      await _enter(t, 'deneme-name', 'Bilfen 3');
      await _save(t);
      final exams = await _saved(t, db);
      expect(exams, hasLength(1));
      final e = exams.single;
      expect(e.type, ExamTestType.tyt);
      expect(e.name, 'Bilfen 3');
      expect(e.day, const LocalDay(2026, 11, 21));
      expect(e.sections.map((s) => s.sectionId), [
        'tyt-turkce',
        'tyt-sosyal',
        'tyt-matematik',
        'tyt-fen',
      ]);
      expect(e.sections.first.questions, 38);
      expect(e.sections.first.correct, 30);
      expect(e.sections.first.wrong, 8);
      expect(e.net, 68);
    });

    testWidgets('the type query opens ayt', (t) async {
      final db = await openTestDb(t, seed: _seed());
      await _open(t, db, '/sinav/deneme/yeni?tur=ayt');
      expect(_key('sec-ayt-sos2-d'), findsOneWidget);
      expect(_key('sec-tyt-turkce-d'), findsNothing);
    });

    testWidgets('d plus y over count blocks save', (t) async {
      final db = await openTestDb(t, seed: _seed());
      await _open(t, db, '/sinav/deneme/yeni');
      await _fillTyt(t);
      await _enter(t, 'sec-tyt-turkce-d', '35');
      await _enter(t, 'sec-tyt-turkce-y', '6');
      expect(find.text('Doğru + yanlış en fazla 40 olabilir.'), findsOne);
      await _save(t);
      expect(find.text('Doğru + yanlış en fazla 40 olabilir.'), findsOne);
      expect(await _saved(t, db), isEmpty);
      expect(currentLocation(t), '/sinav/deneme/yeni');
    });

    testWidgets('empty and invalid fields show errors', (t) async {
      final db = await openTestDb(t, seed: _seed());
      await _open(t, db, '/sinav/deneme/yeni');
      await _save(t);
      // Every empty field says so, once per section.
      expect(find.text('Sayı gir.'), findsNWidgets(4));
      expect(await _saved(t, db), isEmpty);

      await _fillTyt(t);
      await _enter(t, 'sec-tyt-turkce-d', 'abc');
      await _enter(t, 'sec-tyt-sosyal-y', '-2');
      await _enter(t, 'sec-tyt-fen-d', '1,5');
      expect(find.text('Geçerli bir sayı gir.'), findsNWidgets(3));
      await _save(t);
      expect(await _saved(t, db), isEmpty);
    });

    testWidgets('split sums into section', (t) async {
      final db = await openTestDb(t, seed: _seed());
      await _open(t, db, '/sinav/deneme/yeni');
      await _fillTyt(t);
      await _tapKey(t, 'split-tyt-sosyal');
      await _enter(t, 'c-tyt-sosyal-tarih-d', '4');
      await _enter(t, 'c-tyt-sosyal-tarih-y', '1');
      await _enter(t, 'c-tyt-sosyal-cografya-d', '3');
      await _enter(t, 'c-tyt-sosyal-cografya-y', '0');
      await _enter(t, 'c-tyt-sosyal-felsefe-d', '5');
      await _enter(t, 'c-tyt-sosyal-felsefe-y', '0');
      await _enter(t, 'c-tyt-sosyal-din-d', '2');
      await _enter(t, 'c-tyt-sosyal-din-y', '2');
      expect(_fieldText(t, 'sec-tyt-sosyal-d'), '14');
      expect(_fieldText(t, 'sec-tyt-sosyal-y'), '3');
      expect(t.widget<TextField>(_key('sec-tyt-sosyal-d')).readOnly, isTrue);
      await _save(t);
      final s = (await _saved(t, db)).single.sections[1];
      expect(s.correct, 14);
      expect(s.wrong, 3);
      expect(s.split![ExamCourse.tarih]!.correct, 4);
      expect(s.split![ExamCourse.tarih]!.questions, 5);
      expect(s.split![ExamCourse.din]!.wrong, 2);
    });

    testWidgets('split off again brings back the typed section values', (
      t,
    ) async {
      final db = await openTestDb(t, seed: _seed());
      await _open(t, db, '/sinav/deneme/yeni');
      await _fillTyt(t);
      await _tapKey(t, 'split-tyt-sosyal');
      // While split, the section shows the course sums: none yet.
      expect(_fieldText(t, 'sec-tyt-sosyal-d'), '');
      await _enter(t, 'c-tyt-sosyal-tarih-d', '4');
      await _tapKey(t, 'split-tyt-sosyal');
      expect(_fieldText(t, 'sec-tyt-sosyal-d'), '12');
      expect(_fieldText(t, 'sec-tyt-sosyal-y'), '4');
      expect(t.widget<TextField>(_key('sec-tyt-sosyal-d')).readOnly, isFalse);
      await _save(t);
      final s = (await _saved(t, db)).single.sections[1];
      expect(s.correct, 12);
      expect(s.wrong, 4);
      expect(s.split, isNull);
    });

    testWidgets('next moves through the fields in order, done on the last', (
      t,
    ) async {
      final db = await openTestDb(t, seed: _seed());
      await _open(t, db, '/sinav/deneme/yeni');
      TextField field(String k) => t.widget<TextField>(_key(k));
      bool focused(String k) => field(k).focusNode!.hasFocus;
      Future<void> next() async {
        await t.testTextInput.receiveAction(TextInputAction.next);
        await t.pump();
      }

      expect(field('deneme-name').textInputAction, TextInputAction.next);
      expect(field('sec-tyt-turkce-d').textInputAction, TextInputAction.next);
      expect(field('sec-tyt-fen-y').textInputAction, TextInputAction.done);

      await t.tap(_key('deneme-name'));
      await t.pump();
      await next();
      expect(focused('sec-tyt-turkce-d'), isTrue);
      await next();
      expect(focused('sec-tyt-turkce-y'), isTrue);
      await next();
      expect(focused('sec-tyt-sosyal-d'), isTrue);
      await next();
      expect(focused('sec-tyt-sosyal-y'), isTrue);
      // Past the "Derslere ayır" switch, to the next section.
      await next();
      expect(focused('sec-tyt-matematik-d'), isTrue);

      // Split: the read-only sums are skipped, the course fields follow.
      await _tapKey(t, 'split-tyt-sosyal');
      expect(field('sec-tyt-sosyal-d').canRequestFocus, isFalse);
      await t.tap(_key('sec-tyt-turkce-y'));
      await t.pump();
      await next();
      expect(focused('c-tyt-sosyal-tarih-d'), isTrue);
      await next();
      expect(focused('c-tyt-sosyal-tarih-y'), isTrue);
      await next();
      expect(focused('c-tyt-sosyal-cografya-d'), isTrue);
    });

    testWidgets('branş fields go soru sayısı, doğru, yanlış', (t) async {
      final db = await openTestDb(t, seed: _seed());
      await _open(t, db, '/sinav/deneme/yeni?tur=brans');
      await t.tap(_key('brans-q'));
      await t.pump();
      await t.testTextInput.receiveAction(TextInputAction.next);
      await t.pump();
      expect(t.widget<TextField>(_key('brans-d')).focusNode!.hasFocus, isTrue);
      await t.testTextInput.receiveAction(TextInputAction.next);
      await t.pump();
      expect(t.widget<TextField>(_key('brans-y')).focusNode!.hasFocus, isTrue);
      expect(
        t.widget<TextField>(_key('brans-y')).textInputAction,
        TextInputAction.done,
      );
    });

    testWidgets('a split course over its count blocks save', (t) async {
      final db = await openTestDb(t, seed: _seed());
      await _open(t, db, '/sinav/deneme/yeni');
      await _fillTyt(t);
      await _tapKey(t, 'split-tyt-sosyal');
      await _enter(t, 'c-tyt-sosyal-tarih-d', '5');
      await _enter(t, 'c-tyt-sosyal-tarih-y', '1');
      expect(find.text('Doğru + yanlış en fazla 5 olabilir.'), findsOne);
      await _save(t);
      expect(await _saved(t, db), isEmpty);
    });

    testWidgets('brans deneme', (t) async {
      final db = await openTestDb(t, seed: _seed());
      await _open(t, db, '/sinav/deneme/yeni?tur=brans');
      await _tapKey(t, 'brans-course-tarih');
      await _enter(t, 'brans-q', '20');
      await _enter(t, 'brans-d', '12');
      await _enter(t, 'brans-y', '4');
      expect(find.text('Toplam net 11,00'), findsOneWidget);
      await _save(t);
      final e = (await _saved(t, db)).single;
      expect(e.type, ExamTestType.brans);
      expect(e.course, ExamCourse.tarih);
      expect(e.result!.questions, 20);
      expect(e.net, 11);
      expect(e.sections, isEmpty);
    });

    testWidgets('brans question count and totals are checked', (t) async {
      final db = await openTestDb(t, seed: _seed());
      await _open(t, db, '/sinav/deneme/yeni?tur=brans');
      await _enter(t, 'brans-q', '0');
      await _enter(t, 'brans-d', '1');
      await _enter(t, 'brans-y', '0');
      expect(find.text('1 ile 200 arasında olmalı'), findsOneWidget);
      await _enter(t, 'brans-q', '15');
      await _enter(t, 'brans-d', '12');
      await _enter(t, 'brans-y', '4');
      expect(find.text('Doğru + yanlış en fazla 15 olabilir.'), findsOne);
      await _save(t);
      expect(await _saved(t, db), isEmpty);
    });

    testWidgets('edit keeps snapshot', (t) async {
      final old = _exam(
        'e1',
        sections: const [
          SectionResult(
            sectionId: 'tyt-turkce',
            questions: 38,
            correct: 30,
            wrong: 8,
          ),
          SectionResult(
            sectionId: 'tyt-sosyal',
            questions: 20,
            correct: 12,
            wrong: 4,
          ),
          SectionResult(
            sectionId: 'tyt-matematik',
            questions: 40,
            correct: 20,
            wrong: 4,
          ),
          SectionResult(
            sectionId: 'tyt-fen',
            questions: 20,
            correct: 10,
            wrong: 0,
          ),
        ],
      );
      // The override changed after the exam was saved.
      final db = await openTestDb(
        t,
        seed: _seed(
          exams: [old],
          settings: ExamSettings(countOverrides: {'tyt-turkce.turkce': 30}),
        ),
      );
      await _open(t, db, '/sinav/deneme/e1/duzenle');
      expect(find.text('38 soru'), findsOneWidget);
      expect(_fieldText(t, 'sec-tyt-turkce-d'), '30');
      await _enter(t, 'sec-tyt-turkce-d', '29');
      await _save(t);
      final e = (await _saved(t, db)).single;
      expect(e.id, 'e1');
      expect(e.createdAt, old.createdAt);
      expect(e.sections.first.questions, 38);
      expect(e.sections.first.correct, 29);
    });
  });

  group('detail and list', () {
    final ayt = _exam(
      'a1',
      type: ExamTestType.ayt,
      day: const LocalDay(2026, 11, 14),
      sections: const [
        SectionResult(
          sectionId: 'ayt-edeb-sos1',
          questions: 40,
          correct: 25,
          wrong: 7,
          split: {
            ExamCourse.edebiyat: CourseResult(
              questions: 24,
              correct: 16,
              wrong: 4,
            ),
            ExamCourse.tarih: CourseResult(questions: 10, correct: 6, wrong: 2),
            ExamCourse.cografya: CourseResult(
              questions: 6,
              correct: 3,
              wrong: 1,
            ),
          },
        ),
        SectionResult(
          sectionId: 'ayt-sos2',
          questions: 40,
          correct: 22,
          wrong: 10,
        ),
      ],
    );

    testWidgets('detail shows rows and totals', (t) async {
      final db = await openTestDb(t, seed: _seed(exams: [ayt]));
      await _open(t, db, '/sinav/deneme/a1');
      expect(find.text('AYT denemesi'), findsOneWidget);
      expect(find.text('Edebiyat–Sosyal Bilimler-1'), findsOneWidget);
      expect(find.text('Net 23,25'), findsOneWidget);
      expect(find.textContaining('D 16 · Y 4 · B 4 · Net 15,00'), findsOne);
      expect(find.text('Toplam net 42,75'), findsOneWidget);
    });

    testWidgets('detail title for brans and named exams', (t) async {
      final db = await openTestDb(
        t,
        seed: _seed(
          exams: [
            _exam(
              'b1',
              type: ExamTestType.brans,
              course: ExamCourse.din,
              result: const CourseResult(questions: 10, correct: 6, wrong: 0),
            ),
            _exam('n1', name: 'Bilfen 3'),
          ],
        ),
      );
      await _open(t, db, '/sinav/deneme/b1');
      expect(find.text('Din Kültürü denemesi'), findsOneWidget);
      await _open(t, db, '/sinav/deneme/n1');
      expect(find.text('Bilfen 3'), findsOneWidget);
    });

    testWidgets('delete asks and removes', (t) async {
      final db = await openTestDb(t, seed: _seed(exams: [ayt]));
      await _open(t, db, '/sinav/denemeler');
      await t.tap(_key('deneme-row-a1'));
      await t.pumpAndSettle();
      expect(currentLocation(t), '/sinav/deneme/a1');
      await _tapKey(t, 'deneme-delete');
      expect(find.text('Denemeyi sil?'), findsOneWidget);
      await t.tap(find.text('Vazgeç'));
      await t.pumpAndSettle();
      expect(await _saved(t, db), hasLength(1));

      await _tapKey(t, 'deneme-delete');
      await t.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Sil'),
        ),
      );
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await t.pumpAndSettle();
      expect(await _saved(t, db), isEmpty);
      expect(currentLocation(t), '/sinav/denemeler');
    });

    testWidgets('list is newest first', (t) async {
      final db = await openTestDb(
        t,
        seed: _seed(
          exams: [
            _exam('old', day: const LocalDay(2026, 10, 1), name: 'Eski'),
            _exam(
              'late',
              day: const LocalDay(2026, 11, 2),
              name: 'Sonra',
              createdAt: DateTime.utc(2026, 11, 2, 15),
            ),
            _exam(
              'early',
              day: const LocalDay(2026, 11, 2),
              name: 'Önce',
              createdAt: DateTime.utc(2026, 11, 2, 9),
            ),
          ],
        ),
      );
      await _open(t, db, '/sinav/denemeler');
      final y = [
        for (final n in ['Sonra', 'Önce', 'Eski'])
          t.getTopLeft(find.text(n)).dy,
      ];
      expect(y, orderedEquals([...y]..sort()));
      expect(find.text('28,00'), findsNWidgets(3));
    });
  });

  group('text scale', () {
    testWidgets('form and detail fit at 1.3', (t) async {
      setTextScale13(t);
      final db = await openTestDb(t, seed: _seed());
      await _open(t, db, '/sinav/deneme/yeni', height: 844);
      await _tapKey(t, 'split-tyt-sosyal');
      await expectFitsWhileScrolling(t, reason: 'form');
      await _open(t, db, '/sinav/deneme/yeni?tur=brans', height: 844);
      await expectFitsWhileScrolling(t, reason: 'brans');
    });

    testWidgets('detail and list fit at 1.3', (t) async {
      setTextScale13(t);
      final db = await openTestDb(
        t,
        seed: _seed(
          exams: [
            _exam(
              'a1',
              type: ExamTestType.ayt,
              name: 'Çok uzun bir deneme adı burada yazıyor',
              sections: const [
                SectionResult(
                  sectionId: 'ayt-edeb-sos1',
                  questions: 40,
                  correct: 25,
                  wrong: 7,
                  split: {
                    ExamCourse.edebiyat: CourseResult(
                      questions: 24,
                      correct: 16,
                      wrong: 4,
                    ),
                    ExamCourse.tarih: CourseResult(
                      questions: 10,
                      correct: 6,
                      wrong: 2,
                    ),
                    ExamCourse.cografya: CourseResult(
                      questions: 6,
                      correct: 3,
                      wrong: 1,
                    ),
                  },
                ),
              ],
            ),
          ],
        ),
      );
      await _open(t, db, '/sinav/deneme/a1', height: 844);
      await expectFitsWhileScrolling(t, reason: 'detail');
      await _open(t, db, '/sinav/denemeler', height: 844);
      await expectFitsWhileScrolling(t, reason: 'list');
    });
  });

  group('goldens', () {
    testWidgets('deneme_form', (t) async {
      final db = await openTestDb(t, seed: _seed());
      await pumpPhone(
        t,
        const DenemeFormScreen(type: ExamTestType.tyt),
        overrides: appOverrides(db, demoClock()),
        height: 1700,
      );
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await t.pumpAndSettle();
      await _fillTyt(t);
      await _enter(t, 'deneme-name', 'Bilfen 3');
      await _tapKey(t, 'split-tyt-sosyal');
      await _enter(t, 'c-tyt-sosyal-tarih-d', '4');
      await t.pumpAndSettle();
      await expectGolden(t, 'deneme_form');
    }, tags: 'golden');

    testWidgets('deneme_detail', (t) async {
      final db = await openTestDb(
        t,
        seed: _seed(
          exams: [
            _exam(
              'a1',
              type: ExamTestType.ayt,
              day: const LocalDay(2026, 11, 14),
              sections: const [
                SectionResult(
                  sectionId: 'ayt-edeb-sos1',
                  questions: 40,
                  correct: 25,
                  wrong: 7,
                  split: {
                    ExamCourse.edebiyat: CourseResult(
                      questions: 24,
                      correct: 16,
                      wrong: 4,
                    ),
                    ExamCourse.tarih: CourseResult(
                      questions: 10,
                      correct: 6,
                      wrong: 2,
                    ),
                    ExamCourse.cografya: CourseResult(
                      questions: 6,
                      correct: 3,
                      wrong: 1,
                    ),
                  },
                ),
                SectionResult(
                  sectionId: 'ayt-sos2',
                  questions: 40,
                  correct: 22,
                  wrong: 10,
                ),
              ],
            ),
          ],
        ),
      );
      await pumpPhone(
        t,
        const DenemeDetailScreen(examId: 'a1'),
        overrides: appOverrides(db, demoClock()),
      );
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await t.pumpAndSettle();
      await expectGolden(t, 'deneme_detail');
    }, tags: 'golden');
  });
}
