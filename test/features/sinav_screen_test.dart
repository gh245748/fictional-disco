import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mesk/data/db.dart';
import 'package:mesk/data/entries_repo.dart';
import 'package:mesk/data/exam_repos.dart';
import 'package:mesk/domain/day.dart';
import 'package:mesk/domain/exam/exam_models.dart';
import 'package:mesk/domain/exam/exam_stats.dart';
import 'package:mesk/domain/exam/exam_template.dart';
import 'package:mesk/features/sinav/net_chart_painter.dart';
import 'package:mesk/features/sinav/sinav_screen.dart';
import 'package:mesk/features/skills/progress/progress_painters.dart';
import 'package:mesk/ui/theme.dart';

import '../support/app_harness.dart';
import '../support/demo_data.dart';
import '../support/golden.dart';
import '../support/text_scale.dart';

Finder _key(String k) => find.byKey(ValueKey(k));

const _today = LocalDay(2026, 11, 21);
const _examDay = LocalDay(2027, 5, 27); // 187 days after _today

/// A TYT or AYT exam with one section of 120 (TYT) or 80 (AYT) questions.
MockExam _exam(
  String id,
  LocalDay day,
  int correct,
  int wrong, {
  ExamTestType type = ExamTestType.tyt,
}) => MockExam(
  id: id,
  type: type,
  day: day,
  sections: [
    SectionResult(
      sectionId: type == ExamTestType.tyt ? 'tyt-turkce' : 'ayt-sos2',
      questions: type == ExamTestType.tyt ? 120 : 80,
      correct: correct,
      wrong: wrong,
    ),
  ],
  createdAt: DateTime.utc(day.year, day.month, day.day, 12),
);

// TYT nets 70, 71, 69,50, 75, 70, 72,25: last five average 71,55.
final _tyt = [
  _exam('t1', const LocalDay(2026, 10, 3), 70, 0),
  _exam('t2', const LocalDay(2026, 10, 17), 71, 0),
  _exam('t3', const LocalDay(2026, 10, 31), 70, 2),
  _exam('t4', const LocalDay(2026, 11, 7), 75, 0),
  _exam('t5', const LocalDay(2026, 11, 14), 71, 4),
  _exam('t6', const LocalDay(2026, 11, 20), 73, 3),
];

// AYT nets 40, 46,50, 58.
final _ayt = [
  _exam('a1', const LocalDay(2026, 10, 10), 40, 0, type: ExamTestType.ayt),
  _exam('a2', const LocalDay(2026, 11, 1), 48, 6, type: ExamTestType.ayt),
  _exam('a3', const LocalDay(2026, 11, 15), 60, 8, type: ExamTestType.ayt),
];

QuestionLog _log(
  String id,
  LocalDay day,
  ExamCourse course,
  int solved,
  int? correct,
) => QuestionLog(
  id: id,
  day: day,
  course: course,
  solved: solved,
  correct: correct,
  createdAt: DateTime.utc(day.year, day.month, day.day, 12),
);

// Week of 16-22 November: tarih 120 (96 correct), felsefe 35 (26 correct).
// Today: 85 solved, 66 correct. The 14th is last week.
final _logs = [
  _log('q1', _today, ExamCourse.tarih, 50, 40),
  _log('q2', _today, ExamCourse.felsefe, 35, 26),
  _log('q3', const LocalDay(2026, 11, 17), ExamCourse.tarih, 70, 56),
  _log('q4', const LocalDay(2026, 11, 14), ExamCourse.din, 30, 20),
];

Future<void> Function(MeskDb) _seed({
  ExamSettings? settings,
  List<MockExam> exams = const [],
  List<QuestionLog> logs = const [],
}) => (db) async {
  await seedDemo(db);
  if (settings != null) await ExamMetaRepo(db).putSettings(settings);
  for (final e in exams) {
    await MockExamsRepo(db).put(e);
  }
  for (final l in logs) {
    await QuestionLogsRepo(db).put(l);
  }
};

final _full = ExamSettings(
  enabled: true,
  examDate: _examDay,
  targetTyt: 90,
  targetAyt: 60,
);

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
        _key('sinav-screen').evaluate().isNotEmpty ||
        _key('q-save').evaluate().isNotEmpty,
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

Future<List<QuestionLog>> _saved(WidgetTester t, MeskDb db) async =>
    (await t.runAsync(() => QuestionLogsRepo(db).all()))!;

final _chartFinder = find.byWidgetPredicate(
  (w) => w is CustomPaint && w.painter is NetChartPainter,
);

List<PixelCell> _cells(WidgetTester t) {
  final paint = t.widget<CustomPaint>(_chartFinder);
  return (paint.painter! as NetChartPainter).debugCells(
    t.getSize(_chartFinder),
  );
}

void main() {
  group('countdown', () {
    Future<void> openWith(WidgetTester t, ExamSettings s) async {
      final db = await openTestDb(t, seed: _seed(settings: s));
      await _open(t, db, '/sinav');
    }

    testWidgets('187 days', (t) async {
      await openWith(t, _full);
      expect(find.text("YKS'ye 187 gün"), findsOneWidget);
      expect(find.text('27 Mayıs 2027'), findsOneWidget);
      expect(find.text('Sınav tarihini gir'), findsNothing);
    });

    testWidgets('no date offers the setup', (t) async {
      await openWith(t, ExamSettings(enabled: true));
      expect(find.text('Sınav tarihini gir'), findsOneWidget);
      expect(find.textContaining("YKS'ye"), findsNothing);
      await _tapKey(t, 'sinav-date-set');
      expect(currentLocation(t), '/sinav/kurulum');
    });

    testWidgets('today', (t) async {
      await openWith(t, ExamSettings(enabled: true, examDate: _today));
      expect(find.text('YKS bugün'), findsOneWidget);
      expect(find.textContaining("YKS'ye"), findsNothing);
    });

    testWidgets('past', (t) async {
      await openWith(
        t,
        ExamSettings(enabled: true, examDate: const LocalDay(2026, 11, 1)),
      );
      expect(find.text('Sınav bitti'), findsOneWidget);
      expect(find.textContaining("YKS'ye"), findsNothing);
      expect(find.text('Sınav tarihini gir'), findsNothing);
    });

    testWidgets('the tune icon opens the setup', (t) async {
      await openWith(t, _full);
      await t.tap(_key('sinav-setup'));
      await t.pumpAndSettle();
      expect(currentLocation(t), '/sinav/kurulum');
    });
  });

  group('chart', () {
    testWidgets('cells hold the line, the target and the fan', (t) async {
      final db = await openTestDb(
        t,
        seed: _seed(settings: _full, exams: [..._tyt, ..._ayt]),
      );
      await _open(t, db, '/sinav');
      final cells = _cells(t);
      bool has(Color c) => cells.any((e) => e.color == c);
      expect(has(MeskColors.xp), isTrue);
      expect(has(ChartColors.target), isTrue);
      expect(has(ChartColors.fan), isTrue);
      expect(ChartColors.target, MeskColors.text);
      expect(ChartColors.fan, MeskColors.info);
    });

    testWidgets('no exam date, no fan', (t) async {
      final db = await openTestDb(
        t,
        seed: _seed(
          settings: ExamSettings(enabled: true, targetTyt: 90),
          exams: _tyt,
        ),
      );
      await _open(t, db, '/sinav');
      final cells = _cells(t);
      expect(cells.any((e) => e.color == MeskColors.xp), isTrue);
      expect(cells.any((e) => e.color == ChartColors.fan), isFalse);
      expect(find.textContaining('Sınav günü tahmini'), findsNothing);
    });

    testWidgets('fewer than two shows the hint', (t) async {
      final db = await openTestDb(
        t,
        seed: _seed(settings: _full, exams: [_tyt.first]),
      );
      await _open(t, db, '/sinav');
      expect(find.text('Grafik için en az 2 deneme gir.'), findsOneWidget);
      expect(_chartFinder, findsNothing);
    });

    test('a zero maxNet paints without NaN', () {
      const painter = NetChartPainter(
        data: NetChartData(
          points: [(0, 10), (7, 12)],
          maxNet: 0,
          spanDays: 7,
          xTicks: [(0, '1 Kas'), (7, '8 Kas')],
          target: 5,
        ),
        textScaler: TextScaler.noScaling,
      );
      final cells = painter.debugCells(const Size(312, 230));
      expect(cells, isNotEmpty);
      for (final c in cells) {
        expect(c.x.isFinite && c.y.isFinite, isTrue, reason: '$c');
      }
    });

    testWidgets('the painter paints nothing outside its size', (t) async {
      final db = await openTestDb(
        t,
        seed: _seed(settings: _full, exams: _tyt),
      );
      await _open(t, db, '/sinav');
      final size = t.getSize(_chartFinder);
      for (final c in _cells(t)) {
        expect(c.x >= 0 && c.y >= 0, isTrue, reason: '$c');
        expect(c.x * chartCell <= size.width, isTrue, reason: '$c');
        expect(c.y * chartCell <= size.height, isTrue, reason: '$c');
      }
    });
  });

  group('summary', () {
    testWidgets('values for the fixture', (t) async {
      final db = await openTestDb(
        t,
        seed: _seed(settings: _full, exams: [..._tyt, ..._ayt]),
      );
      await _open(t, db, '/sinav');
      expect(find.text('Son 72,25'), findsOneWidget);
      expect(find.text('Ort. 71,55'), findsOneWidget);
      expect(find.text('En iyi 75,00'), findsOneWidget);
      expect(find.text('Hedefe 17,75'), findsOneWidget);
      final p = projectNet(
        exams: _tyt,
        type: ExamTestType.tyt,
        today: _today,
        examDate: _examDay,
        maxNet: 120,
      )!;
      String f(double v) => v.toStringAsFixed(2).replaceFirst('.', ',');
      expect(
        find.text('Sınav günü tahmini ${f(p.low)}–${f(p.high)}'),
        findsOneWidget,
      );
    });

    testWidgets('target reached', (t) async {
      final db = await openTestDb(
        t,
        seed: _seed(
          settings: ExamSettings(enabled: true, targetTyt: 70),
          exams: _tyt,
        ),
      );
      await _open(t, db, '/sinav');
      expect(find.text('Hedef aşıldı'), findsOneWidget);
      expect(find.textContaining('Hedefe'), findsNothing);
    });

    testWidgets('no target, no target text', (t) async {
      final db = await openTestDb(
        t,
        seed: _seed(settings: ExamSettings(enabled: true), exams: _tyt),
      );
      await _open(t, db, '/sinav');
      expect(find.textContaining('Hedef'), findsNothing);
    });

    testWidgets('toggle to AYT shows AYT data and links', (t) async {
      final db = await openTestDb(
        t,
        seed: _seed(settings: _full, exams: [..._tyt, ..._ayt]),
      );
      await _open(t, db, '/sinav');
      await t.tap(find.text('AYT'));
      await t.pumpAndSettle();
      expect(find.text('Son 58,00'), findsOneWidget);
      expect(find.text('Ort. 48,17'), findsOneWidget);
      expect(find.text('En iyi 58,00'), findsOneWidget);
      expect(find.text('Hedefe 2,00'), findsOneWidget);
      expect(find.text('Son 72,25'), findsNothing);
      await _tapKey(t, 'deneme-add');
      expect(currentLocation(t), '/sinav/deneme/yeni?tur=ayt');
    });

    testWidgets('buttons link to the form and the list', (t) async {
      final db = await openTestDb(t, seed: _seed(settings: _full));
      await _open(t, db, '/sinav');
      await _tapKey(t, 'deneme-add');
      expect(currentLocation(t), '/sinav/deneme/yeni?tur=tyt');
      await _open(t, db, '/sinav');
      await _tapKey(t, 'deneme-all');
      expect(currentLocation(t), '/sinav/denemeler');
    });
  });

  group('son denemeler', () {
    final brans = MockExam(
      id: 'b1',
      type: ExamTestType.brans,
      day: _today,
      sections: const [],
      course: ExamCourse.tarih,
      result: const CourseResult(questions: 20, correct: 12, wrong: 4),
      createdAt: DateTime.utc(2026, 11, 21, 12),
    );

    testWidgets('the last three of any type, newest first, with branş', (
      t,
    ) async {
      final db = await openTestDb(
        t,
        seed: _seed(settings: _full, exams: [..._tyt, ..._ayt, brans]),
      );
      await _open(t, db, '/sinav');
      expect(find.text('Son denemeler'), findsOneWidget);
      expect(find.text('Tarih denemesi'), findsOneWidget);
      final rows = ['b1', 't6', 'a3'];
      for (final id in rows) {
        expect(_key('deneme-row-$id'), findsOneWidget, reason: id);
      }
      expect(_key('deneme-row-t5'), findsNothing);
      final y = [
        for (final id in rows) t.getTopLeft(_key('deneme-row-$id')).dy,
      ];
      expect(y, orderedEquals([...y]..sort()));
      // Below the buttons.
      expect(y.first, greaterThan(t.getTopLeft(_key('deneme-add')).dy));

      // The same on the AYT tab.
      await t.tap(find.text('AYT'));
      await t.pumpAndSettle();
      expect(_key('deneme-row-b1'), findsOneWidget);

      await _tapKey(t, 'deneme-row-b1');
      expect(currentLocation(t), '/sinav/deneme/b1');
    });

    testWidgets('one branş deneme alone shows', (t) async {
      final db = await openTestDb(
        t,
        seed: _seed(settings: _full, exams: [brans]),
      );
      await _open(t, db, '/sinav');
      expect(find.text('Grafik için en az 2 deneme gir.'), findsOneWidget);
      expect(_key('deneme-row-b1'), findsOneWidget);
    });

    testWidgets('hidden without denemes', (t) async {
      final db = await openTestDb(t, seed: _seed(settings: _full));
      await _open(t, db, '/sinav');
      expect(find.text('Son denemeler'), findsNothing);
    });
  });

  group('questions', () {
    testWidgets('today and week rows', (t) async {
      final db = await openTestDb(
        t,
        seed: _seed(settings: _full, logs: _logs),
      );
      await _open(t, db, '/sinav');
      expect(find.text('Bugün 85 soru · %78'), findsOneWidget);
      expect(find.text('Bu hafta'), findsOneWidget);
      // Once among today's logs, once in the week, once in Konular (one of
      // the three weakest courses while no topic is touched).
      expect(find.text('Tarih'), findsNWidgets(3));
      expect(find.text('120 soru'), findsOneWidget);
      expect(find.text('%80'), findsOneWidget);
      expect(find.text('Felsefe'), findsNWidgets(2));
      expect(find.text('35 soru'), findsOneWidget);
      expect(find.text('%74'), findsOneWidget);
      // The 14th is in the week before.
      expect(find.text('Din Kültürü'), findsNothing);
    });

    testWidgets('today line without accuracy', (t) async {
      final db = await openTestDb(
        t,
        seed: _seed(
          settings: _full,
          logs: [_log('q1', _today, ExamCourse.tarih, 40, null)],
        ),
      );
      await _open(t, db, '/sinav');
      expect(find.text('Bugün 40 soru'), findsOneWidget);
      expect(find.textContaining('soru · %'), findsNothing);
    });

    testWidgets('no questions today', (t) async {
      final db = await openTestDb(t, seed: _seed(settings: _full));
      await _open(t, db, '/sinav');
      expect(find.text('Bugün henüz soru yok'), findsOneWidget);
      expect(find.text('Bu hafta'), findsNothing);
    });

    testWidgets("today's logs are listed and one can be deleted", (t) async {
      // An Odak log: deleting it leaves the session alone.
      final odak = QuestionLog(
        id: 'q5',
        day: _today,
        course: ExamCourse.din,
        solved: 12,
        entryId: 'ingilizce-2',
        createdAt: DateTime.utc(2026, 11, 21, 17),
      );
      final db = await openTestDb(
        t,
        seed: _seed(settings: _full, logs: [..._logs, odak]),
      );
      await _open(t, db, '/sinav');
      expect(find.text('Bugünkü kayıtlar'), findsOneWidget);
      expect(_key('qlog-q1'), findsOneWidget);
      expect(_key('qlog-q2'), findsOneWidget);
      expect(_key('qlog-q5'), findsOneWidget);
      expect(_key('qlog-q3'), findsNothing);
      Finder inRow(String id, String text) =>
          find.descendant(of: _key('qlog-$id'), matching: find.text(text));
      expect(inRow('q1', 'Tarih'), findsOneWidget);
      expect(inRow('q1', '50 soru · 40 doğru'), findsOneWidget);
      expect(inRow('q5', 'Din Kültürü'), findsOneWidget);
      expect(inRow('q5', '12 soru'), findsOneWidget);
      expect(find.text('Bugün 97 soru · %78'), findsOneWidget);

      await _tapKey(t, 'qlog-delete-q5');
      expect(find.text('Kaydı sil?'), findsOneWidget);
      await t.tap(find.text('Vazgeç'));
      await t.pumpAndSettle();
      expect(await _saved(t, db), hasLength(5));

      await _tapKey(t, 'qlog-delete-q5');
      await t.tap(find.text('Sil'));
      await t.pumpAndSettle();
      await settleUntil(t, () => _key('qlog-q5').evaluate().isEmpty);
      expect(
        (await _saved(t, db)).map((l) => l.id),
        unorderedEquals(['q1', 'q2', 'q3', 'q4']),
      );
      expect(
        await t.runAsync(() => EntriesRepo(db).get('ingilizce-2')),
        isNotNull,
      );
      expect(find.text('Bugün 85 soru · %78'), findsOneWidget);
    });

    testWidgets('no logs today, no list', (t) async {
      final db = await openTestDb(
        t,
        seed: _seed(settings: _full, logs: [_logs[2]]),
      );
      await _open(t, db, '/sinav');
      expect(find.text('Bugünkü kayıtlar'), findsNothing);
    });

    testWidgets('soru ekle opens the form', (t) async {
      final db = await openTestDb(t, seed: _seed(settings: _full));
      await _open(t, db, '/sinav');
      await _tapKey(t, 'soru-add');
      expect(currentLocation(t), '/sinav/soru/yeni');
    });
  });

  group('question form', () {
    Future<MeskDb> openForm(WidgetTester t) async {
      final db = await openTestDb(t, seed: _seed(settings: _full));
      await _open(t, db, '/sinav/soru/yeni');
      return db;
    }

    testWidgets('saves a log for the chosen course', (t) async {
      final db = await openForm(t);
      await _tapKey(t, 'q-course-felsefe');
      await _enter(t, 'q-solved', '60');
      await _enter(t, 'q-correct', '45');
      await _tapKey(t, 'q-save');
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await t.pumpAndSettle();
      final logs = await _saved(t, db);
      expect(logs, hasLength(1));
      expect(logs.single.course, ExamCourse.felsefe);
      expect(logs.single.solved, 60);
      expect(logs.single.correct, 45);
      expect(logs.single.day, _today);
      expect(logs.single.entryId, isNull);
      expect(currentLocation(t), '/sinav');
    });

    testWidgets('Geri al after saving removes the log', (t) async {
      final db = await openForm(t);
      await _enter(t, 'q-solved', '60');
      await _tapKey(t, 'q-save');
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await t.pumpAndSettle();
      expect(currentLocation(t), '/sinav');
      expect(find.text('Soru kaydedildi'), findsOneWidget);
      expect(await _saved(t, db), hasLength(1));
      await t.tap(find.text('Geri al'));
      await t.pumpAndSettle();
      await settleUntil(
        t,
        () => find.text('Bugün henüz soru yok').evaluate().isNotEmpty,
      );
      expect(await _saved(t, db), isEmpty);
      expect(find.text('Bugün henüz soru yok'), findsOneWidget);
    });

    testWidgets('solved says next and moves to doğru, which says done', (
      t,
    ) async {
      await openForm(t);
      final solved = t.widget<TextField>(_key('q-solved'));
      final correct = t.widget<TextField>(_key('q-correct'));
      expect(solved.textInputAction, TextInputAction.next);
      expect(correct.textInputAction, TextInputAction.done);
      await t.tap(_key('q-solved'));
      await t.pump();
      await t.testTextInput.receiveAction(TextInputAction.next);
      await t.pump();
      expect(
        t.widget<TextField>(_key('q-correct')).focusNode!.hasFocus,
        isTrue,
      );
    });

    testWidgets('correct is optional', (t) async {
      final db = await openForm(t);
      await _enter(t, 'q-solved', '25');
      await _tapKey(t, 'q-save');
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await t.pumpAndSettle();
      final logs = await _saved(t, db);
      expect(logs.single.solved, 25);
      expect(logs.single.correct, isNull);
    });

    testWidgets('bad numbers show errors and do not save', (t) async {
      final db = await openForm(t);
      await _tapKey(t, 'q-save');
      expect(find.text('Sayı gir.'), findsOneWidget);
      expect(await _saved(t, db), isEmpty);

      await _enter(t, 'q-solved', 'abc');
      expect(find.text('Geçerli bir sayı gir.'), findsOneWidget);
      await _enter(t, 'q-solved', '-3');
      expect(find.text('Geçerli bir sayı gir.'), findsOneWidget);
      await _enter(t, 'q-solved', '0');
      expect(find.text('1 ile 1000 arasında olmalı'), findsOneWidget);
      await _enter(t, 'q-solved', '1001');
      expect(find.text('1 ile 1000 arasında olmalı'), findsOneWidget);

      await _enter(t, 'q-solved', '20');
      await _enter(t, 'q-correct', 'x');
      expect(find.text('Geçerli bir sayı gir.'), findsOneWidget);
      await _enter(t, 'q-correct', '21');
      expect(find.text('Doğru, çözülen sorudan fazla olamaz.'), findsOneWidget);
      await _tapKey(t, 'q-save');
      expect(await _saved(t, db), isEmpty);
      expect(currentLocation(t), '/sinav/soru/yeni');

      await _enter(t, 'q-correct', '20');
      expect(find.text('Doğru, çözülen sorudan fazla olamaz.'), findsNothing);
    });
  });

  group('text scale', () {
    testWidgets('screen and form fit at 1.3', (t) async {
      setTextScale13(t);
      final db = await openTestDb(
        t,
        seed: _seed(settings: _full, exams: [..._tyt, ..._ayt], logs: _logs),
      );
      await _open(t, db, '/sinav', height: 844);
      await expectFitsWhileScrolling(t, reason: 'sinav');
      await t.tap(find.text('AYT'));
      await t.pumpAndSettle();
      await expectFitsWhileScrolling(t, reason: 'sinav ayt');
      await _open(t, db, '/sinav/soru/yeni', height: 844);
      await _enter(t, 'q-solved', '5000');
      await _enter(t, 'q-correct', '9999');
      await expectFitsWhileScrolling(t, reason: 'soru');
    });
  });

  group('goldens', () {
    testWidgets('sinav_screen', (t) async {
      final db = await openTestDb(
        t,
        seed: _seed(settings: _full, exams: [..._tyt, ..._ayt], logs: _logs),
      );
      await pumpPhone(
        t,
        const SinavScreen(),
        overrides: appOverrides(db, demoClock()),
        height: 2200,
      );
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await t.pumpAndSettle();
      await expectGolden(t, 'sinav_screen');
    }, tags: 'golden');

    testWidgets('sinav_empty', (t) async {
      final db = await openTestDb(
        t,
        seed: _seed(settings: ExamSettings(enabled: true)),
      );
      await pumpPhone(
        t,
        const SinavScreen(),
        overrides: appOverrides(db, demoClock()),
      );
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await t.pumpAndSettle();
      await expectGolden(t, 'sinav_empty');
    }, tags: 'golden');
  });
}
