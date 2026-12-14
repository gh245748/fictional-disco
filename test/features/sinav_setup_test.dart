import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mesk/data/exam_repos.dart';
import 'package:mesk/data/db.dart';
import 'package:mesk/data/skills_repo.dart';
import 'package:mesk/domain/day.dart';
import 'package:mesk/domain/exam/exam_models.dart';
import 'package:mesk/domain/exam/exam_template.dart';
import 'package:mesk/domain/models.dart';
import 'package:mesk/domain/stats.dart';
import 'package:mesk/features/sinav/setup_screen.dart';
import 'package:mesk/ui/pixel/pixel_glyphs.dart';
import 'package:mesk/ui/widgets/pixel_switch.dart';

import '../support/app_harness.dart';
import '../support/demo_data.dart';
import '../support/golden.dart';
import '../support/pixel_finders.dart';
import '../support/text_scale.dart';

Skill _skill(String id, String name, {bool archived = false}) => Skill(
  id: id,
  name: name,
  primary: Stat.denge,
  createdAt: DateTime.utc(2026, 1, 1),
  archivedAt: archived ? DateTime.utc(2026, 5, 1) : null,
);

Future<void> Function(MeskDb) _seed({
  List<Skill> skills = const [],
  ExamSettings? settings,
}) => (db) async {
  await seedDemo(db);
  for (final s in skills) {
    await SkillsRepo(db).put(s);
  }
  if (settings != null) await ExamMetaRepo(db).putSettings(settings);
};

Future<ExamSettings?> _settings(WidgetTester t, MeskDb db) async =>
    await t.runAsync<ExamSettings?>(() => ExamMetaRepo(db).settings());

Future<List<Skill>> _skills(WidgetTester t, MeskDb db) async =>
    (await t.runAsync(() => SkillsRepo(db).all()))!;

Finder _key(String k) => find.byKey(ValueKey(k));

Future<void> _openSetup(WidgetTester t, MeskDb db) async {
  await pumpMeskApp(t, db, '/sinav/kurulum');
  await t.pumpAndSettle();
}

Future<void> _tap(WidgetTester t, Finder f) async {
  if (f.evaluate().isEmpty) {
    await t.scrollUntilVisible(
      f,
      200,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

Future<void> _save(WidgetTester t) async {
  await _tap(t, _key('exam-save'));
  // Let the database write finish.
  await t.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 50)),
  );
  await t.pumpAndSettle();
}

void main() {
  group('Ayarlar → Sınav', () {
    testWidgets('switch on with no setup opens kurulum', (t) async {
      final db = await openTestDb(t, seed: _seed());
      await pumpMeskApp(t, db, '/ayarlar');
      await _tap(t, _key('switch-exam'));
      expect(currentLocation(t), '/sinav/kurulum');
      expect(find.text('Sınav kurulumu'), findsOneWidget);
      expect(await _settings(t, db), isNull);
    });

    testWidgets('the Kurulum row opens kurulum', (t) async {
      final db = await openTestDb(t, seed: _seed());
      await pumpMeskApp(t, db, '/ayarlar');
      await _tap(t, _key('exam-setup'));
      expect(currentLocation(t), '/sinav/kurulum');
    });

    testWidgets('switch on with settings just enables', (t) async {
      final db = await openTestDb(
        t,
        seed: _seed(settings: ExamSettings(targetTyt: 70)),
      );
      await pumpMeskApp(t, db, '/ayarlar');
      await _tap(t, _key('switch-exam'));
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await t.pumpAndSettle();
      expect(currentLocation(t), '/ayarlar');
      final s = (await _settings(t, db))!;
      expect(s.enabled, isTrue);
      expect(s.targetTyt, 70);
    });

    testWidgets('switch off keeps data', (t) async {
      final db = await openTestDb(
        t,
        seed: _seed(
          settings: ExamSettings(
            enabled: true,
            examDate: const LocalDay(2027, 6, 19),
            targetTyt: 70,
            links: {ExamCourse.tarih: 'okuma'},
            countOverrides: {'tyt-turkce.turkce': 38},
          ),
        ),
      );
      await pumpMeskApp(t, db, '/ayarlar');
      await _tap(t, _key('switch-exam'));
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await t.pumpAndSettle();
      final s = (await _settings(t, db))!;
      expect(s.enabled, isFalse);
      expect(s.examDate, const LocalDay(2027, 6, 19));
      expect(s.targetTyt, 70);
      expect(s.links, {ExamCourse.tarih: 'okuma'});
      expect(s.countOverrides, {'tyt-turkce.turkce': 38});
    });
  });

  group('Sınav kurulumu', () {
    testWidgets('saving setup enables exam mode and stores date and targets', (
      t,
    ) async {
      final db = await openTestDb(t, seed: _seed());
      await pumpMeskApp(t, db, '/ayarlar');
      await _tap(t, _key('switch-exam'));

      await _tap(t, _key('exam-date'));
      expect(find.byType(DatePickerDialog), findsOneWidget);
      await t.tap(find.text('Tamam'));
      await t.pumpAndSettle();
      await t.enterText(_key('target-tyt'), '85,5');
      await t.enterText(_key('target-ayt'), '60.25');
      await t.pumpAndSettle();
      await _save(t);

      final s = (await _settings(t, db))!;
      expect(s.enabled, isTrue);
      expect(s.examDate, const LocalDay(2026, 11, 21));
      expect(s.targetTyt, 85.5);
      expect(s.targetAyt, 60.25);
      expect(currentLocation(t), '/ayarlar');
      expect(
        t
            .widget<PixelSwitch>(
              find.descendant(
                of: _key('switch-exam'),
                matching: find.byType(PixelSwitch),
              ),
            )
            .value,
        isTrue,
      );
    });

    testWidgets('opened from the row, saving keeps the switch as it was', (
      t,
    ) async {
      final db = await openTestDb(t, seed: _seed(settings: ExamSettings()));
      await _openSetup(t, db);
      await t.enterText(_key('target-tyt'), '');
      await t.pumpAndSettle();
      await _save(t);
      expect((await _settings(t, db))!.enabled, isFalse);
    });

    testWidgets('first save from the row, with no settings yet, enables', (
      t,
    ) async {
      final db = await openTestDb(t, seed: _seed());
      await _openSetup(t, db);
      await t.enterText(_key('target-tyt'), '80');
      await t.pumpAndSettle();
      await _save(t);
      final s = (await _settings(t, db))!;
      expect(s.enabled, isTrue);
      expect(s.targetTyt, 80);
    });

    testWidgets('targets and counts go next in order, done on the last', (
      t,
    ) async {
      final db = await openTestDb(t, seed: _seed());
      await _openSetup(t, db);
      TextField field(String k) => t.widget<TextField>(_key(k));
      expect(field('target-tyt').textInputAction, TextInputAction.next);
      // Counts closed: AYT is the last field.
      expect(field('target-ayt').textInputAction, TextInputAction.done);

      await _tap(t, _key('exam-counts-toggle'));
      expect(field('target-ayt').textInputAction, TextInputAction.next);
      await _tap(t, _key('target-tyt'));
      await t.testTextInput.receiveAction(TextInputAction.next);
      await t.pump();
      expect(field('target-ayt').focusNode!.hasFocus, isTrue);
      await t.testTextInput.receiveAction(TextInputAction.next);
      await t.pump();
      expect(field('count-tyt-turkce.turkce').focusNode!.hasFocus, isTrue);
      await t.testTextInput.receiveAction(TextInputAction.next);
      await t.pump();
      expect(field('count-tyt-sosyal.tarih').focusNode!.hasFocus, isTrue);
      expect(field('count-ayt-sos2.din').textInputAction, TextInputAction.done);
    });

    testWidgets('course row chevrons line up', (t) async {
      final db = await openTestDb(
        t,
        seed: _seed(settings: ExamSettings(links: {ExamCourse.tarih: 'okuma'})),
      );
      await _openSetup(t, db);
      final xs = {
        for (final c in ExamCourse.values)
          t
              .getTopRight(
                find.descendant(
                  of: _key('course-${c.name}'),
                  matching: findGlyph(PixelGlyph.chevronRight),
                ),
              )
              .dx,
      };
      expect(xs, hasLength(1));
    });

    testWidgets('target out of range shows error and does not save', (t) async {
      final db = await openTestDb(t, seed: _seed());
      await _openSetup(t, db);
      await t.enterText(_key('target-tyt'), '121');
      await t.pumpAndSettle();
      expect(find.text('0 ile 120 arasında olmalı'), findsOneWidget);
      await t.enterText(_key('target-ayt'), '81');
      await t.pumpAndSettle();
      expect(find.text('0 ile 80 arasında olmalı'), findsOneWidget);
      await _tap(t, _key('exam-save'));
      expect(await _settings(t, db), isNull);
      expect(find.text('Sınav kurulumu'), findsOneWidget);

      await t.enterText(_key('target-tyt'), '120');
      await t.enterText(_key('target-ayt'), '80');
      await t.pumpAndSettle();
      expect(find.textContaining('arasında olmalı'), findsNothing);
    });

    testWidgets('empty target means no target', (t) async {
      final db = await openTestDb(
        t,
        seed: _seed(settings: ExamSettings(targetTyt: 70)),
      );
      await _openSetup(t, db);
      await t.enterText(_key('target-tyt'), '');
      await t.pumpAndSettle();
      await _save(t);
      expect((await _settings(t, db))!.targetTyt, isNull);
    });

    testWidgets(
      'new skill for a course links an existing same-name skill instead of '
      'duplicating',
      (t) async {
        final db = await openTestDb(
          t,
          seed: _seed(skills: [_skill('tarih-id', 'TARİH')]),
        );
        final before = (await _skills(t, db)).length;
        await _openSetup(t, db);
        await _tap(t, _key('course-tarih'));
        await _tap(t, find.text('Yeni yetenek: Tarih'));
        await _save(t);
        expect((await _settings(t, db))!.links, {ExamCourse.tarih: 'tarih-id'});
        expect((await _skills(t, db)).length, before);
      },
    );

    testWidgets('new skill for a course creates a zihin skill', (t) async {
      final db = await openTestDb(t, seed: _seed());
      final before = await _skills(t, db);
      await _openSetup(t, db);
      await _tap(t, _key('course-felsefe'));
      await _tap(t, find.text('Yeni yetenek: Felsefe'));
      await _save(t);
      final after = await _skills(t, db);
      expect(after.length, before.length + 1);
      final made = after.singleWhere((s) => s.name == 'Felsefe');
      expect(made.primary, Stat.zihin);
      expect((await _settings(t, db))!.links, {ExamCourse.felsefe: made.id});
    });

    testWidgets('an archived same-name skill is not reused', (t) async {
      final db = await openTestDb(
        t,
        seed: _seed(skills: [_skill('old', 'Din Kültürü', archived: true)]),
      );
      await _openSetup(t, db);
      await _tap(t, _key('course-din'));
      await _tap(t, find.text('Yeni yetenek: Din Kültürü'));
      await _save(t);
      final link = (await _settings(t, db))!.links[ExamCourse.din];
      expect(link, isNotNull);
      expect(link, isNot('old'));
    });

    testWidgets('picker lists free skills, links one and unlinks', (t) async {
      final db = await openTestDb(
        t,
        seed: _seed(
          skills: [_skill('arsiv', 'Eski ders', archived: true)],
          settings: ExamSettings(links: {ExamCourse.tarih: 'okuma'}),
        ),
      );
      await _openSetup(t, db);
      // Okuma is linked to Tarih, so Coğrafya's picker leaves it out; an
      // archived skill never shows.
      await _tap(t, _key('course-cografya'));
      Finder inSheet(String name) =>
          find.descendant(of: find.byType(ListTile), matching: find.text(name));
      expect(inSheet('Yazılım'), findsOneWidget);
      expect(inSheet('Okuma'), findsNothing);
      expect(find.text('Eski ders'), findsNothing);
      expect(find.text('Bağlantıyı kaldır'), findsNothing);
      await _tap(t, find.text('Yazılım'));
      // Tarih unlinks.
      await _tap(t, _key('course-tarih'));
      await _tap(t, find.text('Bağlantıyı kaldır'));
      await _save(t);
      expect((await _settings(t, db))!.links, {ExamCourse.cografya: 'yazilim'});
    });

    testWidgets('a course link to an archived skill shows bağlı değil', (
      t,
    ) async {
      final db = await openTestDb(
        t,
        seed: _seed(
          skills: [_skill('arsiv', 'Eski ders', archived: true)],
          settings: ExamSettings(
            links: {ExamCourse.tarih: 'arsiv', ExamCourse.felsefe: 'yok'},
          ),
        ),
      );
      await _openSetup(t, db);
      for (final c in ['tarih', 'felsefe']) {
        expect(
          find.descendant(
            of: _key('course-$c'),
            matching: find.text('bağlı değil'),
          ),
          findsOneWidget,
        );
      }
      expect(find.text('Eski ders'), findsNothing);
    });

    testWidgets('count override is saved and reset', (t) async {
      final db = await openTestDb(t, seed: _seed());
      await _openSetup(t, db);
      await _tap(t, _key('exam-counts-toggle'));
      final field = _key('count-tyt-turkce.turkce');
      expect(t.widget<TextField>(field).controller!.text, '40');
      await t.enterText(field, '38');
      await t.pumpAndSettle();
      await _save(t);
      expect((await _settings(t, db))!.countOverrides, {
        'tyt-turkce.turkce': 38,
      });

      await _openSetup(t, db);
      await _tap(t, _key('exam-counts-toggle'));
      expect(t.widget<TextField>(field).controller!.text, '38');
      await _tap(t, _key('exam-counts-reset'));
      expect(t.widget<TextField>(field).controller!.text, '40');
      await _save(t);
      expect((await _settings(t, db))!.countOverrides, isEmpty);
    });

    testWidgets('a bad count shows an error and blocks saving', (t) async {
      final db = await openTestDb(t, seed: _seed());
      await _openSetup(t, db);
      await _tap(t, _key('exam-counts-toggle'));
      await t.enterText(_key('count-tyt-turkce.turkce'), '');
      await t.pumpAndSettle();
      expect(find.text('1 ile 99 arasında olmalı'), findsOneWidget);
      await _tap(t, _key('exam-save'));
      expect(await _settings(t, db), isNull);
    });

    testWidgets('fits at text scale 1.3', (t) async {
      setTextScale13(t);
      final db = await openTestDb(
        t,
        seed: _seed(
          settings: ExamSettings(
            links: {ExamCourse.tarih: 'okuma', ExamCourse.din: 'gunluk-yazma'},
          ),
        ),
      );
      await _openSetup(t, db);
      await _tap(t, _key('exam-counts-toggle'));
      await expectFitsWhileScrolling(t, reason: 'kurulum');
    });
  });

  group('goldens', () {
    testWidgets('sinav_setup', (t) async {
      final db = await openTestDb(
        t,
        seed: _seed(
          settings: ExamSettings(
            enabled: true,
            examDate: const LocalDay(2027, 6, 19),
            targetTyt: 85.5,
            targetAyt: 60,
            links: {ExamCourse.tarih: 'okuma', ExamCourse.felsefe: 'ingilizce'},
          ),
        ),
      );
      await pumpPhone(
        t,
        const SetupScreen(),
        overrides: appOverrides(db, demoClock()),
        height: 1240,
      );
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await t.pumpAndSettle();
      await expectGolden(t, 'sinav_setup');
    }, tags: 'golden');
  });
}
