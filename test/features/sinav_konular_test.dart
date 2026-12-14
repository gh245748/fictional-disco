import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mesk/data/db.dart';
import 'package:mesk/data/exam_repos.dart';
import 'package:mesk/domain/exam/exam_template.dart';
import 'package:mesk/domain/exam/topic_models.dart';
import 'package:mesk/domain/exam/topics_soz.dart';
import 'package:mesk/features/sinav/coverage_bar.dart';
import 'package:mesk/features/sinav/konu_detay_screen.dart';
import 'package:mesk/features/sinav/konular_screen.dart';
import 'package:mesk/ui/theme.dart';

import '../support/app_harness.dart';
import '../support/demo_data.dart';
import '../support/golden.dart';
import '../support/text_scale.dart';

Finder _key(String k) => find.byKey(ValueKey(k));

final _at = DateTime.utc(2026, 11, 1);

TopicState _state(
  ExamCourse c,
  int n,
  TopicStatus status, {
  bool hidden = false,
}) => TopicState(
  id: builtInTopicId(c, n - 1),
  course: c,
  createdAt: _at,
  status: status,
  hidden: hidden,
);

/// The first [count] topics of [c] set to [status].
List<TopicState> _first(ExamCourse c, int count, TopicStatus status) => [
  for (var i = 1; i <= count; i++) _state(c, i, status),
];

Future<void> Function(MeskDb) _seed([List<TopicState> states = const []]) =>
    (db) async {
      await seedDemo(db);
      for (final s in states) {
        await TopicStatesRepo(db).put(s);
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
        _key('sinav-screen').evaluate().isNotEmpty ||
        _key('konular-screen').evaluate().isNotEmpty ||
        _key('konu-detay').evaluate().isNotEmpty,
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

Future<Map<String, TopicState>> _saved(WidgetTester t, MeskDb db) async => {
  for (final s in (await t.runAsync(() => TopicStatesRepo(db).all()))!) s.id: s,
};

final _din1 = builtInTopicId(ExamCourse.din, 0);

void main() {
  group('CoverageBar', () {
    test('segments are whole pixels in token colours, in order', () {
      const c = Coverage(total: 10, calisildi: 2, tekrarLazim: 3, oturdu: 1);
      final s = CoverageBarPainter.segments(c, 100);
      expect(s.map((e) => e.color), [
        MeskColors.xp,
        MeskColors.info,
        MeskColors.accent,
      ]);
      expect(s.map((e) => (e.left, e.right)), [(0, 10), (10, 30), (30, 60)]);
      for (final e in s) {
        expect(e.left, e.left.roundToDouble());
        expect(e.right, e.right.roundToDouble());
      }
    });

    test('no topics draws nothing', () {
      const c = Coverage(total: 0, calisildi: 0, tekrarLazim: 0, oturdu: 0);
      expect(CoverageBarPainter.segments(c, 100), isEmpty);
    });
  });

  testWidgets('course list shows coverage', (t) async {
    // Din has 12 topics: 6 worked on is 50%.
    final db = await openTestDb(
      t,
      seed: _seed(_first(ExamCourse.din, 6, TopicStatus.calisildi)),
    );
    await _open(t, db, '/sinav/konular');
    expect(find.text('Konular'), findsOneWidget);
    expect(
      find.descendant(of: _key('konu-course-din'), matching: find.text('%50')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: _key('konu-course-tarih'), matching: find.text('%0')),
      findsOneWidget,
    );
    expect(find.text('Toplam'), findsOneWidget);
    await _tap(t, _key('konu-course-din'));
    expect(currentLocation(t), '/sinav/konular/din');
  });

  group('detail', () {
    testWidgets('tap cycles status and persists', (t) async {
      final db = await openTestDb(t, seed: _seed());
      await _open(t, db, '/sinav/konular/din');
      final row = _key('konu-$_din1');
      expect(
        find.descendant(of: row, matching: find.text('Çalışılmadı')),
        findsOneWidget,
      );
      await _tap(t, row);
      expect(
        find.descendant(of: row, matching: find.text('Çalışıldı')),
        findsOneWidget,
      );
      expect((await _saved(t, db))[_din1]!.status, TopicStatus.calisildi);
      await _tap(t, row);
      expect((await _saved(t, db))[_din1]!.status, TopicStatus.tekrarLazim);
    });

    testWidgets('menu sets status, renames, hides', (t) async {
      final db = await openTestDb(t, seed: _seed());
      await _open(t, db, '/sinav/konular/din');
      final name = sozTopicNames[ExamCourse.din]![0];

      // The menu sets a status.
      await _tap(t, _key('konu-menu-$_din1'));
      await _tap(t, find.text('Oturdu'));
      expect((await _saved(t, db))[_din1]!.status, TopicStatus.oturdu);
      expect(find.text('%8'), findsOneWidget); // 1 of 12

      // A blank rename shows the error and saves nothing.
      await _tap(t, _key('konu-menu-$_din1'));
      await _tap(t, find.text('Yeniden adlandır'));
      await t.enterText(_key('konu-name'), '   ');
      await _tap(t, _key('konu-name-save'));
      expect(find.text('Ad gir'), findsOneWidget);
      expect((await _saved(t, db))[_din1]!.name, isNull);

      await t.enterText(_key('konu-name'), 'Vahiy');
      await _tap(t, _key('konu-name-save'));
      expect(find.text('Ad gir'), findsNothing);
      expect(find.text('Vahiy'), findsOneWidget);
      expect(find.text(name), findsNothing);
      expect((await _saved(t, db))[_din1]!.name, 'Vahiy');

      // Hiding drops it from the list and from coverage.
      await _tap(t, _key('konu-menu-$_din1'));
      await _tap(t, find.text('Gizle'));
      expect(find.text('Vahiy'), findsNothing);
      expect(find.text('%0'), findsOneWidget);
      expect((await _saved(t, db))[_din1]!.hidden, isTrue);

      // "Gizlileri göster" lists it again, last, and the menu offers Göster.
      await _tap(t, find.text('Gizlileri göster'));
      expect(find.text('Vahiy'), findsOneWidget);
      expect(find.text('%0'), findsOneWidget);
      await _tap(t, _key('konu-menu-$_din1'));
      await _tap(t, find.text('Göster'));
      expect((await _saved(t, db))[_din1]!.hidden, isFalse);
      expect(find.text('%8'), findsOneWidget);
    });

    testWidgets('long press opens the menu', (t) async {
      final db = await openTestDb(t, seed: _seed());
      await _open(t, db, '/sinav/konular/din');
      await t.longPress(_key('konu-$_din1'));
      await t.pumpAndSettle();
      expect(find.text('Yeniden adlandır'), findsOneWidget);
      expect(find.text('Gizle'), findsOneWidget);
    });

    testWidgets('add custom topic appears last', (t) async {
      final db = await openTestDb(t, seed: _seed());
      await _open(t, db, '/sinav/konular/din');
      await _tap(t, _key('konu-add'));
      await _tap(t, _key('konu-name-save'));
      expect(find.text('Ad gir'), findsOneWidget);
      await t.enterText(_key('konu-name'), '  Hac ve umre ');
      await _tap(t, _key('konu-name-save'));
      expect(find.text('Hac ve umre'), findsOneWidget);
      final rows = find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.startsWith('konu-din.'),
      );
      final last = t.widget(rows.last);
      expect(
        find.descendant(
          of: find.byWidget(last),
          matching: find.text('Hac ve umre'),
        ),
        findsOneWidget,
      );
      final custom = (await _saved(t, db)).values.single;
      expect(custom.custom, isTrue);
      expect(custom.name, 'Hac ve umre');
    });
  });

  testWidgets('unknown ders', (t) async {
    final db = await openTestDb(t, seed: _seed());
    await pumpMeskApp(t, db, '/sinav/konular/yok');
    expect(find.text('Ders bulunamadı.'), findsOneWidget);
  });

  testWidgets('sinav section shows three weakest courses', (t) async {
    // Everything but din, kimya, biyoloji and edebiyat is covered; those four
    // tie at 0, so the first three in course order are the weakest.
    final covered = [
      for (final c in ExamCourse.values)
        if (![
          ExamCourse.din,
          ExamCourse.kimya,
          ExamCourse.biyoloji,
          ExamCourse.edebiyat,
        ].contains(c))
          ..._first(c, sozTopicNames[c]!.length, TopicStatus.oturdu),
    ];
    final db = await openTestDb(t, seed: _seed(covered));
    await _open(t, db, '/sinav', height: 3200);
    await t.scrollUntilVisible(
      _key('konu-total'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('KONULAR'), findsOneWidget);
    expect(_key('konu-weak-din'), findsOneWidget);
    expect(_key('konu-weak-kimya'), findsOneWidget);
    expect(_key('konu-weak-biyoloji'), findsOneWidget);
    expect(_key('konu-weak-edebiyat'), findsNothing);
    expect(_key('konu-weak-tarih'), findsNothing);
    await _tap(t, _key('konular-all'));
    expect(currentLocation(t), '/sinav/konular');
  });

  group('text scale 1.3', () {
    testWidgets('konular and detay fit', (t) async {
      setTextScale13(t);
      final db = await openTestDb(
        t,
        seed: _seed(_first(ExamCourse.temelMatematik, 5, TopicStatus.oturdu)),
      );
      await _open(t, db, '/sinav/konular', height: 844);
      await expectFitsWhileScrolling(t, reason: 'konular');
      await _open(t, db, '/sinav/konular/temelMatematik', height: 844);
      await expectFitsWhileScrolling(t, reason: 'detay');
    });
  });

  group('goldens', () {
    final states = [
      ..._first(ExamCourse.tarih, 7, TopicStatus.oturdu),
      for (var i = 8; i <= 11; i++)
        _state(ExamCourse.tarih, i, TopicStatus.calisildi),
      for (var i = 12; i <= 14; i++)
        _state(ExamCourse.tarih, i, TopicStatus.tekrarLazim),
      _state(ExamCourse.tarih, 20, TopicStatus.calisildi, hidden: true),
      ..._first(ExamCourse.turkce, 9, TopicStatus.calisildi),
      ..._first(ExamCourse.din, 12, TopicStatus.oturdu),
      ..._first(ExamCourse.cografya, 4, TopicStatus.tekrarLazim),
    ];

    testWidgets('konular', (t) async {
      final db = await openTestDb(t, seed: _seed(states));
      await pumpPhone(
        t,
        const KonularScreen(),
        overrides: appOverrides(db, demoClock()),
        height: 1100,
      );
      await _settle(t);
      await expectGolden(t, 'konular');
    }, tags: 'golden');

    testWidgets('konu_detay', (t) async {
      final db = await openTestDb(t, seed: _seed(states));
      await pumpPhone(
        t,
        const KonuDetayScreen(ders: 'tarih'),
        overrides: appOverrides(db, demoClock()),
        height: 2600,
      );
      await _settle(t);
      await t.tap(find.text('Gizlileri göster'));
      await t.pumpAndSettle();
      await expectGolden(t, 'konu_detay');
    }, tags: 'golden');
  });
}
