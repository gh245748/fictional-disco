import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mesk/app/router.dart';
import 'package:mesk/data/db.dart';
import 'package:mesk/data/entries_repo.dart';
import 'package:mesk/data/goals_repo.dart';
import 'package:mesk/data/log_pipeline.dart';
import 'package:mesk/data/skills_repo.dart';
import 'package:mesk/domain/day.dart';
import 'package:mesk/domain/level_curve.dart';
import 'package:mesk/domain/models.dart';
import 'package:mesk/domain/stats.dart';
import 'package:mesk/features/entries/entry_form_screen.dart';
import 'package:mesk/features/hesapla/hesapla_screen.dart';
import 'package:mesk/features/hesapla/pace_sliders.dart';
import 'package:mesk/features/skills/skill_edit_screen.dart';

import '../support/app_harness.dart';
import '../support/demo_data.dart';
import '../support/golden.dart';

TimeEntry _entry(
  String id,
  String skillId,
  DateTime startedAt,
  int seconds, {
  EntrySource source = EntrySource.manual,
}) => TimeEntry(
  id: id,
  skillId: skillId,
  startedAt: startedAt,
  endedAt: startedAt.add(Duration(seconds: seconds)),
  offsetMinutes: 180,
  seconds: seconds,
  source: source,
  pomodoros: 0,
);

/// The demo data plus "Deneme" at Sv. 10 (nothing in the last 28 days, so
/// its pace is the 30 min x 5 days default) and "Hat" past Sv. 99.
Future<void> _seed(MeskDb db) async {
  await seedDemo(db);
  final skills = SkillsRepo(db);
  final created = DateTime.utc(2026, 1, 1);
  await skills.put(
    Skill(
      id: 'deneme',
      name: 'Deneme',
      primary: Stat.zihin,
      createdAt: created,
    ),
  );
  await skills.put(
    Skill(
      id: 'hat',
      name: 'Hat',
      primary: Stat.yaraticilik,
      createdAt: created,
    ),
  );
  final entries = EntriesRepo(db);
  // Sv. 10 starts at 15629 s, Sv. 11 at 19081 s.
  await entries.put(
    _entry('deneme-1', 'deneme', DateTime.utc(2026, 6, 1, 6), 16000),
  );
  // Sv. 99 is 1000 h; 1100 h of prior experience is past it.
  await entries.put(
    _entry(
      'hat-1',
      'hat',
      DateTime.utc(2025, 1, 1, 6),
      1100 * 3600,
      source: EntrySource.prior,
    ),
  );
  await LogPipeline(db, demoClock()).recomputeAll();
}

Future<MeskDb> _db(WidgetTester t) => openTestDb(t, seed: _seed);

Future<void> _mode(WidgetTester t, String title) async {
  await tapVisible(t, find.text(title));
}

Future<List<Goal>> _goals(WidgetTester t, MeskDb db) async =>
    (await t.runAsync(() => GoalsRepo(db).all()))!;

void main() {
  group('forward', () {
    testWidgets('forward shows Çıraklık with a date for a Sv. 10 skill', (
      t,
    ) async {
      final db = await _db(t);
      await pumpMeskApp(t, db, '/hesapla?skill=deneme');
      expect(find.text('Deneme'), findsOneWidget);
      // 30 min x 5 days = 9000 s a week; Sv. 11 is 3081 s away (3 days),
      // Çıraklık (Sv. 25, 122343 s) 106343 s away: 83 days -> 12 February.
      expect(find.text('Sv. 11 · Azimli'), findsOneWidget);
      expect(find.text('Çıraklık Belgesi'), findsOneWidget);
      expect(find.textContaining('12 Şubat'), findsOneWidget);
      expect(find.text('Bu, şu anki tempon.'), findsOneWidget);
    });

    testWidgets(
      'moving the minutes slider changes the comparison line to "… erken"',
      (t) async {
        final db = await _db(t);
        await pumpMeskApp(t, db, '/hesapla?skill=deneme');
        final slider = find.descendant(
          of: find.byKey(PaceSliders.minutesKey),
          matching: find.byType(Slider),
        );
        await t.ensureVisible(slider);
        await t.pumpAndSettle();
        final rect = t.getRect(slider);
        await t.tapAt(Offset(rect.right - 30, rect.center.dy));
        await t.pumpAndSettle();
        expect(find.text('Bu, şu anki tempon.'), findsNothing);
        expect(
          find.textContaining(RegExp(r'^Şu anki tempona göre .+ erken$')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'a Sv. 99 skill shows the next hidden tier and no certificates',
      (t) async {
        final db = await _db(t);
        await pumpMeskApp(t, db, '/hesapla?skill=hat');
        expect(find.text('Çınar · 2500 saat'), findsOneWidget);
        expect(find.textContaining('Belgesi'), findsNothing);
        expect(find.textContaining('İcazetname'), findsNothing);
        // The yardstick (Sv. 99) is behind it: no comparison line.
        expect(find.textContaining('tempon'), findsNothing);
      },
    );

    testWidgets('the panels line follows the pace', (t) async {
      final db = await _db(t);
      await pumpMeskApp(t, db, '/hesapla?skill=deneme');
      // 30 x 5 x 52 / 3000 = 2.6 -> 2.
      expect(find.text('Bu tempoyla yılda +2 pano'), findsOneWidget);
    });
  });

  group('backward', () {
    testWidgets(
      'backward with a reached target shows Bu hedefe zaten ulaştın and no '
      'save button',
      (t) async {
        final db = await _db(t);
        await pumpMeskApp(t, db, '/hesapla?skill=yazilim');
        await _mode(t, 'Ne kadar gerekir');
        await tapVisible(t, find.byKey(const ValueKey('target-hours')));
        await t.enterText(
          find.byKey(const ValueKey('target-hours-field')),
          '10',
        );
        await t.pumpAndSettle();
        expect(find.text('Bu hedefe zaten ulaştın.'), findsOneWidget);
        expect(find.text('Hedef olarak kaydet'), findsNothing);
        expect(find.text('Hedefi güncelle'), findsNothing);
      },
    );

    testWidgets('Hedef olarak kaydet creates one goal and navigates to '
        '/plan/<id>', (t) async {
      final db = await _db(t);
      await pumpMeskApp(t, db, '/hesapla?skill=deneme');
      await _mode(t, 'Ne kadar gerekir');
      // Defaults: Sv. 25 (the next certificate), 90 days ahead, 5 days.
      expect(find.text('Sv. 25 · Kalfa'), findsOneWidget);
      expect(
        find.textContaining(RegExp(r'^Günde .+, haftada 5 gün — haftalık ')),
        findsOneWidget,
      );
      await tapVisible(t, find.text('Hedef olarak kaydet'));

      final goals = (await _goals(
        t,
        db,
      )).where((g) => g.skillId == 'deneme').toList();
      expect(goals, hasLength(1));
      final goal = goals.single;
      expect(goal.active, isTrue);
      expect(goal.targetSeconds, thresholdSeconds(25));
      expect(goal.deadline, const LocalDay(2026, 11, 21).addDays(90));
      expect(goal.planWeekdays, {1, 2, 3, 4, 5});
      expect(currentLocation(t), '/plan/${goal.id}');
    });

    testWidgets('with an active goal the button reads Hedefi güncelle and '
        'updates that goal (still one active goal)', (t) async {
      final db = await _db(t);
      await pumpMeskApp(t, db, '/hesapla?skill=ingilizce');
      await _mode(t, 'Ne kadar gerekir');
      expect(find.text('Hedef olarak kaydet'), findsNothing);
      // Every day of the week: no study days on the goal.
      await tapVisible(t, find.byKey(const ValueKey('need-days-7')));
      await tapVisible(t, find.text('Hedefi güncelle'));

      final goals = (await _goals(
        t,
        db,
      )).where((g) => g.skillId == 'ingilizce').toList();
      expect(goals.where((g) => g.active), hasLength(1));
      final goal = goals.singleWhere((g) => g.active);
      expect(goal.id, 'g-ingilizce');
      expect(goal.targetSeconds, thresholdSeconds(25));
      expect(goal.deadline, const LocalDay(2026, 11, 21).addDays(90));
      expect(goal.planWeekdays, isEmpty);
      expect(currentLocation(t), '/plan/g-ingilizce');
    });

    testWidgets('a target far beyond the date is called hard', (t) async {
      final db = await _db(t);
      await pumpMeskApp(t, db, '/hesapla?skill=deneme');
      await _mode(t, 'Ne kadar gerekir');
      await tapVisible(t, find.byKey(const ValueKey('target-hours')));
      await t.enterText(
        find.byKey(const ValueKey('target-hours-field')),
        '5000',
      );
      await t.pumpAndSettle();
      expect(
        find.text(
          'Bu tarihe yetişmek zor; tarihi ileri almayı düşünebilirsin.',
        ),
        findsOneWidget,
      );
    });
  });

  group('trial', () {
    testWidgets('trial shows 4 rows and the "1 yıl" row\'s level', (t) async {
      final db = await _db(t);
      await pumpMeskApp(t, db, '/hesapla');
      await _mode(t, 'Yeni bir şey');
      for (final h in ['1 ay', '6 ay', '1 yıl', '5 yıl']) {
        expect(find.text(h), findsOneWidget, reason: h);
      }
      // 365 days at 9000 s a week = 469285 s: Sv. 43 (455073..481510).
      expect(
        t.widget<Text>(find.byKey(const ValueKey('trial-level-1 yıl'))).data,
        'Sv. 43',
      );
      expect(find.textContaining('Çıraklık Belgesi'), findsOneWidget);
    });

    testWidgets('Bu yeteneği ekle opens the new-skill screen with the name '
        'prefilled', (t) async {
      final db = await _db(t);
      await pumpMeskApp(t, db, '/hesapla');
      await _mode(t, 'Yeni bir şey');
      await t.enterText(find.byKey(const ValueKey('trial-name')), 'Keman');
      await t.pumpAndSettle();
      await tapVisible(t, find.text('Bu yeteneği ekle'));
      expect(currentLocation(t), '/yetenekler/yeni?ad=Keman');
      expect(find.byType(SkillEditScreen), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(SkillEditScreen),
          matching: find.widgetWithText(TextField, 'Keman'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('creating from it with onceki=1 lands on the prior-experience '
        'entry form', (t) async {
      final db = await _db(t);
      await pumpMeskApp(t, db, '/hesapla');
      await _mode(t, 'Yeni bir şey');
      await t.enterText(find.byKey(const ValueKey('trial-name')), 'Keman');
      await t.enterText(find.byKey(const ValueKey('trial-prior')), '20');
      await t.pumpAndSettle();
      await tapVisible(t, find.text('Bu yeteneği ekle'));
      expect(currentLocation(t), '/yetenekler/yeni?ad=Keman&onceki=1');

      await tapVisible(t, find.byKey(const ValueKey('primary-yaraticilik')));
      await tapVisible(t, find.text('Kaydet'));
      final skills = (await t.runAsync(() => SkillsRepo(db).all()))!;
      final made = skills.singleWhere((s) => s.name == 'Keman');
      expect(currentLocation(t), '/kayit/yeni?skill=${made.id}&prior=1');
      expect(find.byType(EntryFormScreen), findsOneWidget);
      // Back goes to Hesapla, not to the finished new-skill form.
      t.container().read(routerProvider).pop();
      await t.pumpAndSettle();
      expect(find.byType(SkillEditScreen), findsNothing);
      expect(find.byType(HesaplaScreen), findsOneWidget);
    });
  });

  testWidgets('each section keeps its inputs while another is shown', (
    t,
  ) async {
    final db = await _db(t);
    await pumpMeskApp(t, db, '/hesapla?skill=deneme');
    await _mode(t, 'Ne kadar gerekir');
    await tapVisible(t, find.byKey(const ValueKey('need-days-3')));
    await _mode(t, 'Yeni bir şey');
    await t.enterText(find.byKey(const ValueKey('trial-name')), 'Keman');
    await t.pumpAndSettle();
    await _mode(t, 'Ne kadar gerekir');
    expect(find.textContaining('haftada 3 gün'), findsOneWidget);
    await _mode(t, 'Yeni bir şey');
    expect(find.widgetWithText(TextField, 'Keman'), findsOneWidget);
  });

  testWidgets('text scale 1.3: no overflow in any section', (t) async {
    t.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    final db = await _db(t);
    await pumpMeskApp(t, db, '/hesapla?skill=ingilizce');
    expect(t.takeException(), isNull);
    for (final mode in [
      'Ne kadar gerekir',
      'Yeni bir şey',
      'Ne zaman varırım',
    ]) {
      await _mode(t, mode);
      expect(t.takeException(), isNull, reason: mode);
      // Every section scrolls to its end without overflow.
      await t.drag(find.byType(Scrollable).first, const Offset(0, -2000));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull, reason: mode);
      await t.drag(find.byType(Scrollable).first, const Offset(0, 2000));
      await t.pumpAndSettle();
    }
    // The mode segments stay at least 44 px tall.
    for (final mode in [
      'Ne zaman varırım',
      'Ne kadar gerekir',
      'Yeni bir şey',
    ]) {
      final segment = find.ancestor(
        of: find.text(mode),
        matching: find.byType(InkWell),
      );
      expect(t.getSize(segment.first).height, greaterThanOrEqualTo(44));
    }
  });

  group('goldens', () {
    Future<void> pumpScreen(WidgetTester t, String mode) async {
      final db = await _db(t);
      await pumpPhone(
        t,
        const HesaplaScreen(skillId: 'ingilizce'),
        overrides: appOverrides(db, demoClock()),
        height: 1100,
      );
      if (mode != 'Ne zaman varırım') {
        await t.tap(find.text(mode));
        await t.pumpAndSettle();
      }
    }

    testWidgets('forward', (t) async {
      await pumpScreen(t, 'Ne zaman varırım');
      await expectGolden(t, 'hesapla_forward');
    }, tags: 'golden');

    testWidgets('backward', (t) async {
      await pumpScreen(t, 'Ne kadar gerekir');
      await expectGolden(t, 'hesapla_backward');
    }, tags: 'golden');

    testWidgets('trial', (t) async {
      await pumpScreen(t, 'Yeni bir şey');
      await t.enterText(find.byKey(const ValueKey('trial-name')), 'Keman');
      await t.enterText(find.byKey(const ValueKey('trial-prior')), '20');
      await t.pumpAndSettle();
      await expectGolden(t, 'hesapla_trial');
    }, tags: 'golden');
  });
}
