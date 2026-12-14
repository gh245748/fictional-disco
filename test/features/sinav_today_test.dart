import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mesk/data/db.dart';
import 'package:mesk/data/exam_repos.dart';
import 'package:mesk/domain/day.dart';
import 'package:mesk/domain/exam/exam_models.dart';
import 'package:mesk/domain/exam/exam_template.dart';
import 'package:mesk/domain/exam/mistakes.dart';
import 'package:mesk/features/sinav/exam_today_card.dart';
import 'package:mesk/features/today/today_screen.dart';

import '../support/app_harness.dart';
import '../support/demo_data.dart';
import '../support/golden.dart';
import '../support/text_scale.dart';

const _today = LocalDay(2026, 11, 21);
const _examDay = LocalDay(2027, 5, 27); // 187 days after _today

MockExam _exam(
  String id,
  LocalDay day,
  int correct,
  int wrong,
  ExamTestType type,
) => MockExam(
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

QuestionLog _log(String id, int solved, int? correct) => QuestionLog(
  id: id,
  day: _today,
  course: ExamCourse.tarih,
  solved: solved,
  correct: correct,
  createdAt: DateTime.utc(2026, 11, 21, 12),
);

// TYT 72,25 (last), AYT 46,50 (last).
final _exams = [
  _exam('t1', const LocalDay(2026, 11, 7), 75, 0, ExamTestType.tyt),
  _exam('t2', const LocalDay(2026, 11, 20), 73, 3, ExamTestType.tyt),
  _exam('a1', const LocalDay(2026, 11, 15), 48, 6, ExamTestType.ayt),
];

Future<void> Function(MeskDb) _seed(
  ExamSettings? settings, {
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

final _card = find.byKey(const ValueKey('exam-today-card'));

Finder _inCard(Finder f) => find.descendant(of: _card, matching: f);

Future<void> _open(WidgetTester t, MeskDb db) async {
  await pumpMeskApp(t, db, '/bugun');
  await settleUntil(t, () => _card.evaluate().isNotEmpty);
}

void main() {
  testWidgets('exam off hides the card', (t) async {
    final db = await openTestDb(t, seed: _seed(_full.copyWith(enabled: false)));
    await pumpMeskApp(t, db, '/bugun');
    await t.pumpAndSettle();
    expect(_card, findsNothing);
    expect(find.textContaining("YKS'YE"), findsNothing);
  });

  testWidgets('no exam settings hides the card', (t) async {
    final db = await openTestDb(t, seed: _seed(null));
    await pumpMeskApp(t, db, '/bugun');
    await t.pumpAndSettle();
    expect(_card, findsNothing);
  });

  testWidgets('card lines', (t) async {
    final db = await openTestDb(
      t,
      seed: _seed(
        _full,
        exams: _exams,
        logs: [_log('q1', 50, 40), _log('q2', 35, 26)],
      ),
    );
    await _open(t, db);
    expect(
      find.descendant(of: _card, matching: find.text("YKS'YE 187 GÜN")),
      findsOneWidget,
    );
    expect(find.text('Bugün 85 soru · %78'), findsOneWidget);
    expect(find.text('Son TYT 72,25 net · hedef 90'), findsOneWidget);
    expect(find.text('Son AYT 46,50 net · hedef 60'), findsOneWidget);
    expect(find.text('Sınav modunu kapat'), findsNothing);
    // First in Bugün's list: above the week goal.
    final cardTop = t.getTopLeft(_card).dy;
    expect(cardTop, lessThan(t.getTopLeft(find.text('İngilizce').first).dy));
  });

  group('due reviews', () {
    Mistake due(String id, LocalDay created) => Mistake.create(
      id: id,
      course: ExamCourse.tarih,
      note: 'Not $id',
      source: MistakeSource.kitap,
      createdAt: DateTime.utc(created.year, created.month, created.day, 12),
      today: created,
    );

    Future<void> Function(MeskDb) withMistakes(
      ExamSettings s,
      List<Mistake> ms,
    ) => (db) async {
      await _seed(s)(db);
      for (final m in ms) {
        await MistakesRepo(db).put(m);
      }
    };

    testWidgets('card shows due reviews', (t) async {
      final db = await openTestDb(
        t,
        seed: withMistakes(_full, [
          due('a', const LocalDay(2026, 11, 20)), // due today
          due('b', const LocalDay(2026, 11, 10)), // overdue
          due('c', _today), // due tomorrow
        ]),
      );
      await _open(t, db);
      expect(_inCard(find.text('2 tekrar bekliyor')), findsOneWidget);
      final line = t.getTopLeft(find.text('2 tekrar bekliyor')).dy;
      expect(line, greaterThan(t.getTopLeft(find.text("YKS'YE 187 GÜN")).dy));
    });

    testWidgets('no line without due reviews', (t) async {
      final db = await openTestDb(
        t,
        seed: withMistakes(_full, [due('c', _today)]),
      );
      await _open(t, db);
      expect(find.textContaining('tekrar bekliyor'), findsNothing);
    });

    testWidgets('exam mode off hides the card', (t) async {
      final db = await openTestDb(
        t,
        seed: withMistakes(_full.copyWith(enabled: false), [
          due('a', const LocalDay(2026, 11, 20)),
        ]),
      );
      await pumpMeskApp(t, db, '/bugun');
      await t.pumpAndSettle();
      expect(_card, findsNothing);
      expect(find.textContaining('tekrar bekliyor'), findsNothing);
    });
  });

  testWidgets('card is the first item of the list', (t) async {
    final db = await openTestDb(t, seed: _seed(_full));
    await _open(t, db);
    final header = find.textContaining('KASIM');
    expect(t.getTopLeft(_card).dy, greaterThan(t.getTopLeft(header.first).dy));
  });

  testWidgets('without targets, questions or accuracy', (t) async {
    final db = await openTestDb(
      t,
      seed: _seed(
        ExamSettings(enabled: true, examDate: _examDay),
        exams: _exams.take(2).toList(),
        logs: [_log('q1', 20, null)],
      ),
    );
    await _open(t, db);
    expect(find.text('Bugün 20 soru'), findsOneWidget);
    expect(find.text('Son TYT 72,25 net'), findsOneWidget);
    expect(_inCard(find.textContaining('hedef')), findsNothing);
    expect(_inCard(find.textContaining('AYT')), findsNothing);
  });

  testWidgets('with no questions or denemeler only the countdown shows', (
    t,
  ) async {
    final db = await openTestDb(t, seed: _seed(_full));
    await _open(t, db);
    expect(_inCard(find.textContaining('Bugün ')), findsNothing);
    expect(find.textContaining('Son TYT'), findsNothing);
    expect(find.textContaining('Son AYT'), findsNothing);
    expect(find.text("YKS'YE 187 GÜN"), findsOneWidget);
  });

  testWidgets('no date asks for it', (t) async {
    final db = await openTestDb(t, seed: _seed(ExamSettings(enabled: true)));
    await _open(t, db);
    expect(find.text('Sınav tarihini gir'), findsOneWidget);
    expect(find.textContaining("YKS'YE"), findsNothing);
  });

  testWidgets('exam day', (t) async {
    final db = await openTestDb(
      t,
      seed: _seed(ExamSettings(enabled: true, examDate: _today)),
    );
    await _open(t, db);
    expect(find.text('YKS BUGÜN'), findsOneWidget);
    expect(find.text('Sınav modunu kapat'), findsNothing);
  });

  testWidgets('card past exam offers close', (t) async {
    final db = await openTestDb(
      t,
      seed: _seed(
        ExamSettings(enabled: true, examDate: const LocalDay(2026, 11, 1)),
      ),
    );
    await _open(t, db);
    expect(find.text('Sınav bitti'), findsOneWidget);
    await tapVisible(t, find.text('Sınav modunu kapat'));
    await t.pumpAndSettle();
    expect(currentLocation(t), '/bugun');
    expect(_card, findsNothing);
    final stored = (await t.runAsync(() => ExamMetaRepo(db).settings()))!;
    expect(stored.enabled, isFalse);
    expect(stored.examDate, const LocalDay(2026, 11, 1));
  });

  testWidgets('card taps to sinav', (t) async {
    final db = await openTestDb(t, seed: _seed(_full));
    await _open(t, db);
    await tapVisible(t, _card);
    expect(currentLocation(t), '/sinav');
  });

  testWidgets('card fits at text scale 1.3', (t) async {
    setTextScale13(t);
    final db = await openTestDb(
      t,
      seed: _seed(
        _full,
        exams: _exams,
        logs: [_log('q1', 50, 40), _log('q2', 35, 26)],
      ),
    );
    await _open(t, db);
    await expectFitsWhileScrolling(t, reason: 'today with exam card');
    expect(find.byType(ExamTodayCard), findsOneWidget);
  });

  testWidgets('today with the exam card', (t) async {
    final db = await openTestDb(
      t,
      seed: _seed(
        _full,
        exams: _exams,
        logs: [_log('q1', 50, 40), _log('q2', 35, 26)],
      ),
    );
    await pumpPhone(
      t,
      const TodayScreen(),
      overrides: appOverrides(db, demoClock()),
    );
    await t.pumpAndSettle();
    expect(find.byType(ExamTodayCard), findsOneWidget);
    await expectGolden(t, 'today_exam');
  }, tags: 'golden');
}
