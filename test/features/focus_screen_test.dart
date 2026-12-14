import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mesk/app/providers.dart';
import 'package:mesk/app/router.dart';
import 'package:mesk/data/db.dart';
import 'package:mesk/data/entries_repo.dart';
import 'package:mesk/data/exam_repos.dart';
import 'package:mesk/data/kv_repo.dart';
import 'package:mesk/data/log_pipeline.dart';
import 'package:mesk/data/presets_repo.dart';
import 'package:mesk/data/skills_repo.dart';
import 'package:sembast/sembast.dart' show DatabaseClient;
import 'package:mesk/domain/day.dart';
import 'package:mesk/domain/exam/exam_models.dart';
import 'package:mesk/domain/exam/exam_template.dart';
import 'package:mesk/domain/models.dart';
import 'package:mesk/domain/timer_machine.dart';
import 'package:mesk/features/focus/focus_screen.dart';
import 'package:mesk/features/focus/timer_controller.dart';
import 'package:mesk/features/settings/presets_screen.dart';
import 'package:mesk/services/notifications.dart';
import 'package:mesk/ui/pixel/pixel_glyphs.dart';

import '../support/app_harness.dart';
import '../support/demo_data.dart';
import '../support/golden.dart';
import '../support/haptics.dart';
import '../support/pixel_finders.dart';

const _busy = 'Önce mevcut oturumu bitir ya da kaydet.';

/// 25/5/15/4 with both auto-start flags on.
const _autoAll = TimerPreset(
  'oto',
  'Otomatik',
  25,
  5,
  15,
  4,
  true,
  true,
  false,
);

Future<TimerState> _storedTimer(WidgetTester t, MeskDb db) async =>
    (await t.runAsync(() => KvRepo(db).timer()))!;

Future<List<TimeEntry>> _newEntries(
  WidgetTester t,
  MeskDb db,
  String skillId,
) async => [
  for (final e in (await t.runAsync(() => EntriesRepo(db).forSkill(skillId)))!)
    if (!e.id.startsWith('$skillId-')) e,
];

/// Lets the clock move on by [d] and the screen's ticker catch up.
Future<void> _wait(WidgetTester t, FixedClock clock, Duration d) async {
  clock.advance(d);
  await t.pump(const Duration(seconds: 1));
  await t.pumpAndSettle();
}

/// A demo database whose stored timer is [timer].
Future<MeskDb> _dbWithTimer(
  WidgetTester t,
  TimerState Function(DateTime now) timer, {
  List<TimerPreset> presets = const [],
}) => openTestDb(
  t,
  seed: (db) async {
    await seedDemo(db);
    for (final p in presets) {
      await PresetsRepo(db).put(p);
    }
    await KvRepo(db).saveTimer(timer(demoClock().utc));
  },
);

/// Klasik on İngilizce: one full pomodoro, a break, then 8 minutes of the
/// second work phase.
TimerState _secondPomodoro(DateTime now) {
  final s = TimerMachine.start(
    mode: TimerMode.pomodoro,
    skillId: 'ingilizce',
    preset: TimerPreset.builtIns.first,
    now: now.subtract(const Duration(minutes: 38)),
  );
  return TimerMachine.startNextPhase(
    s,
    now.subtract(const Duration(minutes: 8)),
  );
}

void main() {
  testWidgets('focus tab starts, pauses and resumes', (t) async {
    final db = await openTestDb(t);
    final clock = demoClock();
    await pumpMeskApp(t, db, '/odak', clock: clock);

    // Last skill and its preset are preselected.
    expect(find.text('İngilizce'), findsOneWidget);
    expect(
      t
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Klasik 25/5'))
          .selected,
      isTrue,
    );
    expect(find.text('25:00'), findsOneWidget);
    expect(find.text('Çalışma'), findsOneWidget);
    expect(find.text('1. pomodoro'), findsOneWidget);

    await tapVisible(t, find.text('Başlat'));
    final started = await _storedTimer(t, db);
    expect(started.status, TimerStatus.running);
    expect(started.skillId, 'ingilizce');
    expect(started.preset!.id, 'klasik');
    expect(find.text('Duraklat'), findsOneWidget);
    expect(find.text('Sonraki aşama'), findsOneWidget);
    expect(find.text('Bitir'), findsOneWidget);

    await _wait(t, clock, const Duration(minutes: 1, seconds: 30));
    expect(find.text('23:30'), findsOneWidget);

    await tapVisible(t, find.text('Duraklat'));
    expect((await _storedTimer(t, db)).status, TimerStatus.paused);
    await _wait(t, clock, const Duration(minutes: 5));
    expect(find.text('23:30'), findsOneWidget);
    await tapVisible(t, find.text('Devam'));
    expect((await _storedTimer(t, db)).status, TimerStatus.running);
  });

  testWidgets('skill route preselects the skill', (t) async {
    final db = await openTestDb(t);
    await pumpMeskApp(t, db, '/odak?skill=okuma');
    expect(find.text('Okuma'), findsOneWidget);
    await tapVisible(t, find.text('Serbest'));
    expect(find.text('00:00'), findsOneWidget);
    await tapVisible(t, find.text('Başlat'));
    final started = await _storedTimer(t, db);
    expect(started.skillId, 'okuma');
    expect(started.mode, TimerMode.free);
  });

  testWidgets('one session at a time', (t) async {
    final db = await openTestDb(t);
    await pumpMeskApp(t, db, '/odak');
    await tapVisible(t, find.text('Başlat'));
    expect(find.text(_busy), findsNothing);

    // "Başlat" on another skill while İngilizce runs.
    t.container().read(routerProvider).go('/odak?skill=okuma');
    await t.pumpAndSettle();
    expect(find.text(_busy), findsOneWidget);
    expect((await _storedTimer(t, db)).skillId, 'ingilizce');
    expect(find.text('İngilizce'), findsOneWidget);
    expect(find.text('Başlat'), findsNothing);
  });

  testWidgets('clock jump backwards shows 00:00 not negative', (t) async {
    final db = await openTestDb(t);
    final clock = demoClock();
    await pumpMeskApp(t, db, '/odak', clock: clock);
    await tapVisible(t, find.text('Serbest'));
    await tapVisible(t, find.text('Başlat'));
    expect(find.text('Serbest'), findsWidgets);
    await _wait(t, clock, const Duration(seconds: 5));
    expect(find.text('00:05'), findsOneWidget);

    await _wait(t, clock, const Duration(minutes: -10));
    expect(find.text('00:00'), findsOneWidget);
    expect(find.textContaining('-'), findsNothing);
  });

  testWidgets('finish saves the session through the summary', (t) async {
    final db = await openTestDb(t);
    final clock = demoClock();
    await pumpMeskApp(t, db, '/odak', clock: clock);
    await tapVisible(t, find.text('Başlat'));
    // Work 0-25 and the break 25-30 have passed; the timer waits.
    await _wait(t, clock, const Duration(minutes: 31));
    expect(find.text('Çalışma'), findsOneWidget);
    expect(find.text('Sonraki aşama'), findsOneWidget);

    await tapVisible(t, find.text('Bitir'));
    expect(find.text('Oturum özeti'), findsOneWidget);
    expect(find.text('25 dk'), findsOneWidget);
    expect(find.text('Tamamlanan pomodoro'), findsOneWidget);
    await t.enterText(find.byKey(const ValueKey('summary-note')), 'Dinleme');
    await tapVisible(t, find.text('Kaydet'));

    final saved = (await _newEntries(t, db, 'ingilizce')).single;
    expect(saved.source, EntrySource.pomodoro);
    expect(saved.seconds, 1500);
    expect(saved.pomodoros, 1);
    expect(saved.note, 'Dinleme');
    expect((await _storedTimer(t, db)).status, TimerStatus.idle);
    expect(find.text('Oturum özeti'), findsNothing);
  });

  testWidgets('summary trims and changes the skill', (t) async {
    final db = await openTestDb(t);
    final clock = demoClock();
    await pumpMeskApp(t, db, '/odak', clock: clock);
    await tapVisible(t, find.text('Serbest'));
    await tapVisible(t, find.text('Başlat'));
    await _wait(t, clock, const Duration(minutes: 90));

    await tapVisible(t, find.text('Bitir'));
    expect(find.text('1 sa 30 dk'), findsOneWidget);
    // The skill picker's arrow is the pixel glyph.
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('summary-skill')),
        matching: findGlyph(PixelGlyph.expandMore),
      ),
      findsOneWidget,
    );
    expect(find.text('Tamamlanan pomodoro'), findsNothing);
    final slider = find.byKey(const ValueKey('summary-trim'));
    await t.drag(slider, const Offset(-2000, 0));
    await t.pumpAndSettle();
    expect(find.text('1 dk'), findsOneWidget);

    await t.tap(find.byKey(const ValueKey('summary-skill')));
    await t.pumpAndSettle();
    await t.tap(find.text('Satranç').last);
    await t.pumpAndSettle();
    await tapVisible(t, find.text('Kaydet'));

    expect(await _newEntries(t, db, 'ingilizce'), isEmpty);
    final saved = (await _newEntries(t, db, 'satranc')).single;
    expect(saved.source, EntrySource.free);
    expect(saved.seconds, 60);
  });

  testWidgets('too short shows the snackbar and saves nothing', (t) async {
    final db = await openTestDb(t);
    final clock = demoClock();
    await pumpMeskApp(t, db, '/odak', clock: clock);
    await tapVisible(t, find.text('Başlat'));
    await _wait(t, clock, const Duration(seconds: 40));
    await tapVisible(t, find.text('Bitir'));
    await tapVisible(t, find.text('Kaydet'));
    expect(
      find.text('1 dakikadan kısa oturumlar kaydedilmez.'),
      findsOneWidget,
    );
    expect(await _newEntries(t, db, 'ingilizce'), isEmpty);
    expect((await _storedTimer(t, db)).status, TimerStatus.idle);
  });

  testWidgets('Vazgeç discards the session after asking', (t) async {
    final db = await openTestDb(t);
    final clock = demoClock();
    await pumpMeskApp(t, db, '/odak', clock: clock);
    await tapVisible(t, find.text('Başlat'));
    await _wait(t, clock, const Duration(minutes: 10));
    await tapVisible(t, find.text('Bitir'));
    await tapVisible(t, find.text('Vazgeç'));
    expect(find.text('Oturum kaydedilmeden bitsin mi?'), findsOneWidget);
    await tapVisible(t, find.text('Geri dön'));
    expect((await _storedTimer(t, db)).status, TimerStatus.running);

    await tapVisible(t, find.text('Vazgeç'));
    await tapVisible(t, find.widgetWithText(TextButton, 'Bitir'));
    expect((await _storedTimer(t, db)).status, TimerStatus.idle);
    expect(await _newEntries(t, db, 'ingilizce'), isEmpty);
    expect(find.text('Başlat'), findsOneWidget);
  });

  testWidgets('phases that start and end on the open screen are attended', (
    t,
  ) async {
    const quick = TimerPreset('kisa', 'Kısa', 1, 1, 15, 4, true, true, false);
    final clock = demoClock();
    final db = await _dbWithTimer(
      t,
      (now) => TimerMachine.start(
        mode: TimerMode.pomodoro,
        skillId: 'okuma',
        preset: quick,
        now: now,
      ),
    );
    await pumpMeskApp(t, db, '/odak', clock: clock);
    // Four minutes watched second by second: two work phases end.
    for (var i = 0; i < 4 * 60; i++) {
      clock.advance(const Duration(seconds: 1));
      await t.pump(const Duration(seconds: 1));
    }
    await t.pumpAndSettle();

    final stored = await _storedTimer(t, db);
    expect(stored.completedWork.length, greaterThanOrEqualTo(2));
    expect([
      for (final r in stored.completedWork) r.unattended,
    ], everyElement(false));
    expect(find.textContaining('Sen yokken'), findsNothing);
  });

  testWidgets('a watched phase end gives a strong haptic', (t) async {
    const quick = TimerPreset('kisa', 'Kısa', 1, 1, 15, 4, true, true, false);
    final clock = demoClock();
    final db = await _dbWithTimer(
      t,
      (now) => TimerMachine.start(
        mode: TimerMode.pomodoro,
        skillId: 'okuma',
        preset: quick,
        now: now,
      ),
    );
    final haptics = recordHaptics(t);
    await pumpMeskApp(t, db, '/odak', clock: clock);
    for (var i = 0; i < 90; i++) {
      clock.advance(const Duration(seconds: 1));
      await t.pump(const Duration(seconds: 1));
    }
    await t.pumpAndSettle();
    expect(haptics, ['HapticFeedbackType.heavyImpact']);
  });

  testWidgets('strong haptic fires once per phase even if reconcile fails', (
    t,
  ) async {
    const quick = TimerPreset('kisa', 'Kısa', 1, 1, 15, 4, true, true, false);
    final clock = demoClock();
    final db = await _dbWithTimer(
      t,
      (now) => TimerMachine.start(
        mode: TimerMode.pomodoro,
        skillId: 'okuma',
        preset: quick,
        now: now,
      ),
    );
    final haptics = recordHaptics(t);
    await pumpMeskApp(t, db, '/odak', clock: clock);
    // Reconcile keeps failing: the stored timer cannot be written.
    await t.runAsync(db.close);
    for (var i = 0; i < 75; i++) {
      clock.advance(const Duration(seconds: 1));
      await t.pump(const Duration(seconds: 1));
    }
    expect(haptics, ['HapticFeedbackType.heavyImpact']);
  });

  testWidgets('no strong haptic when vibration is off', (t) async {
    const quick = TimerPreset('kisa', 'Kısa', 1, 1, 15, 4, true, true, false);
    final clock = demoClock();
    final db = await openTestDb(
      t,
      seed: (db) async {
        await seedDemo(db);
        final kv = KvRepo(db);
        await kv.saveSettings((await kv.settings()).copyWith(vibration: false));
        await kv.saveTimer(
          TimerMachine.start(
            mode: TimerMode.pomodoro,
            skillId: 'okuma',
            preset: quick,
            now: demoClock().utc,
          ),
        );
      },
    );
    final haptics = recordHaptics(t);
    await pumpMeskApp(t, db, '/odak', clock: clock);
    for (var i = 0; i < 90; i++) {
      clock.advance(const Duration(seconds: 1));
      await t.pump(const Duration(seconds: 1));
    }
    await t.pumpAndSettle();
    expect(haptics, isEmpty);
  });

  group('notification warning', () {
    const warning = 'Süre bitince bildirim gelmeyebilir.';

    Future<FakeNotificationService> pumpRunning(
      WidgetTester t,
      NotificationStatus status,
    ) async {
      final n = FakeNotificationService()..currentStatus = status;
      final db = await _dbWithTimer(
        t,
        (now) => TimerMachine.start(
          mode: TimerMode.pomodoro,
          skillId: 'ingilizce',
          preset: TimerPreset.builtIns.first,
          now: now,
        ),
      );
      await pumpMeskApp(t, db, '/odak', notifications: n);
      return n;
    }

    testWidgets('hidden when everything is fine', (t) async {
      await pumpRunning(t, NotificationStatus.healthy);
      expect(find.text(warning), findsNothing);
    });

    testWidgets('hidden without a running timer', (t) async {
      final n = FakeNotificationService()
        ..currentStatus = const NotificationStatus(
          available: true,
          notificationsEnabled: false,
          exactAlarmsAllowed: false,
        );
      final db = await openTestDb(t);
      await pumpMeskApp(t, db, '/odak', notifications: n);
      expect(find.text(warning), findsNothing);
    });

    testWidgets('unavailable notifications are named, with no fix', (t) async {
      await pumpRunning(t, NotificationStatus.unavailable);
      expect(
        find.text('Bildirimler çalışmıyor; süre bitince bildirim gelmeyecek.'),
        findsOneWidget,
      );
      expect(find.text('Düzelt'), findsNothing);
    });

    testWidgets('a habit reminder failure does not warn about the timer', (
      t,
    ) async {
      await pumpRunning(
        t,
        const NotificationStatus(
          available: true,
          notificationsEnabled: true,
          exactAlarmsAllowed: true,
          habitRemindersFailed: true,
        ),
      );
      expect(find.textContaining('bildirim'), findsNothing);
    });

    testWidgets('disabled notifications: Düzelt asks for permission', (
      t,
    ) async {
      final n = await pumpRunning(
        t,
        const NotificationStatus(
          available: true,
          notificationsEnabled: false,
          exactAlarmsAllowed: true,
        ),
      );
      expect(find.text(warning), findsOneWidget);
      await tapVisible(t, find.text('Düzelt'));
      expect(n.calls, contains('requestPermission'));
      expect(n.calls, isNot(contains('openExactAlarmSettings')));
    });

    testWidgets('inexact alarms: Düzelt opens the exact-alarm settings', (
      t,
    ) async {
      final n = await pumpRunning(
        t,
        const NotificationStatus(
          available: true,
          notificationsEnabled: true,
          exactAlarmsAllowed: false,
        ),
      );
      expect(find.text(warning), findsOneWidget);
      await tapVisible(t, find.text('Düzelt'));
      expect(n.calls, contains('openExactAlarmSettings'));
      expect(n.calls, isNot(contains('requestPermission')));
    });

    testWidgets('a failed schedule is named in the warning', (t) async {
      await pumpRunning(
        t,
        const NotificationStatus(
          available: true,
          notificationsEnabled: true,
          exactAlarmsAllowed: true,
          schedulingFailed: true,
        ),
      );
      expect(find.textContaining('Bildirim kurulamadı.'), findsOneWidget);
    });

    testWidgets('goes away once the status is healthy again', (t) async {
      final n = await pumpRunning(
        t,
        const NotificationStatus(
          available: true,
          notificationsEnabled: true,
          exactAlarmsAllowed: false,
        ),
      );
      n.currentStatus = NotificationStatus.healthy;
      await tapVisible(t, find.text('Düzelt'));
      expect(find.text(warning), findsNothing);
    });
  });

  testWidgets('unattended sheet asks which phases count', (t) async {
    final db = await _dbWithTimer(
      t,
      (now) => TimerMachine.start(
        mode: TimerMode.pomodoro,
        skillId: 'okuma',
        preset: _autoAll,
        now: now.subtract(const Duration(minutes: 90)),
      ),
      presets: [_autoAll],
    );
    final clock = demoClock();
    await pumpMeskApp(t, db, '/odak', clock: clock);

    expect(
      find.text(
        'Sen yokken 2 çalışma aşaması kendiliğinden devam etti. '
        'Hangilerini sayalım?',
      ),
      findsOneWidget,
    );
    // Local (UTC+3) start times of the phases at 30 and 60 minutes.
    expect(find.text('20:00'), findsOneWidget);
    expect(find.text('20:30'), findsOneWidget);
    expect(find.text('25 dk'), findsNWidgets(2));
    await t.tap(find.text('20:00'));
    await t.pumpAndSettle();
    await tapVisible(t, find.text('Tamam'));

    final s = await _storedTimer(t, db);
    expect([for (final r in s.completedWork) r.unattended], [false, false]);
    expect(s.completedWork.last.start, DateTime.utc(2026, 11, 21, 17));

    // Away again for an hour: the answer counted as an interaction, so work
    // from 18:00 (UTC) is attended; 18:30-18:55 ran on its own and the app
    // asks again when it comes back.
    for (final s in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      t.binding.handleAppLifecycleStateChanged(s);
    }
    await t.pump();
    clock.advance(const Duration(minutes: 60));
    for (final s in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      t.binding.handleAppLifecycleStateChanged(s);
    }
    await t.pumpAndSettle();
    expect(find.textContaining('Sen yokken 1 çalışma'), findsOneWidget);
    expect(find.text('21:30'), findsOneWidget);
    await tapVisible(t, find.text('Tamam'));
    expect(
      t.container().read(timerControllerProvider.notifier).unattendedPhases(),
      isEmpty,
    );
  });

  testWidgets('Bitir reviews unattended phases before the summary', (t) async {
    final db = await openTestDb(
      t,
      seed: (db) async {
        await seedDemo(db);
        await PresetsRepo(db).put(_autoAll);
      },
    );
    final clock = demoClock();
    await pumpMeskApp(t, db, '/odak', clock: clock);
    await tapVisible(t, find.text('Otomatik'));
    await tapVisible(t, find.text('Başlat'));
    // The screen stays open; the ticker only stores the passing phases.
    await _wait(t, clock, const Duration(minutes: 90));
    expect(find.textContaining('Sen yokken'), findsNothing);

    await tapVisible(t, find.text('Bitir'));
    expect(find.textContaining('Sen yokken 2 çalışma'), findsOneWidget);
    expect(find.text('Oturum özeti'), findsNothing);
    await tapVisible(t, find.text('Tamam'));
    expect(find.text('Oturum özeti'), findsOneWidget);
    // Only the attended first phase counts.
    expect(find.text('25 dk'), findsOneWidget);
  });

  testWidgets('Bitir does not summarize when the check-in fails', (t) async {
    final db = await openTestDb(
      t,
      seed: (db) async {
        await seedDemo(db);
        await PresetsRepo(db).put(_autoAll);
      },
    );
    final clock = demoClock();
    await pumpMeskApp(t, db, '/odak', clock: clock);
    await tapVisible(t, find.text('Otomatik'));
    await tapVisible(t, find.text('Başlat'));
    await _wait(t, clock, const Duration(minutes: 90));
    // With the database gone the check-in fails before the sheet opens.
    final ctl = t.container().read(timerControllerProvider.notifier);
    expect(ctl.unattendedPhases(), hasLength(2));
    await t.runAsync(() => db.close());

    await tapVisible(t, find.text('Bitir'));
    expect(find.text('Oturum özeti'), findsNothing);
  });

  testWidgets('app resume reconciles the timer with Odak never opened', (
    t,
  ) async {
    final db = await openTestDb(t);
    final clock = demoClock();
    await pumpMeskApp(t, db, '/bugun', clock: clock);
    await t.runAsync(
      () => KvRepo(db).saveTimer(
        TimerMachine.start(
          mode: TimerMode.pomodoro,
          skillId: 'okuma',
          preset: TimerPreset.builtIns.first,
          now: clock.utc,
        ),
      ),
    );
    clock.advance(const Duration(minutes: 31));
    for (final s in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      t.binding.handleAppLifecycleStateChanged(s);
    }
    await t.pumpAndSettle();
    expect(find.byType(FocusScreen), findsNothing);
    final s = await _storedTimer(t, db);
    expect(s.status, TimerStatus.waiting);
    expect(s.completedWork, hasLength(1));
    expect(t.container().read(timerControllerProvider), s);
  });

  testWidgets('preset validation messages', (t) async {
    final db = await openTestDb(t);
    await pumpMeskApp(t, db, '/ayarlar/setler');
    await tapVisible(t, find.text('Yeni set'));
    await tapVisible(t, find.text('Kaydet'));
    expect(find.text('Sete bir ad ver.'), findsOneWidget);

    await t.enterText(find.byKey(const ValueKey('preset-name')), 'Kısa tur');
    await t.enterText(find.byKey(const ValueKey('preset-work')), '0');
    await tapVisible(t, find.text('Kaydet'));
    expect(
      find.text('Çalışma süresi 1 ile 180 dakika arasında olmalı'),
      findsOneWidget,
    );
    await t.enterText(find.byKey(const ValueKey('preset-work')), '15');
    await t.enterText(find.byKey(const ValueKey('preset-rounds')), '13');
    await tapVisible(t, find.text('Kaydet'));
    expect(
      find.text('Uzun mola öncesi tur sayısı 1 ile 12 arasında olmalı'),
      findsOneWidget,
    );

    await t.enterText(find.byKey(const ValueKey('preset-rounds')), '3');
    await tapVisible(t, find.text('Çalışmayı otomatik başlat'));
    await tapVisible(t, find.text('Kaydet'));
    expect(currentLocation(t), '/ayarlar/setler');
    final saved = (await t.runAsync(() => PresetsRepo(db).all()))!
        .where((p) => !p.builtIn)
        .single;
    expect(saved.name, 'Kısa tur');
    expect(saved.workMinutes, 15);
    expect(saved.roundsBeforeLong, 3);
    expect(saved.autoStartBreaks, isTrue);
    expect(saved.autoStartWork, isTrue);
    expect(find.text('Kısa tur'), findsOneWidget);
  });

  testWidgets('built-in presets are read-only', (t) async {
    final db = await openTestDb(t);
    await pumpMeskApp(t, db, '/ayarlar/setler');
    expect(
      find.text('Kendi setini ekle: süreleri ve molaları sen belirle.'),
      findsOneWidget,
    );
    await tapVisible(t, find.text('Klasik 25/5'));
    expect(currentLocation(t), '/ayarlar/setler/klasik');
    expect(find.text('Hazır set, değiştirilemez.'), findsOneWidget);
    expect(find.text('Kaydet'), findsNothing);
    expect(find.byTooltip('Seti sil'), findsNothing);
    final name = t.widget<TextField>(find.byKey(const ValueKey('preset-name')));
    expect(name.enabled, isFalse);
  });

  testWidgets('user preset edits and deletes', (t) async {
    const mine = TimerPreset(
      'benim',
      'Benim',
      30,
      5,
      20,
      3,
      true,
      false,
      false,
    );
    final db = await openTestDb(
      t,
      seed: (db) async {
        await seedDemo(db);
        await PresetsRepo(db).put(mine);
        final kv = KvRepo(db);
        await kv.saveSettings(
          (await kv.settings()).copyWith(
            lastPresetBySkill: {'okuma': 'benim', 'yazilim': 'derin'},
          ),
        );
      },
    );
    await pumpMeskApp(t, db, '/ayarlar/setler');
    await tapVisible(t, find.text('Benim'));
    await t.enterText(find.byKey(const ValueKey('preset-work')), '45');
    await tapVisible(t, find.text('Kaydet'));
    expect(
      (await t.runAsync(() => PresetsRepo(db).get('benim')))!.workMinutes,
      45,
    );

    await tapVisible(t, find.text('Benim'));
    await tapVisible(t, find.byTooltip('Seti sil'));
    await tapVisible(t, find.widgetWithText(TextButton, 'Sil'));
    expect(currentLocation(t), '/ayarlar/setler');
    expect(await t.runAsync(() => PresetsRepo(db).get('benim')), isNull);
    final settings = (await t.runAsync(() => KvRepo(db).settings()))!;
    expect(settings.lastPresetBySkill, {'yazilim': 'derin'});
  });

  testWidgets('focus running', (t) async {
    final db = await _dbWithTimer(t, _secondPomodoro);
    await pumpPhone(
      t,
      const FocusScreen(),
      overrides: appOverrides(db, demoClock()),
    );
    expect(find.text('17:00'), findsOneWidget);
    expect(find.text('2. pomodoro'), findsOneWidget);
    await expectGolden(t, 'focus_running');
  }, tags: 'golden');

  testWidgets('focus summary', (t) async {
    final db = await _dbWithTimer(t, _secondPomodoro);
    await pumpPhone(
      t,
      const FocusScreen(),
      overrides: appOverrides(db, demoClock()),
    );
    await t.tap(find.text('Bitir'));
    await t.pumpAndSettle();
    expect(find.text('33 dk'), findsOneWidget);
    await expectGolden(t, 'focus_summary');
  }, tags: 'golden');

  testWidgets('presets list', (t) async {
    final db = await openTestDb(t);
    await pumpPhone(
      t,
      const PresetsScreen(),
      overrides: appOverrides(db, demoClock()),
    );
    expect(find.text('Derin çalışma 50/10'), findsOneWidget);
  });

  group('question fields in the summary', () {
    final linked = ExamSettings(
      enabled: true,
      links: {ExamCourse.tarih: 'ingilizce', ExamCourse.edebiyat: 'satranc'},
    );
    final solved = find.byKey(const ValueKey('summary-solved'));
    final correct = find.byKey(const ValueKey('summary-correct'));

    Future<MeskDb> openSummary(
      WidgetTester t, {
      ExamSettings? settings,
      bool exam = true,
      LogPipeline Function(MeskDb db)? pipeline,
      List<Override> Function(MeskDb db)? overrides,
      Future<void> Function(MeskDb db)? beforeBitir,
    }) async {
      final db = await openTestDb(
        t,
        seed: (db) async {
          await seedDemo(db);
          if (exam) {
            await ExamMetaRepo(db).putSettings(settings ?? linked);
          }
        },
      );
      final clock = demoClock();
      await pumpMeskApp(
        t,
        db,
        '/odak',
        clock: clock,
        pipeline: pipeline?.call(db),
        overrides: overrides?.call(db) ?? const [],
      );
      await tapVisible(t, find.text('Serbest'));
      await tapVisible(t, find.text('Başlat'));
      await _wait(t, clock, const Duration(minutes: 90));
      if (beforeBitir != null) {
        await t.runAsync(() => beforeBitir(db));
        await t.pumpAndSettle();
      }
      await tapVisible(t, find.text('Bitir'));
      expect(find.text('Oturum özeti'), findsOneWidget);
      return db;
    }

    Future<void> pick(WidgetTester t, String name) async {
      await t.tap(find.byKey(const ValueKey('summary-skill')));
      await t.pumpAndSettle();
      await t.tap(find.text(name).last);
      await t.pumpAndSettle();
    }

    Future<List<QuestionLog>> logs(WidgetTester t, MeskDb db) async =>
        (await t.runAsync(() => QuestionLogsRepo(db).all()))!;

    testWidgets('fields show only for linked skill and follow the picker', (
      t,
    ) async {
      await openSummary(t);
      expect(find.text('TARİH'), findsOneWidget);
      expect(solved, findsOneWidget);
      expect(correct, findsOneWidget);
      expect(find.text('Çözülen soru'), findsOneWidget);
      expect(find.text('Doğru'), findsOneWidget);

      await pick(t, 'Satranç');
      expect(find.text('EDEBİYAT'), findsOneWidget);
      expect(find.text('TARİH'), findsNothing);

      await pick(t, 'Okuma');
      expect(solved, findsNothing);
      expect(correct, findsNothing);
      expect(find.text('EDEBİYAT'), findsNothing);

      // The values were kept while hidden.
      await t.enterText(find.byKey(const ValueKey('summary-note')), 'x');
      await pick(t, 'İngilizce');
      expect(solved, findsOneWidget);
    });

    testWidgets('typed values survive hiding the fields', (t) async {
      await openSummary(t);
      await tapVisible(t, solved);
      await t.enterText(solved, '12');
      await pick(t, 'Okuma');
      await pick(t, 'İngilizce');
      expect(t.widget<TextField>(solved).controller!.text, '12');
    });

    testWidgets('save writes question log with entry id and course at save '
        'time', (t) async {
      final db = await openSummary(t);
      await tapVisible(t, solved);
      await t.enterText(solved, '40');
      await t.enterText(correct, '30');
      await pick(t, 'Satranç');
      await tapVisible(t, find.text('Kaydet'));

      final entry = (await _newEntries(t, db, 'satranc')).single;
      final saved = await logs(t, db);
      expect(saved, hasLength(1));
      expect(saved.single.entryId, entry.id);
      expect(saved.single.course, ExamCourse.edebiyat);
      expect(saved.single.solved, 40);
      expect(saved.single.correct, 30);
      expect(saved.single.day, const LocalDay(2026, 11, 21));
      expect(find.text('Oturum özeti'), findsNothing);
    });

    testWidgets('correct is optional', (t) async {
      final db = await openSummary(t);
      await tapVisible(t, solved);
      await t.enterText(solved, '25');
      await tapVisible(t, find.text('Kaydet'));
      final saved = (await logs(t, db)).single;
      expect(saved.course, ExamCourse.tarih);
      expect(saved.solved, 25);
      expect(saved.correct, isNull);
    });

    testWidgets('empty fields write no log', (t) async {
      final db = await openSummary(t);
      await tapVisible(t, find.text('Kaydet'));
      expect(await logs(t, db), isEmpty);
      expect(await _newEntries(t, db, 'ingilizce'), hasLength(1));
    });

    testWidgets('unlinked skill at save writes no log', (t) async {
      final db = await openSummary(t);
      await tapVisible(t, solved);
      await t.enterText(solved, '40');
      await pick(t, 'Okuma');
      await tapVisible(t, find.text('Kaydet'));
      expect(await _newEntries(t, db, 'okuma'), hasLength(1));
      expect(await logs(t, db), isEmpty);
    });

    testWidgets('doğru over çözülen blocks save', (t) async {
      final db = await openSummary(t);
      await tapVisible(t, solved);
      await t.enterText(solved, '30');
      await t.enterText(correct, '31');
      await t.pump();
      expect(find.text('Doğru, çözülen sorudan fazla olamaz.'), findsOneWidget);
      await tapVisible(t, find.text('Kaydet'));
      expect(find.text('Oturum özeti'), findsOneWidget);
      expect(await _newEntries(t, db, 'ingilizce'), isEmpty);
      expect(await logs(t, db), isEmpty);
    });

    testWidgets('bad numbers block save with an inline error', (t) async {
      final db = await openSummary(t);
      await tapVisible(t, solved);
      for (final bad in ['abc', '-5', '0', '3,5']) {
        await t.enterText(solved, bad);
        await t.pump();
        await tapVisible(t, find.text('Kaydet'));
        expect(find.text('Oturum özeti'), findsOneWidget, reason: bad);
      }
      await t.enterText(solved, '10');
      await t.enterText(correct, 'x');
      await t.pump();
      expect(find.text('Geçerli bir sayı gir.'), findsOneWidget);
      await tapVisible(t, find.text('Kaydet'));
      expect(find.text('Oturum özeti'), findsOneWidget);
      expect(await _newEntries(t, db, 'ingilizce'), isEmpty);
      expect(await logs(t, db), isEmpty);
    });

    testWidgets('a hidden bad value does not block save', (t) async {
      final db = await openSummary(t);
      await tapVisible(t, solved);
      await t.enterText(solved, '30');
      await t.enterText(correct, '99');
      await pick(t, 'Okuma');
      await tapVisible(t, find.text('Kaydet'));
      expect(find.text('Oturum özeti'), findsNothing);
      expect(await logs(t, db), isEmpty);
    });

    testWidgets('exam off hides fields and card', (t) async {
      final db = await openSummary(
        t,
        settings: linked.copyWith(enabled: false),
      );
      expect(solved, findsNothing);
      expect(correct, findsNothing);
      await tapVisible(t, find.text('Kaydet'));
      expect(await logs(t, db), isEmpty);
    });

    testWidgets('no exam settings hide the fields', (t) async {
      await openSummary(t, exam: false);
      expect(solved, findsNothing);
    });

    testWidgets('a sheet closed while saving still writes the log', (t) async {
      late _GatedPipeline gated;
      final db = await openSummary(
        t,
        pipeline: (db) => gated = _GatedPipeline(db, demoClock()),
      );
      await tapVisible(t, solved);
      await t.enterText(solved, '40');
      await t.enterText(correct, '30');
      await tapVisible(t, find.text('Kaydet'));
      expect(find.text('Oturum özeti'), findsOneWidget);

      // Back and a tap outside do nothing while it saves.
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await t.tapAt(const Offset(195, 20));
      await t.pumpAndSettle();
      expect(find.text('Oturum özeti'), findsOneWidget);

      // A drag down still closes it.
      Navigator.of(t.element(find.text('Oturum özeti'))).pop();
      await t.pumpAndSettle();
      expect(find.text('Oturum özeti'), findsNothing);

      gated.gate.complete();
      await settleUntil(t, () => false, timeout: const Duration(seconds: 1));
      final saved = await logs(t, db);
      expect(saved, hasLength(1));
      expect(saved.single.solved, 40);
      expect(saved.single.correct, 30);
      expect(saved.single.course, ExamCourse.tarih);
      expect(await _newEntries(t, db, 'ingilizce'), hasLength(1));
    });

    testWidgets('a failed question write says so and keeps the session', (
      t,
    ) async {
      final db = await openSummary(
        t,
        overrides: (db) => [
          questionLogsRepoProvider.overrideWithValue(_FailingLogs(db)),
        ],
      );
      await tapVisible(t, solved);
      await t.enterText(solved, '40');
      await tapVisible(t, find.text('Kaydet'));
      await settleUntil(
        t,
        () => find
            .text('Oturum kaydedildi, soru sayısı kaydedilemedi.')
            .evaluate()
            .isNotEmpty,
      );
      expect(
        find.text('Oturum kaydedildi, soru sayısı kaydedilemedi.'),
        findsOneWidget,
      );
      expect(find.text('Oturum özeti'), findsNothing);
      expect(await _newEntries(t, db, 'ingilizce'), hasLength(1));
      expect(await logs(t, db), isEmpty);
    });

    testWidgets('an archived linked skill shows no question fields', (t) async {
      final db = await openSummary(
        t,
        beforeBitir: (db) async {
          final skill = (await SkillsRepo(db).get('ingilizce'))!;
          await SkillsRepo(db)
              .put(skill.copyWith(archivedAt: DateTime.utc(2026, 11, 21)));
        },
      );
      expect(find.text('TARİH'), findsNothing);
      expect(solved, findsNothing);
      await tapVisible(t, find.text('Kaydet'));
      expect(await _newEntries(t, db, 'ingilizce'), hasLength(1));
      expect(await logs(t, db), isEmpty);
    });

    testWidgets('solved says next and moves to doğru', (t) async {
      await openSummary(t);
      await tapVisible(t, solved);
      expect(t.widget<TextField>(solved).textInputAction, TextInputAction.next);
      expect(
        t.widget<TextField>(correct).textInputAction,
        TextInputAction.done,
      );
      await t.testTextInput.receiveAction(TextInputAction.next);
      await t.pump();
      expect(t.widget<TextField>(correct).focusNode!.hasFocus, isTrue);
    });
  });
}

/// Holds every entry save until [gate] completes.
class _GatedPipeline extends LogPipeline {
  _GatedPipeline(super.db, super.clock);

  final Completer<void> gate = Completer<void>();

  @override
  Future<PipelineResult> saveEntry(TimeEntry e) async {
    await gate.future;
    return super.saveEntry(e);
  }
}

/// Question logs that cannot be written.
class _FailingLogs extends QuestionLogsRepo {
  _FailingLogs(super.db);

  @override
  Future<void> put(QuestionLog value, {DatabaseClient? txn}) =>
      throw StateError('disk full');
}
