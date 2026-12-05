import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mesk/app/providers.dart';
import 'package:mesk/app/router.dart';
import 'package:mesk/data/db.dart';
import 'package:mesk/data/goals_repo.dart';
import 'package:mesk/data/habits_repo.dart';
import 'package:mesk/data/kv_repo.dart';
import 'package:mesk/data/skills_repo.dart';
import 'package:mesk/domain/day.dart';
import 'package:mesk/domain/models.dart';
import 'package:mesk/features/character/character_screen.dart';
import 'package:mesk/features/focus/focus_screen.dart';
import 'package:mesk/features/goals/goal_plan_providers.dart';
import 'package:mesk/features/settings/testflight_reminder.dart';
import 'package:mesk/features/today/backup_reminder.dart';
import 'package:mesk/features/today/today_providers.dart';
import 'package:mesk/features/today/today_screen.dart';
import 'package:mesk/features/today/week_goal_card.dart';
import 'package:mesk/features/today/week_summary_line.dart';

import '../support/app_harness.dart';
import '../support/demo_data.dart';
import '../support/golden.dart';

/// The demo data with the last backup [days] days before the demo's "now".
Future<void> Function(MeskDb) _backupAgo(int? days) => (db) async {
  await seedDemo(db);
  final kv = KvRepo(db);
  final s = await kv.settings();
  await kv.saveSettings(
    s.copyWith(
      lastBackupAt: days == null
          ? null
          : demoClock().nowUtc().subtract(Duration(days: days)),
    ),
  );
};

/// The demo data plus an on-pace goal on Okuma with a nearer deadline than
/// the demo's (behind) İngilizce goal.
Future<void> _seedTwoGoals(MeskDb db) async {
  await seedDemo(db);
  await GoalsRepo(db).put(
    Goal(
      id: 'g-okuma',
      skillId: 'okuma',
      targetSeconds: 70 * 3600,
      deadline: const LocalDay(2026, 12, 31),
      createdAt: DateTime.utc(2026, 11, 16, 6),
    ),
  );
}

/// The demo data plus a goal on Yoga that needs 50 h by tomorrow.
Future<void> _seedHardGoal(MeskDb db) async {
  await seedDemo(db);
  await GoalsRepo(db).delete('g-ingilizce');
  await GoalsRepo(db).put(
    Goal(
      id: 'g-yoga',
      skillId: 'yoga',
      targetSeconds: 52 * 3600,
      deadline: const LocalDay(2026, 11, 22),
      createdAt: DateTime.utc(2026, 11, 16, 6),
    ),
  );
}

/// The demo data with İngilizce, the skill of the only goal, archived.
Future<void> _seedArchivedGoalSkill(MeskDb db) async {
  await seedDemo(db);
  final skills = SkillsRepo(db);
  final s = (await skills.get('ingilizce'))!;
  await skills.put(s.copyWith(archivedAt: DateTime.utc(2026, 11, 20)));
}

/// The demo data without its goal.
Future<void> _seedNoGoal(MeskDb db) async {
  await seedDemo(db);
  await GoalsRepo(db).delete('g-ingilizce');
}

/// No skills at all, onboarding done.
Future<void> _seedEmpty(MeskDb db) =>
    KvRepo(db).saveSettings(const AppSettings(onboarded: true));

Finder _inCard(Finder f) =>
    find.descendant(of: find.byType(WeekGoalCard), matching: f);

Future<void> _home(WidgetTester t) async {
  t.container().read(routerProvider).go('/bugun');
  await t.pumpAndSettle();
  // The tab keeps its scroll position; start from the top.
  await t.drag(find.byType(ListView).first, const Offset(0, 1500));
  await t.pumpAndSettle();
}

void main() {
  group('backupReminderDays', () {
    final now = DateTime.utc(2026, 11, 21, 18);
    int? days(AppSettings s) => backupReminderDays(s, now);

    test('recent backup shows nothing', () {
      expect(
        days(AppSettings(lastBackupAt: now.subtract(const Duration(days: 14)))),
        isNull,
      );
    });

    test('older than 14 days shows the day count', () {
      expect(
        days(AppSettings(lastBackupAt: now.subtract(const Duration(days: 15)))),
        15,
      );
    });

    test('never backed up shows the reminder without a count', () {
      expect(days(const AppSettings()), -1);
    });

    test('dismissal hides it for 7 days', () {
      final old = now.subtract(const Duration(days: 30));
      expect(
        days(
          AppSettings(
            lastBackupAt: old,
            backupReminderDismissedAt: now.subtract(const Duration(days: 6)),
          ),
        ),
        isNull,
      );
      expect(
        days(
          AppSettings(
            lastBackupAt: old,
            backupReminderDismissedAt: now.subtract(const Duration(days: 7)),
          ),
        ),
        30,
      );
    });
  });

  testWidgets('mockup numbers', (t) async {
    final db = await openTestDb(t);
    await pumpMeskApp(t, db, '/bugun');
    expect(find.text('21 KASIM · CUMARTESİ'), findsOneWidget);
    expect(find.text('bugün 1 / 3'), findsOneWidget);
    // Once in the week card, once in the recent list.
    expect(find.text('Sv. 23'), findsNWidgets(2));
    expect(
      find.textContaining('Marifetli', findRichText: true),
      findsOneWidget,
    );
    // The radar card left Today; the summary line keeps the total level.
    expect(find.text('TOPLAM SEVİYE'), findsNothing);
    expect(find.text('Toplam Sv. 220'), findsOneWidget);
    expect(find.text('Bugün 20 dk odak'), findsOneWidget);
    expect(find.text('Son çalıştıkların'), findsOneWidget);
    // The goal line of İngilizce, built from the goal card's own math.
    expect(find.textContaining('Hedef 100 sa'), findsOneWidget);
    // Recent backup: no reminder.
    expect(find.textContaining('Son yedeğin'), findsNothing);
  });

  testWidgets('rows open their pages', (t) async {
    final db = await openTestDb(t);
    await pumpMeskApp(t, db, '/bugun');
    await tapVisible(t, find.text('Sv. 23').last);
    expect(currentLocation(t), '/yetenekler/ingilizce');

    await _home(t);
    await tapVisible(t, find.text('Tümü').last);
    expect(currentLocation(t), '/yetenekler');

    await _home(t);
    await tapVisible(t, find.byTooltip('Ayarlar'));
    expect(currentLocation(t), '/ayarlar');

    await _home(t);
    await tapVisible(t, find.byTooltip('Yeni alışkanlık'));
    expect(currentLocation(t), '/aliskanlik/yeni');
  });

  testWidgets('empty habits show a guiding sentence and an action', (t) async {
    final db = await openTestDb(
      t,
      seed: (db) async {
        await seedDemo(db);
        for (final id in ['h-ingilizce', 'h-erken', 'h-sekersiz']) {
          await HabitsRepo(db).deleteWithChecks(id);
        }
      },
    );
    await pumpMeskApp(t, db, '/bugun');
    expect(find.text('Henüz alışkanlığın yok.'), findsOneWidget);
    await tapVisible(t, find.text('Yeni alışkanlık'));
    expect(currentLocation(t), '/aliskanlik/yeni');
  });

  testWidgets('Odaklan opens focus with last skill', (t) async {
    final db = await openTestDb(t);
    await pumpMeskApp(t, db, '/bugun');
    await tapVisible(t, find.byKey(const ValueKey('today-focus')));
    expect(currentLocation(t), startsWith('/odak'));
    expect(find.byType(FocusScreen), findsOneWidget);
    expect(find.text('İngilizce'), findsWidgets);
  });

  testWidgets('backup reminder after 14 days and dismiss', (t) async {
    final db = await openTestDb(t, seed: _backupAgo(15));
    await pumpMeskApp(t, db, '/bugun');
    expect(find.text('Son yedeğin üzerinden 15 gün geçti.'), findsOneWidget);

    await tapVisible(t, find.text('Yedek al'));
    expect(currentLocation(t), '/ayarlar');

    await _home(t);
    await tapVisible(t, find.text('Kapat'));
    expect(find.textContaining('Son yedeğin'), findsNothing);
    final saved = t.container().read(settingsProvider).value!;
    expect(saved.backupReminderDismissedAt, demoClock().nowUtc());
  });

  testWidgets('TestFlight expiry card shows when due and hides when not', (
    t,
  ) async {
    const text =
        'Bu TestFlight sürümü 5 gün içinde sona erecek. Yeni bir sürüm yükle.';
    final db = await openTestDb(t);
    await pumpMeskApp(
      t,
      db,
      '/bugun',
      overrides: [testflightLeftProvider.overrideWithValue(5)],
    );
    expect(find.text(text), findsOneWidget);

    final db2 = await openTestDb(t);
    await pumpMeskApp(
      t,
      db2,
      '/bugun',
      overrides: [testflightLeftProvider.overrideWithValue(null)],
    );
    expect(find.text(text), findsNothing);
  });

  testWidgets('no backup yet also shows the reminder', (t) async {
    final db = await openTestDb(t, seed: _backupAgo(null));
    await pumpMeskApp(t, db, '/bugun');
    expect(find.text('Henüz yedek almadın.'), findsOneWidget);
  });

  group('week goal card', () {
    testWidgets('shows the goal of the week with the pace copy', (t) async {
      final db = await openTestDb(t);
      await pumpMeskApp(t, db, '/bugun');
      expect(find.byType(WeekGoalCard), findsOneWidget);
      expect(_inCard(find.text('BU HAFTA')), findsOneWidget);
      expect(_inCard(find.text('İngilizce')), findsOneWidget);
      expect(_inCard(find.text('Sv. 23')), findsOneWidget);
      expect(_inCard(find.text('hedef 100 sa · 31 Mart')), findsOneWidget);
      // The demo week (golden of the plan screen): 20 dk of 3 sa 51 dk,
      // behind, 1 sa 46 dk is enough today, one week on pace so far.
      expect(
        _inCard(find.text('20 dk / 3 sa 51 dk', findRichText: true)),
        findsOneWidget,
      );
      expect(
        _inCard(find.text('Biraz geridesin; adım adım toparlarsın.')),
        findsOneWidget,
      );
      expect(_inCard(find.text('Bugün 1 sa 46 dk yeter.')), findsOneWidget);
      expect(
        _inCard(find.text('Geçen haftanın hedefi tamamdı')),
        findsOneWidget,
      );
      // One goal: no page dots.
      expect(find.bySemanticsLabel(RegExp('Hedef 1 / 1')), findsNothing);
    });

    testWidgets('tapping the card opens the plan', (t) async {
      final db = await openTestDb(t);
      await pumpMeskApp(t, db, '/bugun');
      await tapVisible(t, _inCard(find.text('İngilizce')));
      expect(currentLocation(t), '/plan/g-ingilizce');
    });

    testWidgets('Odaklan preselects the skill of the goal', (t) async {
      final db = await openTestDb(t, seed: _seedTwoGoals);
      await pumpMeskApp(t, db, '/bugun');
      await t.drag(find.byType(PageView), const Offset(-300, 0));
      await t.pumpAndSettle();
      await tapVisible(t, find.byKey(const ValueKey('week-goal-focus-okuma')));
      expect(currentLocation(t), '/odak?skill=okuma');
      expect(find.byType(FocusScreen), findsOneWidget);
      expect(find.text('Okuma'), findsWidgets);
    });

    testWidgets('two goals page horizontally, the behind one first', (t) async {
      final db = await openTestDb(t, seed: _seedTwoGoals);
      await pumpMeskApp(t, db, '/bugun');
      final pager = t.widget<PageView>(find.byType(PageView));
      expect(pager.childrenDelegate.estimatedChildCount, 2);
      expect(_inCard(find.text('İngilizce')), findsOneWidget);
      expect(_inCard(find.text('Okuma')), findsNothing);
      expect(find.bySemanticsLabel(RegExp('Hedef 1 / 2')), findsOneWidget);
      final height = t.getSize(find.byType(WeekGoalCard)).height;

      await t.drag(find.byType(PageView), const Offset(-300, 0));
      await t.pumpAndSettle();
      expect(_inCard(find.text('Okuma')), findsOneWidget);
      expect(_inCard(find.text('Tempodasın.')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Hedef 2 / 2')), findsOneWidget);
      // The card keeps its height from page to page.
      expect(t.getSize(find.byType(WeekGoalCard)).height, height);
    });

    testWidgets('off-plan today and a goal without a pace yet', (t) async {
      final db = await openTestDb(
        t,
        seed: (db) async {
          await seedDemo(db);
          final repo = GoalsRepo(db);
          final demo = (await repo.get('g-ingilizce'))!;
          await repo.put(
            Goal(
              id: demo.id,
              skillId: demo.skillId,
              targetSeconds: demo.targetSeconds,
              deadline: demo.deadline,
              createdAt: demo.createdAt,
              planWeekdays: const {1},
            ),
          );
          await repo.put(
            Goal(
              id: 'g-yoga',
              skillId: 'yoga',
              targetSeconds: 50 * 3600,
              createdAt: DateTime.utc(2026, 11, 21, 6),
            ),
          );
        },
      );
      await pumpMeskApp(t, db, '/bugun');
      // Saturday is not a study day of İngilizce: no share today.
      expect(_inCard(find.text('İngilizce')), findsOneWidget);
      expect(
        _inCard(find.text('Bugün plan dışı; çalışırsan öne geçersin.')),
        findsOneWidget,
      );

      await t.drag(find.byType(PageView), const Offset(-300, 0));
      await t.pumpAndSettle();
      expect(_inCard(find.text('Yoga')), findsOneWidget);
      expect(_inCard(find.text('hedef 50 sa · son tarih yok')), findsOneWidget);
      expect(
        _inCard(find.text('İlk haftanı başlat; tempon buradan çıkacak.')),
        findsOneWidget,
      );
      expect(_inCard(find.text('bu hafta yapılan')), findsOneWidget);
    });

    testWidgets('the goal of an archived skill leaves Today', (t) async {
      final db = await openTestDb(t, seed: _seedArchivedGoalSkill);
      await pumpMeskApp(t, db, '/bugun');
      expect(t.container().read(activeGoalPlansProvider).value, isEmpty);
      expect(find.byType(WeekGoalCard), findsNothing);
      expect(
        find.text('Bir hedef koy, haftalık planını çıkarayım.'),
        findsOneWidget,
      );
    });

    testWidgets('an unrealistic catch-up is named calmly', (t) async {
      final db = await openTestDb(t, seed: _seedHardGoal);
      await pumpMeskApp(t, db, '/bugun');
      expect(_inCard(find.text('Yoga')), findsOneWidget);
      expect(
        _inCard(
          find.text(
            'Bu hafta hedefe yetişmek zor; son tarihi uzatmayı '
            'düşünebilirsin.',
          ),
        ),
        findsOneWidget,
      );
      expect(_inCard(find.textContaining('yeter')), findsNothing);
      expect(_inCard(find.textContaining('kolay')), findsNothing);
    });

    testWidgets('no goal shows the invite and picks a skill', (t) async {
      final db = await openTestDb(t, seed: _seedNoGoal);
      await pumpMeskApp(t, db, '/bugun');
      expect(find.byType(WeekGoalCard), findsNothing);
      expect(
        find.text('Bir hedef koy, haftalık planını çıkarayım.'),
        findsOneWidget,
      );
      await tapVisible(t, find.text('Hedef koy'));
      await t.tap(find.text('Gitar'));
      await t.pumpAndSettle();
      expect(currentLocation(t), '/hedef/gitar');
    });

    testWidgets('no skill: the invite opens a new skill', (t) async {
      final db = await openTestDb(t, seed: _seedEmpty);
      await pumpMeskApp(t, db, '/bugun');
      await tapVisible(t, find.text('Hedef koy'));
      expect(currentLocation(t), '/yetenekler/yeni');
    });

    testWidgets('fits at text scale 1.3', (t) async {
      t.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      final db = await openTestDb(t, seed: _seedTwoGoals);
      await pumpMeskApp(t, db, '/bugun');
      expect(t.takeException(), isNull);
      await t.drag(find.byType(PageView), const Offset(-300, 0));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);

      final db2 = await openTestDb(t, seed: _seedNoGoal);
      await pumpMeskApp(t, db2, '/bugun');
      expect(t.takeException(), isNull);
    });
  });

  group('week summary', () {
    testWidgets('provider sums every skill this week and last week', (t) async {
      final db = await openTestDb(t);
      await pumpMeskApp(t, db, '/bugun');
      final s = t.container().read(weekSummaryProvider).value!;
      // Okuma (Thu) 1 sa 30 dk, Yazılım (Fri) 1 sa, İngilizce (Sat) 20 dk;
      // last week up to Saturday: İngilizce's 26 sa 46 dk on Tuesday.
      expect(s.thisWeek, 10200);
      expect(s.lastWeekSoFar, 96360);
      expect(s.totalLevel, 220);
      expect(
        find.text('Bu hafta 2 sa 50 dk', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.text('Geçen hafta bu güne kadar: 26\u00A0sa\u00A046\u00A0dk'),
        findsOneWidget,
      );
    });

    Future<void> pumpLine(WidgetTester t, int thisWeek, int last) => pumpPhone(
      t,
      Scaffold(
        body: WeekSummaryLine(
          summary: (thisWeek: thisWeek, lastWeekSoFar: last, totalLevel: 220),
        ),
      ),
    );

    testWidgets('compares with the same span of last week', (t) async {
      await pumpLine(t, 11200, 10000);
      expect(
        find.text('Bu hafta 3 sa 6 dk', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('geçen haftadan %12 fazla'), findsOneWidget);
      expect(find.text('Toplam Sv. 220'), findsOneWidget);
    });

    testWidgets('behind or equal: neutral line, no percentage', (t) async {
      await pumpLine(t, 5000, 10000);
      expect(
        find.text('Geçen hafta bu güne kadar: 2\u00A0sa\u00A046\u00A0dk'),
        findsOneWidget,
      );
      expect(find.textContaining('%'), findsNothing);
    });

    testWidgets('far ahead: no huge percentage', (t) async {
      // 1 min last week, 59 min this week would read "%5800 fazla".
      await pumpLine(t, 3540, 60);
      expect(find.text('geçen haftanın iki katından fazla'), findsOneWidget);
      expect(find.textContaining('%'), findsNothing);
      // Exactly double still reads as a percentage.
      await pumpLine(t, 7200, 3600);
      expect(find.text('geçen haftadan %100 fazla'), findsOneWidget);
    });

    testWidgets('no work last week: no comparison', (t) async {
      await pumpLine(t, 3600, 0);
      expect(find.text('Bu hafta 1 sa', findRichText: true), findsOneWidget);
      expect(find.textContaining('geçen', findRichText: true), findsNothing);
    });

    testWidgets('tapping the line opens Karakter', (t) async {
      final db = await openTestDb(t);
      await pumpMeskApp(t, db, '/bugun');
      await tapVisible(t, find.text('Toplam Sv. 220'));
      expect(currentLocation(t), '/karakter');
      // Pushed over Bugün: back returns there.
      await t.tap(find.byTooltip('Geri'));
      await t.pumpAndSettle();
      expect(currentLocation(t), '/bugun');
    });
  });

  group('character chip', () {
    testWidgets('shows the name and total level; opens Karakter, and back '
        'returns to Bugün', (t) async {
      final db = await openTestDb(t);
      await pumpMeskApp(t, db, '/bugun');
      final chip = find.byKey(TodayScreen.characterChipKey);
      expect(
        find.descendant(of: chip, matching: find.text('Gezgin')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: chip, matching: find.text(' · Sv. 220')),
        findsOneWidget,
      );
      expect(t.getSize(chip).height, greaterThanOrEqualTo(44));
      expect(t.getSize(chip).width, greaterThanOrEqualTo(44));

      await t.tap(chip);
      await t.pumpAndSettle();
      expect(currentLocation(t), '/karakter');
      expect(find.byType(CharacterScreen), findsOneWidget);

      await t.tap(find.byTooltip('Geri'));
      await t.pumpAndSettle();
      expect(currentLocation(t), '/bugun');
      expect(find.byType(CharacterScreen), findsNothing);
      expect(find.byType(TodayScreen), findsOneWidget);
    });

    testWidgets('a long name is shortened, the level stays, at text scale '
        '1.3', (t) async {
      t.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      final db = await openTestDb(
        t,
        seed: (db) async {
          await seedDemo(db);
          await KvRepo(db).saveCharacter(
            const Character(name: 'Uzun İsimli Bir Gezgin Yolcu'),
          );
        },
      );
      await pumpMeskApp(t, db, '/bugun');
      expect(t.takeException(), isNull);
      expect(find.text(' · Sv. 220'), findsOneWidget);
    });
  });

  testWidgets('today', (t) async {
    final db = await openTestDb(t);
    await pumpPhone(
      t,
      const TodayScreen(),
      overrides: appOverrides(db, demoClock()),
    );
    await expectGolden(t, 'today');
  }, tags: 'golden');

  testWidgets('today without a goal', (t) async {
    final db = await openTestDb(t, seed: _seedNoGoal);
    await pumpPhone(
      t,
      const TodayScreen(),
      overrides: appOverrides(db, demoClock()),
    );
    await expectGolden(t, 'today_no_goal');
  }, tags: 'golden');
}
