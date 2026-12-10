import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mesk/app/providers.dart';
import 'package:mesk/data/kv_repo.dart';
import 'package:mesk/data/log_pipeline.dart';
import 'package:mesk/domain/day.dart';
import 'package:mesk/domain/habits.dart';
import 'package:mesk/domain/level_curve.dart';
import 'package:mesk/domain/level_events.dart';
import 'package:mesk/domain/models.dart';
import 'package:mesk/features/celebrations/cards.dart';
import 'package:mesk/features/celebrations/celebration_host.dart';
import 'package:mesk/features/mosaic/mosaic_painter.dart';
import 'package:mesk/features/skills/skill_detail_screen.dart';
import 'package:mesk/features/today/today_screen.dart';
import 'package:mesk/services/notifications.dart';
import 'package:mesk/ui/theme.dart';

import '../support/app_harness.dart';
import '../support/demo_data.dart';
import '../support/golden.dart';
import '../support/haptics.dart';
import '../support/mosaic_data.dart';

void _push(WidgetTester t, List<Celebration> cards) =>
    t.container().read(celebrationQueueProvider.notifier).push(cards);

TimeEntry _hitabet(int seconds) => TimeEntry(
  id: 'new-hitabet',
  skillId: 'hitabet',
  startedAt: DateTime.utc(2026, 11, 21, 15),
  endedAt: DateTime.utc(2026, 11, 21, 15).add(Duration(seconds: seconds)),
  offsetMinutes: 180,
  seconds: seconds,
  source: EntrySource.manual,
  pomodoros: 0,
);

/// A button that runs [action] through [runAndCelebrate].
class _Runner extends ConsumerWidget {
  const _Runner(this.action);

  final Future<PipelineResult> Function(WidgetRef ref) action;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Center(
    child: TextButton(
      onPressed: () => runAndCelebrate(ref, () => action(ref)),
      child: const Text('Çalıştır'),
    ),
  );
}

/// Keeps the data every habit reminder plan was made from.
class _PlanRecorder extends FakeNotificationService {
  final List<({List<Habit> habits, LocalDay today, HabitDayData data})> plans =
      [];

  @override
  Future<void> scheduleHabitReminders(
    List<Habit> habits,
    LocalDay today,
    HabitDayData data, {
    bool sound = true,
    bool vibration = true,
  }) async {
    plans.add((habits: habits, today: today, data: data));
    await super.scheduleHabitReminders(
      habits,
      today,
      data,
      sound: sound,
      vibration: vibration,
    );
  }
}

const _yastik = Celebration(
  kind: CelebrationKind.yastikMertebe,
  title: 'Yastık: Sandık',
  detail: '3,2 aylık zorunlu giderin kenarda.',
);

/// Pumps one overlay on a bare app, without settling, so the entrance can be
/// stepped.
Future<void> _pumpOverlay(WidgetTester t, {bool disableAnimations = false}) =>
    t.pumpWidget(
      MaterialApp(
        theme: buildMeskTheme(),
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(disableAnimations: disableAnimations),
            child: CelebrationOverlay(celebration: _yastik, onDismiss: () {}),
          ),
        ),
      ),
    );

double _headlineOpacity(WidgetTester t) => t
    .widget<Opacity>(find.byKey(const ValueKey('celebration-headline')))
    .opacity;

void main() {
  testWidgets('celebration headline blinks on/off/on within the entrance', (
    t,
  ) async {
    await _pumpOverlay(t);
    final seen = [_headlineOpacity(t)];
    for (var i = 0; i < 3; i++) {
      await t.pump(const Duration(milliseconds: 80));
      seen.add(_headlineOpacity(t));
    }
    // 0, 80, 160 and 240 ms: on, off, on, on; never a value in between.
    expect(seen, [1, 0, 1, 1]);
    await t.pumpAndSettle();
    expect(_headlineOpacity(t), 1);
  });

  testWidgets('reduced motion shows static headline and stars', (t) async {
    await _pumpOverlay(t, disableAnimations: true);
    expect(find.byKey(const ValueKey('celebration-headline')), findsOneWidget);
    expect(_headlineOpacity(t), 1);
    expect(find.byKey(const ValueKey('star-frame-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('star-frame-2')), findsOneWidget);
    expect(t.binding.transientCallbackCount, 0);
    await t.pump(const Duration(milliseconds: 80));
    expect(_headlineOpacity(t), 1);
  });

  testWidgets('stars appear in two frames', (t) async {
    await _pumpOverlay(t);
    expect(find.byKey(const ValueKey('star-frame-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('star-frame-2')), findsNothing);
    await t.pump(const Duration(milliseconds: 240));
    expect(find.byKey(const ValueKey('star-frame-2')), findsOneWidget);
    await t.pumpAndSettle();
  });

  testWidgets('multi-level combined card', (t) async {
    final db = await openTestDb(t);
    await pumpMeskApp(t, db, '/bugun');
    // Two hours lift Hitabet from 5 to 8 in one save.
    final result = (await t.runAsync(
      () => LogPipeline(db, demoClock()).saveEntry(_hitabet(7200)),
    ))!;
    final levelCards = result.celebrations
        .where((c) => c.kind == CelebrationKind.levelUp)
        .toList();
    expect(levelCards, hasLength(1));
    _push(t, result.celebrations);
    await t.pumpAndSettle();

    expect(find.byType(CelebrationOverlay), findsOneWidget);
    expect(find.text('HİTABET'), findsOneWidget);
    expect(find.text('Sv. 5 → 8'), findsOneWidget);
    expect(find.text(levelHoursLabel(8)), findsOneWidget);
    expect(find.textContaining('şükranla'), findsNothing);
    expect(find.textContaining('Sv. 6'), findsNothing);
    expect(find.textContaining('Sv. 7'), findsNothing);

    await t.tap(find.text('Devam'));
    await t.pumpAndSettle();
    expect(find.text('Sv. 5 → 8'), findsNothing);
  });

  testWidgets('runAndCelebrate queues the pipeline cards', (t) async {
    final db = await openTestDb(t);
    await pumpPhone(
      t,
      CelebrationHost(
        child: _Runner(
          (ref) => ref.read(pipelineProvider).saveEntry(_hitabet(3600)),
        ),
      ),
      overrides: appOverrides(db, demoClock()),
    );
    await t.tap(find.text('Çalıştır'));
    await t.pumpAndSettle();
    expect(find.text('Sv. 5 → 7'), findsOneWidget);
  });

  testWidgets('runAndCelebrate re-plans habit reminders from the new data', (
    t,
  ) async {
    final db = await openTestDb(t);
    final notes = _PlanRecorder();
    await pumpPhone(
      t,
      CelebrationHost(
        child: _Runner(
          // Thirty minutes of English completes the timed habit "İngilizce".
          (ref) => ref
              .read(pipelineProvider)
              .saveEntry(
                TimeEntry(
                  id: 'ing-sonra',
                  skillId: 'ingilizce',
                  startedAt: DateTime.utc(2026, 11, 21, 15),
                  endedAt: DateTime.utc(2026, 11, 21, 16),
                  offsetMinutes: 180,
                  seconds: 3600,
                  source: EntrySource.pomodoro,
                  pomodoros: 2,
                ),
              ),
        ),
      ),
      overrides: appOverrides(db, demoClock(), notifications: notes),
    );
    expect(notes.plans, isEmpty);
    await t.tap(find.text('Çalıştır'));
    await t.pumpAndSettle();

    expect(notes.plans, hasLength(1));
    final plan = notes.plans.single;
    final english = plan.habits.firstWhere((h) => h.skillId == 'ingilizce');
    expect(isCompletedOn(english, plan.today, plan.data), isTrue);
  });

  testWidgets('single level shows only the new level', (t) async {
    final db = await openTestDb(t);
    await pumpMeskApp(t, db, '/bugun');
    _push(t, [
      const Celebration(
        kind: CelebrationKind.levelUp,
        skillId: 'gitar',
        fromLevel: 18,
        toLevel: 19,
        viaBonus: true,
      ),
    ]);
    await t.pumpAndSettle();
    expect(find.text('Sv. 19'), findsOneWidget);
    expect(find.text('(bağ bonusu)'), findsOneWidget);
  });

  testWidgets('cards are shown one by one', (t) async {
    final db = await openTestDb(t);
    await pumpMeskApp(t, db, '/bugun');
    _push(t, [
      const Celebration(
        kind: CelebrationKind.levelUp,
        skillId: 'gitar',
        fromLevel: 18,
        toLevel: 19,
      ),
      const Celebration(
        kind: CelebrationKind.goalCompleted,
        skillId: 'ingilizce',
        goalId: 'g-ingilizce',
      ),
      const Celebration(
        kind: CelebrationKind.achievement,
        achievementKey: 'derin_dalis',
      ),
    ]);
    await t.pumpAndSettle();
    expect(find.text('Sv. 19'), findsOneWidget);
    expect(find.text('Hedefe ulaştın'), findsNothing);

    // Tapping anywhere on the card moves on.
    await t.tap(find.text('Sv. 19'));
    await t.pumpAndSettle();
    expect(find.text('Sv. 19'), findsNothing);
    expect(find.text('Hedefe ulaştın'), findsOneWidget);
    expect(find.text('İngilizce · 100 sa'), findsOneWidget);

    await t.tap(find.text('Devam'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('Derin Dalış'), findsOneWidget);
    expect(find.text('Tek oturumda 2 saat çalışma'), findsOneWidget);

    // The toast leaves by itself.
    await t.pump(const Duration(seconds: 5));
    await t.pumpAndSettle();
    expect(find.text('Derin Dalış'), findsNothing);
    expect(t.container().read(celebrationQueueProvider), isEmpty);
  });

  testWidgets('milestone shows level and hours, no band line', (t) async {
    final db = await openTestDb(t);
    await pumpMeskApp(t, db, '/bugun');
    _push(t, [
      const Celebration(
        kind: CelebrationKind.milestone,
        skillId: 'cizim',
        fromLevel: 49,
        toLevel: 50,
      ),
    ]);
    await t.pumpAndSettle();
    expect(find.text('Sv. 50'), findsWidgets);
    expect(thresholdSeconds(50) ~/ 3600, 183);
    expect(find.text('183 saat'), findsOneWidget);
    expect(find.textContaining('kademesine geçtin'), findsNothing);
    expect(find.text('Usta'), findsNothing);
  });

  testWidgets('level up card shows hours instead of a title', (t) async {
    final db = await openTestDb(t);
    await pumpMeskApp(t, db, '/bugun');
    _push(t, [
      const Celebration(
        kind: CelebrationKind.levelUp,
        skillId: 'gitar',
        fromLevel: 18,
        toLevel: 19,
      ),
    ]);
    await t.pumpAndSettle();
    expect(find.text('Sv. 19'), findsOneWidget);
    expect(find.text(levelHoursLabel(19)), findsOneWidget);
  });

  testWidgets('hidden tier reveals its hours', (t) async {
    final db = await openTestDb(t);
    await pumpMeskApp(t, db, '/bugun');
    _push(t, [
      const Celebration(
        kind: CelebrationKind.hiddenTier,
        skillId: 'yazilim',
        tier: HiddenTier.cinar,
      ),
    ]);
    await t.pump();
    expect(find.text('???'), findsOneWidget);
    await t.pumpAndSettle();
    double opacityOf(String text) => t
        .widget<Opacity>(
          find
              .ancestor(of: find.text(text), matching: find.byType(Opacity))
              .first,
        )
        .opacity;
    expect(opacityOf('2.500 saat'), 1);
    expect(opacityOf('???'), 0);
    expect(find.text('Bu yetenekte 2.500 saat emeği geçtin.'), findsOneWidget);
  });

  testWidgets('level up vibrates when enabled', (t) async {
    final haptics = recordHaptics(t);
    final db = await openTestDb(t);
    await pumpMeskApp(t, db, '/bugun');
    _push(t, [
      const Celebration(
        kind: CelebrationKind.levelUp,
        skillId: 'gitar',
        fromLevel: 18,
        toLevel: 19,
      ),
    ]);
    await t.pumpAndSettle();
    expect(haptics, ['HapticFeedbackType.mediumImpact']);
  });

  testWidgets('no vibration when disabled in settings', (t) async {
    final haptics = recordHaptics(t);
    final db = await openTestDb(t);
    await t.runAsync(() async {
      final kv = KvRepo(db);
      await kv.saveSettings((await kv.settings()).copyWith(vibration: false));
    });
    await pumpMeskApp(t, db, '/bugun');
    _push(t, [
      const Celebration(
        kind: CelebrationKind.levelUp,
        skillId: 'gitar',
        fromLevel: 18,
        toLevel: 19,
      ),
    ]);
    await t.pumpAndSettle();
    expect(find.text('Sv. 19'), findsOneWidget);
    expect(haptics, isEmpty);
  });

  testWidgets('celebration level up', (t) async {
    final db = await openTestDb(t);
    await pumpPhone(
      t,
      const CelebrationHost(child: SkillDetailScreen(skillId: 'hitabet')),
      overrides: appOverrides(db, demoClock()),
    );
    _push(t, [
      const Celebration(
        kind: CelebrationKind.levelUp,
        skillId: 'hitabet',
        fromLevel: 5,
        toLevel: 8,
        viaBonus: true,
      ),
    ]);
    await t.pumpAndSettle();
    await expectGolden(t, 'celebration_level_up');
  }, tags: 'golden');
  testWidgets('panelComplete card shows Pano tamamlandı', (t) async {
    final db = await openTestDb(t, seed: seedMosaic(130));
    await pumpMeskApp(t, db, '/bugun');
    _push(t, [
      const Celebration(kind: CelebrationKind.panelComplete, panel: 1),
    ]);
    await t.pumpAndSettle();

    expect(find.text('Pano tamamlandı'), findsOneWidget);
    expect(find.text('1. pano · 50 saat emek'), findsOneWidget);
    final view = t.widget<MosaicPanelView>(
      find.descendant(
        of: find.byType(CelebrationOverlay),
        matching: find.byType(MosaicPanelView),
      ),
    );
    expect(view.panel.index, 0);
    expect(view.panel.complete, isTrue);

    await t.tap(find.text('Devam'));
    await t.pumpAndSettle();
    expect(find.text('Pano tamamlandı'), findsNothing);
  });

  testWidgets('Yastık mertebe card shows its title and detail', (t) async {
    var dismissed = 0;
    await pumpPhone(
      t,
      CelebrationOverlay(
        celebration: const Celebration(
          kind: CelebrationKind.yastikMertebe,
          title: 'Yastık: Sandık',
          detail: '3,2 aylık zorunlu giderin kenarda.',
        ),
        onDismiss: () => dismissed++,
      ),
    );
    expect(find.text('Yastık: Sandık'), findsOneWidget);
    expect(find.text('3,2 aylık zorunlu giderin kenarda.'), findsOneWidget);
    expect(find.text('Paylaş'), findsNothing);
    await t.tap(find.text('Devam'));
    expect(dismissed, 1);
  });

  testWidgets('money goal card offers Paylaş for its goal', (t) async {
    final shared = <String>[];
    await pumpPhone(
      t,
      CelebrationOverlay(
        celebration: const Celebration(
          kind: CelebrationKind.moneyGoal,
          goalId: 'pc',
          title: 'Muradına erdin',
          detail: 'Bilgisayar · 40.000 ₺',
        ),
        onDismiss: () {},
        onShareGoal: shared.add,
      ),
    );
    expect(find.text('Muradına erdin'), findsOneWidget);
    expect(find.text('Bilgisayar · 40.000 ₺'), findsOneWidget);
    await t.tap(find.text('Paylaş'));
    expect(shared, ['pc']);
  });

  testWidgets('Paylaş on a money goal card opens its Murat page', (t) async {
    final db = await openTestDb(t);
    await pumpMeskApp(t, db, '/bugun');
    _push(t, [
      const Celebration(
        kind: CelebrationKind.moneyGoal,
        goalId: 'pc',
        title: 'Muradına erdin',
        detail: 'Bilgisayar · 40.000 ₺',
      ),
    ]);
    await t.pumpAndSettle();
    await t.tap(find.text('Paylaş'));
    await t.pumpAndSettle();
    expect(find.text('Muradına erdin'), findsNothing);
    expect(currentLocation(t), '/kese/murat/pc');
  });

  testWidgets('celebration panel', (t) async {
    final db = await openTestDb(t, seed: seedMosaic(130));
    await pumpPhone(
      t,
      const CelebrationHost(child: TodayScreen()),
      overrides: appOverrides(db, demoClock()),
    );
    _push(t, [
      const Celebration(kind: CelebrationKind.panelComplete, panel: 1),
    ]);
    await t.pumpAndSettle();
    await expectGolden(t, 'celebration_panel');
  }, tags: 'golden');

  testWidgets('celebration yastık', (t) async {
    final db = await openTestDb(t);
    await pumpPhone(
      t,
      const CelebrationHost(child: TodayScreen()),
      overrides: appOverrides(db, demoClock()),
    );
    _push(t, [
      const Celebration(
        kind: CelebrationKind.yastikMertebe,
        title: 'Yastık: Sandık',
        detail: '3,2 aylık zorunlu giderin kenarda.',
      ),
    ]);
    await t.pumpAndSettle();
    await expectGolden(t, 'celebration_yastik');
  }, tags: 'golden');

  testWidgets('celebration murat', (t) async {
    final db = await openTestDb(t);
    await pumpPhone(
      t,
      const CelebrationHost(child: TodayScreen()),
      overrides: appOverrides(db, demoClock()),
    );
    _push(t, [
      const Celebration(
        kind: CelebrationKind.moneyGoal,
        goalId: 'pc',
        title: 'Muradına erdin',
        detail: 'Bilgisayar · 40.000 ₺',
      ),
    ]);
    await t.pumpAndSettle();
    await expectGolden(t, 'celebration_murat');
  }, tags: 'golden');
}
