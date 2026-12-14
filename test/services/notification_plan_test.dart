import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mesk/domain/day.dart';
import 'package:mesk/domain/habits.dart';
import 'package:mesk/domain/models.dart';
import 'package:mesk/domain/timer_machine.dart';
import 'package:mesk/services/local_notifications.dart';
import 'package:mesk/services/notifications.dart';

const today = LocalDay(2026, 11, 23); // Monday

Habit habit(
  String name,
  HabitSchedule schedule, {
  int? reminder = 8 * 60 + 30,
}) => Habit(
  id: name,
  name: name,
  kind: HabitKind.simple,
  schedule: schedule,
  reminderMinuteOfDay: reminder,
  createdAt: DateTime.utc(2026, 10, 1, 9),
);

HabitDayData data([Map<String, Set<LocalDay>> checks = const {}]) =>
    HabitDayData(trackedSecondsBySkillDay: const {}, checksByHabit: checks);

class ThrowingPlugin implements NotificationsPlugin {
  final List<String> calls = [];

  Never _boom(String name) {
    calls.add(name);
    throw StateError('permission denied: $name');
  }

  @override
  Future<bool> requestPermission() async => _boom('requestPermission');

  @override
  Future<bool> canScheduleExact() async => _boom('canScheduleExact');

  @override
  Future<bool> areNotificationsEnabled() async =>
      _boom('areNotificationsEnabled');

  @override
  Future<void> openExactAlarmSettings() async =>
      _boom('openExactAlarmSettings');

  @override
  Future<bool> isTimerChannelMuted({
    required bool sound,
    required bool vibration,
  }) async => _boom('isTimerChannelMuted');

  @override
  Future<void> openNotificationSettings() async =>
      _boom('openNotificationSettings');

  @override
  Future<void> schedule(
    PlannedNotification n, {
    required NotificationChannel channel,
    required bool exact,
    required bool sound,
    required bool vibration,
  }) async => _boom('schedule');

  @override
  Future<void> showOngoing({
    required String title,
    required String body,
    required DateTime phaseStartedAt,
    DateTime? phaseEndsAt,
  }) async => _boom('showOngoing');

  @override
  Future<void> cancel(int id) async => _boom('cancel');

  @override
  Future<List<int>> pendingIds() async => _boom('pendingIds');
}

class RecordingPlugin implements NotificationsPlugin {
  bool exactAllowed = true;
  bool enabled = true;
  bool channelMuted = false;

  /// Exact scheduling throws; inexact works.
  bool failExact = false;

  /// Every schedule call throws.
  bool failAll = false;
  int exactSettingsOpened = 0;
  int notificationSettingsOpened = 0;
  List<int> pending = [];
  final List<PlannedNotification> scheduled = [];
  final List<bool> exactFlags = [];
  final List<NotificationChannel> channels = [];
  final List<(bool sound, bool vibration)> alerts = [];
  final List<int> cancelled = [];
  int ongoing = 0;

  @override
  Future<bool> requestPermission() async => true;

  @override
  Future<bool> canScheduleExact() async => exactAllowed;

  @override
  Future<bool> areNotificationsEnabled() async => enabled;

  @override
  Future<void> openExactAlarmSettings() async => exactSettingsOpened++;

  /// The sound and vibration each channel check asked about.
  final List<(bool sound, bool vibration)> channelChecks = [];

  @override
  Future<bool> isTimerChannelMuted({
    required bool sound,
    required bool vibration,
  }) async {
    channelChecks.add((sound, vibration));
    return channelMuted;
  }

  @override
  Future<void> openNotificationSettings() async => notificationSettingsOpened++;

  @override
  Future<void> schedule(
    PlannedNotification n, {
    required NotificationChannel channel,
    required bool exact,
    required bool sound,
    required bool vibration,
  }) async {
    if (failAll || (failExact && exact)) throw StateError('schedule failed');
    scheduled.add(n);
    exactFlags.add(exact);
    channels.add(channel);
    alerts.add((sound, vibration));
  }

  @override
  Future<void> showOngoing({
    required String title,
    required String body,
    required DateTime phaseStartedAt,
    DateTime? phaseEndsAt,
  }) async => ongoing++;

  @override
  Future<void> cancel(int id) async => cancelled.add(id);

  @override
  Future<List<int>> pendingIds() async => pending;
}

/// Behaves like the OS: scheduled notifications stay pending until
/// [deliverDue] shows them; cancelling a shown one dismisses it.
class AlarmPlugin extends RecordingPlugin {
  final Map<int, PlannedNotification> alarms = {};
  final Map<int, PlannedNotification> shown = {};
  final List<int> dismissed = [];

  @override
  Future<void> schedule(
    PlannedNotification n, {
    required NotificationChannel channel,
    required bool exact,
    required bool sound,
    required bool vibration,
  }) async {
    await super.schedule(
      n,
      channel: channel,
      exact: exact,
      sound: sound,
      vibration: vibration,
    );
    alarms[n.id] = n;
  }

  @override
  Future<void> cancel(int id) async {
    await super.cancel(id);
    alarms.remove(id);
    if (shown.remove(id) != null) dismissed.add(id);
  }

  @override
  Future<List<int>> pendingIds() async => alarms.keys.toList();

  /// Shows every alarm due at [now].
  void deliverDue(DateTime now) {
    for (final id in [...alarms.keys]) {
      if (!alarms[id]!.atUtc.isAfter(now)) shown[id] = alarms.remove(id)!;
    }
  }
}

void main() {
  // Swallowed plugin errors are logged with debugPrint; keep the output clean.
  final originalDebugPrint = debugPrint;
  setUpAll(() => debugPrint = (String? message, {int? wrapWidth}) {});
  tearDownAll(() => debugPrint = originalDebugPrint);
  habitBudgetTests();
  notificationHealthTests();
  timerReplanTests();
  scheduleModeTests();
  test('timer plan copy and ids', () {
    final t0 = DateTime.utc(2026, 11, 23, 10);
    final plan = planTimerNotifications([
      PhaseBoundary(
        at: t0.add(const Duration(minutes: 25)),
        kind: BoundaryKind.phaseEnd,
        ending: TimerPhase.work,
        next: TimerPhase.shortBreak,
      ),
      PhaseBoundary(
        at: t0.add(const Duration(minutes: 30)),
        kind: BoundaryKind.phaseEnd,
        ending: TimerPhase.shortBreak,
        next: TimerPhase.work,
      ),
    ], 'İngilizce');
    expect(plan.map((n) => n.id), [1000, 1001]);
    expect(plan[0].title, 'Pomodoro bitti');
    expect(plan[0].body, 'Mola zamanı.');
    expect(plan[0].atUtc, t0.add(const Duration(minutes: 25)));
    expect(plan[1].title, 'Mola bitti');
    expect(plan[1].body, 'Odaklanma zamanı.');
  });

  test('free warning planned at +4h', () {
    final t0 = DateTime.utc(2026, 11, 23, 10);
    final at = t0.add(const Duration(hours: 4));
    final plan = planTimerNotifications([
      PhaseBoundary(at: at, kind: BoundaryKind.freeModeWarning),
    ], 'Gitar');
    expect(plan, hasLength(1));
    expect(plan.single.id, 1200);
    expect(plan.single.atUtc, at);
    expect(plan.single.title, 'Zamanlayıcı hâlâ çalışıyor');
    expect(
      plan.single.body,
      'Gitar için 4 saattir sayıyor. Bitirmek için dokun.',
    );
  });

  test('habit plan skips unscheduled and done days', () {
    // Monday-only habit: the week from Monday has one scheduled day.
    final weekly = habit('Yürüyüş', const WeekdaysSchedule({1}));
    final plan = planHabitReminders([weekly], today, data());
    expect(plan, hasLength(1));
    expect(plan.single.title, 'Yürüyüş');
    expect(plan.single.body, 'Bugünkü alışkanlığın seni bekliyor.');
    expect(plan.single.atUtc, DateTime(2026, 11, 23, 8, 30).toUtc());

    // Daily habit already done today: today is skipped, six days remain.
    final daily = habit('Su', const DailySchedule());
    final done = planHabitReminders(
      [daily],
      today,
      data({
        'Su': {today},
      }),
    );
    expect(done, hasLength(6));
    expect(done.first.atUtc, DateTime(2026, 11, 24, 8, 30).toUtc());
    expect(done.map((n) => n.id).toSet(), hasLength(6));

    // No reminder time, or archived: nothing.
    expect(
      planHabitReminders(
        [habit('x', const DailySchedule(), reminder: null)],
        today,
        data(),
      ),
      isEmpty,
    );
  });

  test('a weekly habit at its target is not reminded for the rest of the week', () {
    final weekly = habit('Spor', const TimesPerWeekSchedule(2));
    // No check yet: every day of the window.
    expect(planHabitReminders([weekly], today, data()), hasLength(7));

    // One of two done on Monday: Tuesday to Sunday still remind.
    final one = planHabitReminders(
      [weekly],
      today,
      data({
        'Spor': {today},
      }),
    );
    expect(one, hasLength(6));

    // Monday and Tuesday done: the target is met, so Wednesday to Sunday stay
    // quiet. From Tuesday the window ends on next Monday, which reminds again.
    final met = planHabitReminders(
      [weekly],
      today.addDays(1),
      data({
        'Spor': {today, today.addDays(1)},
      }),
    );
    expect(met.map((n) => n.atUtc), [DateTime(2026, 11, 30, 8, 30).toUtc()]);
  });

  test('service methods never throw when permission denied', () async {
    final service = LocalNotificationService(ThrowingPlugin());
    expect(await service.requestPermission(), isFalse);
    await service.scheduleTimer(
      [
        PhaseBoundary(
          at: DateTime.now().toUtc().add(const Duration(minutes: 5)),
          kind: BoundaryKind.phaseEnd,
          ending: TimerPhase.work,
          next: TimerPhase.shortBreak,
        ),
      ],
      skillName: 'X',
      sound: true,
      vibration: true,
    );
    await service.showOngoingTimer(
      skillName: 'X',
      phaseStartedAt: DateTime.now(),
    );
    await service.cancelTimer();
    await service.scheduleHabitReminders(
      [habit('Su', const DailySchedule())],
      today,
      data(),
    );
  });

  test('habit reminders follow the sound and vibration settings', () async {
    final plugin = RecordingPlugin();
    final service = LocalNotificationService(
      plugin,
      now: () => DateTime.utc(2026, 11, 1),
    );
    final habits = [habit('Su', const DailySchedule())];
    await service.scheduleHabitReminders(
      habits,
      today,
      data(),
      sound: false,
      vibration: true,
    );
    expect(plugin.channels.toSet(), {NotificationChannel.habits});
    expect(plugin.alerts.toSet(), {(false, true)});

    plugin.alerts.clear();
    await service.scheduleHabitReminders(habits, today, data());
    expect(plugin.alerts.toSet(), {(true, true)});
  });

  group('review reminders', () {
    PlannedNotification at(int id, DateTime local) => PlannedNotification(
      id: id,
      atUtc: local.toUtc(),
      title: 'Tekrar',
      body: 'Bugün 1 tekrar var.',
    );

    test(
      'the service cancels its id range and schedules what is ahead',
      () async {
        final plugin = RecordingPlugin()
          ..pending = [1399, 1400, 1405, 1413, 1414, 2000, 2001, 1100];
        final service = LocalNotificationService(
          plugin,
          now: () => DateTime(2026, 11, 23, 12).toUtc(),
        );
        await service.scheduleReviewReminders(
          [
            at(1400, DateTime(2026, 11, 23, 8)), // Past: skipped.
            at(1401, DateTime(2026, 11, 24, 20)),
            at(1402, DateTime(2026, 11, 25, 20)),
          ],
          sound: false,
          vibration: true,
        );
        expect(plugin.cancelled, [for (var id = 1400; id <= 1413; id++) id]);
        expect(plugin.scheduled.map((n) => n.id), [1401, 1402]);
        expect(plugin.channels.toSet(), {NotificationChannel.reviews});
        expect(plugin.alerts.toSet(), {(false, true)});
      },
    );

    test('an empty plan only cancels', () async {
      final plugin = RecordingPlugin()..pending = [1400, 1401, 2000];
      await LocalNotificationService(plugin).scheduleReviewReminders(const []);
      // Every review id, pending or not: a posted one is cleared too.
      expect(plugin.cancelled, [for (var id = 1400; id <= 1413; id++) id]);
      expect(plugin.scheduled, isEmpty);
    });

    test('habit reminders leave the review ids alone', () async {
      final plugin = RecordingPlugin()..pending = [1400, 1413, 2000];
      await LocalNotificationService(
        plugin,
        now: () => DateTime.utc(2026, 11, 1),
      ).scheduleHabitReminders(
        [habit('Su', const DailySchedule())],
        today,
        data(),
      );
      expect(plugin.cancelled, [2000]);
    });

    test('payloads: reviews open the notebook, anything else Odak', () {
      expect(routeForPayload(reviewsRoute), '/sinav/yanlislar');
      expect(routeForPayload(focusRoute), '/odak');
      expect(routeForPayload(null), '/odak');
      expect(routeForPayload('/bilinmeyen'), '/odak');
    });
  });

  test('uses inexact scheduling when exact alarms are not permitted', () async {
    final plugin = RecordingPlugin()..exactAllowed = false;
    final service = LocalNotificationService(plugin);
    await service.scheduleTimer(
      [
        PhaseBoundary(
          at: DateTime.now().toUtc().add(const Duration(minutes: 5)),
          kind: BoundaryKind.phaseEnd,
          ending: TimerPhase.work,
          next: TimerPhase.shortBreak,
        ),
      ],
      skillName: 'X',
      sound: true,
      vibration: false,
    );
    expect(plugin.scheduled.single.id, 1000);
    expect(plugin.exactFlags, [false]);
    expect(plugin.channels, [NotificationChannel.timer]);
  });

  test(
    'scheduleTimer clears stale timer ids and skips past boundaries',
    () async {
      final plugin = RecordingPlugin()..pending = [1000, 1001, 1100, 2003];
      final service = LocalNotificationService(plugin);
      await service.scheduleTimer(
        [
          PhaseBoundary(
            at: DateTime.now().toUtc().subtract(const Duration(minutes: 1)),
            kind: BoundaryKind.phaseEnd,
            ending: TimerPhase.work,
            next: TimerPhase.shortBreak,
          ),
        ],
        skillName: 'X',
        sound: true,
        vibration: true,
      );
      expect(plugin.cancelled, [1000, 1001]);
      expect(plugin.scheduled, isEmpty);
    },
  );

  test(
    'cancelTimer removes timer ids and the ongoing one, not habits',
    () async {
      final plugin = RecordingPlugin()..pending = [1000, 1200, 2003];
      await LocalNotificationService(plugin).cancelTimer();
      expect(plugin.cancelled, [1000, 1200, 1100]);
    },
  );
}

void habitBudgetTests() {
  group('habit reminder budget', () {
    test('up to seven habits keep the full seven days', () {
      for (var n = 0; n <= 7; n++) {
        expect(habitReminderDays(n), 7);
      }
    });

    test('more habits shrink the window so habits x days <= 56', () {
      expect(habitReminderDays(8), 7);
      expect(habitReminderDays(9), 6);
      expect(habitReminderDays(14), 4);
      expect(habitReminderDays(56), 1);
      expect(habitReminderDays(80), 1);
      for (var n = 1; n <= 56; n++) {
        expect(n * habitReminderDays(n), lessThanOrEqualTo(56));
      }
    });
  });
}

void notificationHealthTests() {
  group('notification health', () {
    final now = DateTime.utc(2026, 12, 4, 10);

    test('status reports permission and exact-alarm state', () async {
      final plugin = RecordingPlugin();
      final service = LocalNotificationService(plugin, now: () => now);
      var s = await service.status();
      expect(s.available, isTrue);
      expect(s.notificationsEnabled, isTrue);
      expect(s.exactAlarmsAllowed, isTrue);
      expect(s.needsFix, isFalse);

      plugin.exactAllowed = false;
      s = await service.status();
      expect(s.exactAlarmsAllowed, isFalse);
      expect(s.needsFix, isTrue);

      plugin
        ..exactAllowed = true
        ..enabled = false;
      s = await service.status();
      expect(s.notificationsEnabled, isFalse);
      expect(s.needsFix, isTrue);
    });

    test('plugin failures never throw and read as not allowed', () async {
      final service = LocalNotificationService(
        ThrowingPlugin(),
        now: () => now,
      );
      final s = await service.status();
      expect(s.notificationsEnabled, isFalse);
      expect(s.exactAlarmsAllowed, isFalse);
      await service.openExactAlarmSettings();
      expect(await service.scheduleTest(sound: true, vibration: true), isFalse);
    });

    test('noop service is unavailable and never needs a fix', () async {
      const service = NoopNotificationService();
      final s = await service.status();
      expect(s.available, isFalse);
      expect(s.needsFix, isFalse);
      expect(await service.scheduleTest(sound: true, vibration: true), isFalse);
    });

    test('opens the exact-alarm settings through the plugin', () async {
      final plugin = RecordingPlugin();
      await LocalNotificationService(plugin).openExactAlarmSettings();
      expect(plugin.exactSettingsOpened, 1);
    });

    test('test notification fires in 10 s on the timer channel', () async {
      final plugin = RecordingPlugin()..exactAllowed = false;
      final service = LocalNotificationService(plugin, now: () => now);
      expect(await service.scheduleTest(sound: false, vibration: true), isTrue);
      expect(plugin.scheduled.single.id, testNotificationId);
      expect(testNotificationId, 1300);
      expect(
        plugin.scheduled.single.atUtc,
        now.add(const Duration(seconds: 10)),
      );
      expect(plugin.channels.single, NotificationChannel.timer);
      expect(plugin.exactFlags.single, isFalse);
      expect(plugin.alerts.single, (false, true));
    });

    test('status checks the timer channel of the current settings', () async {
      final plugin = RecordingPlugin();
      await LocalNotificationService(plugin)
          .status(sound: false, vibration: true);
      expect(plugin.channelChecks, [(false, true)]);
    });

    test('a muted timer channel counts as notifications off', () async {
      final plugin = RecordingPlugin()..channelMuted = true;
      final s = await LocalNotificationService(plugin).status();
      expect(s.notificationsEnabled, isFalse);
      expect(s.needsFix, isTrue);
    });

    test('opens the app notification settings through the plugin', () async {
      final plugin = RecordingPlugin();
      await LocalNotificationService(plugin).openNotificationSettings();
      expect(plugin.notificationSettingsOpened, 1);
    });

    test('exact failure retries inexact; nothing is reported failed', () async {
      final plugin = RecordingPlugin()..failExact = true;
      final service = LocalNotificationService(plugin, now: () => now);
      await service.scheduleTimer(
        [
          PhaseBoundary(
            at: now.add(const Duration(minutes: 25)),
            kind: BoundaryKind.phaseEnd,
            ending: TimerPhase.work,
            next: TimerPhase.shortBreak,
          ),
        ],
        skillName: 'Gitar',
        sound: true,
        vibration: true,
      );
      expect(plugin.scheduled, hasLength(1));
      expect(plugin.exactFlags.single, isFalse);
      expect((await service.status()).schedulingFailed, isFalse);
    });

    test('a failed schedule is reported until the next success', () async {
      final plugin = RecordingPlugin()..failAll = true;
      final service = LocalNotificationService(plugin, now: () => now);
      final boundaries = [
        PhaseBoundary(
          at: now.add(const Duration(minutes: 25)),
          kind: BoundaryKind.phaseEnd,
          ending: TimerPhase.work,
          next: TimerPhase.shortBreak,
        ),
      ];
      await service.scheduleTimer(
        boundaries,
        skillName: 'Gitar',
        sound: true,
        vibration: true,
      );
      var s = await service.status();
      expect(s.schedulingFailed, isTrue);
      expect(s.needsFix, isTrue);

      plugin.failAll = false;
      await service.scheduleTimer(
        boundaries,
        skillName: 'Gitar',
        sound: true,
        vibration: true,
      );
      s = await service.status();
      expect(s.schedulingFailed, isFalse);
    });

    test('habit reminders retry inexact and report failure', () async {
      final plugin = RecordingPlugin()..failExact = true;
      final service = LocalNotificationService(
        plugin,
        now: () => DateTime.utc(2026, 11, 23, 5),
      );
      final h = habit('Su', const DailySchedule());
      await service.scheduleHabitReminders([h], today, data());
      expect(plugin.scheduled, isNotEmpty);
      expect(plugin.exactFlags, everyElement(isFalse));
      expect((await service.status()).schedulingFailed, isFalse);

      plugin.failAll = true;
      await service.scheduleHabitReminders([h], today, data());
      final s = await service.status();
      expect(s.habitRemindersFailed, isTrue);
      // A habit reminder says nothing about the running timer.
      expect(s.schedulingFailed, isFalse);
      expect(s.needsFix, isFalse);
    });

    test('test notification fails when notifications are off', () async {
      final plugin = RecordingPlugin()..enabled = false;
      final service = LocalNotificationService(plugin, now: () => now);
      expect(await service.scheduleTest(sound: true, vibration: true), isFalse);
      expect(plugin.scheduled, isEmpty);
    });

    test('test notification retries inexact and reports failure', () async {
      final plugin = RecordingPlugin()..failExact = true;
      final service = LocalNotificationService(plugin, now: () => now);
      expect(await service.scheduleTest(sound: true, vibration: true), isTrue);
      expect(plugin.exactFlags.single, isFalse);
      plugin.failAll = true;
      expect(await service.scheduleTest(sound: true, vibration: true), isFalse);
      expect((await service.status()).schedulingFailed, isTrue);
    });
  });
}

PhaseBoundary _end(DateTime at, TimerPhase ending) => PhaseBoundary(
  at: at,
  kind: BoundaryKind.phaseEnd,
  ending: ending,
  next: ending == TimerPhase.work ? TimerPhase.shortBreak : TimerPhase.work,
);

void timerReplanTests() {
  group('re-planning the timer around a phase end', () {
    final t0 = DateTime.utc(2026, 12, 4, 10);
    final workEnd = t0.add(const Duration(minutes: 25));

    Future<void> plan(
      LocalNotificationService service,
      List<PhaseBoundary> boundaries,
    ) => service.scheduleTimer(
      boundaries,
      skillName: 'Gitar',
      sound: true,
      vibration: true,
    );

    test('a due notification the OS has not shown yet is kept', () async {
      final plugin = AlarmPlugin();
      var now = t0;
      final service = LocalNotificationService(plugin, now: () => now);
      await plan(service, [
        _end(workEnd, TimerPhase.work),
        _end(workEnd.add(const Duration(minutes: 5)), TimerPhase.shortBreak),
      ]);
      expect(plugin.alarms.keys, [1000, 1001]);

      // The Odak ticker sees the phase end 300 ms late and re-plans from now
      // (the watched break is measured from now) before the OS delivers.
      now = workEnd.add(const Duration(milliseconds: 300));
      await plan(service, [
        _end(now.add(const Duration(minutes: 5)), TimerPhase.shortBreak),
        _end(now.add(const Duration(minutes: 30)), TimerPhase.work),
      ]);
      expect(plugin.cancelled, isNot(contains(1000)));
      expect(plugin.alarms[1000]?.atUtc, workEnd);
      // The new plan never takes the id of the due notification.
      final replanned = plugin.scheduled.skip(2).map((n) => n.id).toList();
      expect(replanned, hasLength(2));
      expect(replanned, isNot(contains(1000)));

      plugin.deliverDue(now);
      expect(plugin.shown[1000]?.title, 'Pomodoro bitti');
      expect(plugin.dismissed, isEmpty);
    });

    test('a just-shown notification is neither dismissed nor reused', () async {
      final plugin = AlarmPlugin();
      var now = t0;
      final service = LocalNotificationService(plugin, now: () => now);
      await plan(service, [
        _end(workEnd, TimerPhase.work),
        _end(workEnd.add(const Duration(minutes: 5)), TimerPhase.shortBreak),
      ]);
      now = workEnd.add(const Duration(milliseconds: 100));
      plugin.deliverDue(now);
      now = now.add(const Duration(milliseconds: 600));
      await plan(service, [
        _end(now.add(const Duration(minutes: 5)), TimerPhase.shortBreak),
      ]);
      expect(plugin.dismissed, isEmpty);
      expect(plugin.shown.keys, [1000]);
      expect(plugin.alarms.keys, isNot(contains(1000)));
      expect(plugin.alarms, hasLength(1));
    });

    test('a phase end that waits for the user keeps its chime', () async {
      final plugin = AlarmPlugin();
      var now = t0;
      final service = LocalNotificationService(plugin, now: () => now);
      await plan(service, [_end(workEnd, TimerPhase.work)]);
      now = workEnd.add(const Duration(milliseconds: 200));
      // No auto-start: the controller cancels the timer notifications.
      await service.cancelTimer();
      expect(plugin.alarms.keys, [1000]);
      expect(plugin.cancelled, [1100]);
    });

    test('a stopped timer still cancels what is not due yet', () async {
      final plugin = AlarmPlugin();
      var now = t0;
      final service = LocalNotificationService(plugin, now: () => now);
      await plan(service, [_end(workEnd, TimerPhase.work)]);
      now = workEnd.subtract(const Duration(minutes: 1));
      await service.cancelTimer();
      expect(plugin.alarms, isEmpty);
    });

    test('ids of long-delivered notifications are free again', () async {
      final plugin = AlarmPlugin();
      var now = t0;
      final service = LocalNotificationService(plugin, now: () => now);
      await plan(service, [_end(workEnd, TimerPhase.work)]);
      now = workEnd.add(const Duration(minutes: 5));
      plugin.deliverDue(now);
      await plan(service, [
        _end(now.add(const Duration(minutes: 25)), TimerPhase.work),
      ]);
      expect(plugin.alarms.keys, [1000]);
    });
  });
}

void scheduleModeTests() {
  test('timer notifications use alarm-clock alarms, habits stay exact', () {
    expect(
      androidScheduleMode(NotificationChannel.timer, exact: true),
      AndroidScheduleMode.alarmClock,
    );
    expect(
      androidScheduleMode(NotificationChannel.timer, exact: false),
      AndroidScheduleMode.inexactAllowWhileIdle,
    );
    expect(
      androidScheduleMode(NotificationChannel.habits, exact: true),
      AndroidScheduleMode.exactAllowWhileIdle,
    );
    expect(
      androidScheduleMode(NotificationChannel.habits, exact: false),
      AndroidScheduleMode.inexactAllowWhileIdle,
    );
  });

  group('timer channel check', () {
    AndroidNotificationChannel channel(String id, Importance importance) =>
        AndroidNotificationChannel(id, id, importance: importance);

    test('only the channel of the current settings counts', () {
      final channels = [
        channel('timer_mn', Importance.none),
        channel('timer_sv', Importance.high),
      ];
      expect(timerChannelMuted(channels, sound: true, vibration: true), false);
      expect(timerChannelMuted(channels, sound: false, vibration: false), true);
    });

    test('a timer channel lowered below default is reported', () {
      for (final low in [Importance.min, Importance.low]) {
        expect(
          timerChannelMuted(
            [channel('timer_sv', low)],
            sound: true,
            vibration: true,
          ),
          isTrue,
        );
      }
      expect(
        timerChannelMuted(
          [channel('timer_sv', Importance.defaultImportance)],
          sound: true,
          vibration: true,
        ),
        isFalse,
      );
    });

    test('a channel not created yet is fine', () {
      expect(timerChannelMuted(const [], sound: true, vibration: true), false);
    });
  });
}
