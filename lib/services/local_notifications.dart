import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../domain/day.dart';
import '../domain/habits.dart';
import '../domain/models.dart';
import '../domain/timer_machine.dart';
import '../ui/theme.dart' show MeskColors;
import 'notifications.dart';

/// Route the Odak screen lives at; tapping any timer notification opens it.
const focusRoute = '/odak';

/// Route a review reminder opens: the yanlış defteri list.
const reviewsRoute = '/sinav/yanlislar';

/// Route a notification payload leads to; no or an unknown payload is the
/// timer's Odak screen, as before payloads existed.
String routeForPayload(String? payload) =>
    payload == reviewsRoute ? reviewsRoute : focusRoute;

/// Id ranges: 1000-1099 timer phases, 1100 ongoing, 1200 free-mode warning,
/// 1300 test notification, 1400-1413 review reminders, 2000+ habit reminders.
const timerPhaseIdBase = 1000;
const timerPhaseIdCount = 100;
const ongoingTimerId = 1100;
const freeWarningId = 1200;
const testNotificationId = 1300;
const testNotificationDelay = Duration(seconds: 10);
const habitReminderIdBase = 2000;

/// One review reminder per day for the next [reviewReminderDays] days, with
/// ids [reviewReminderIdBase] + day offset.
const reviewReminderIdBase = 1400;
const reviewReminderDays = 14;

/// The accent of the app, used to tint the status-bar icon.
const _notificationColor = MeskColors.accent;

/// A notification the service wants the OS to deliver at [atUtc].
class PlannedNotification {
  const PlannedNotification({
    required this.id,
    required this.atUtc,
    required this.title,
    required this.body,
  });

  final int id;
  final DateTime atUtc;
  final String title;
  final String body;

  @override
  String toString() => 'PlannedNotification($id, $atUtc, $title, $body)';
}

/// Maps phase boundaries to notifications with the §5.7 copy. Phase ends
/// take the ids from [timerPhaseIdBase] up, skipping [reservedIds].
List<PlannedNotification> planTimerNotifications(
  List<PhaseBoundary> boundaries,
  String skillName, {
  Set<int> reservedIds = const {},
}) {
  final out = <PlannedNotification>[];
  var nextId = timerPhaseIdBase;
  const end = timerPhaseIdBase + timerPhaseIdCount;
  for (final b in boundaries) {
    if (b.kind == BoundaryKind.freeModeWarning) {
      out.add(
        PlannedNotification(
          id: freeWarningId,
          atUtc: b.at.toUtc(),
          title: 'Zamanlayıcı hâlâ çalışıyor',
          body: '$skillName için 4 saattir sayıyor. Bitirmek için dokun.',
        ),
      );
      continue;
    }
    while (nextId < end && reservedIds.contains(nextId)) {
      nextId++;
    }
    if (nextId >= end) continue;
    final workEnded = b.ending == TimerPhase.work;
    out.add(
      PlannedNotification(
        id: nextId++,
        atUtc: b.at.toUtc(),
        title: workEnded ? 'Pomodoro bitti' : 'Mola bitti',
        body: workEnded ? 'Mola zamanı.' : 'Odaklanma zamanı.',
      ),
    );
  }
  return out;
}

/// A timer notification due within this span (or due already) may be
/// on its way to the screen: re-planning neither cancels it nor reuses its
/// id, so a phase end the user is watching still chimes.
const timerDueGuard = Duration(seconds: 5);

/// How long after its time a timer notification counts as just shown.
const timerShownGuard = Duration(minutes: 1);

/// iOS keeps at most 64 pending local notifications. Habit reminders get 56
/// of them (the rest is left for the timer's few notifications).
const habitReminderBudget = 56;

/// How many days ahead habit reminders are planned for [habitCount] habits
/// with a reminder: the full week up to 8 habits, then fewer so that
/// habits x days stays within [habitReminderBudget] (never below one day).
int habitReminderDays(int habitCount) {
  if (habitCount <= 0) return 7;
  final days = habitReminderBudget ~/ habitCount;
  return days.clamp(1, 7);
}

/// One reminder per scheduled, not-yet-done day for the next [days] days
/// starting today. Reminder times are wall-clock times on the device.
List<PlannedNotification> planHabitReminders(
  List<Habit> habits,
  LocalDay today,
  HabitDayData data, {
  int days = 7,
}) {
  final out = <PlannedNotification>[];
  var habitIndex = 0;
  for (final h in habits) {
    final minute = h.reminderMinuteOfDay;
    if (h.archivedAt != null || minute == null) continue;
    final slot = habitIndex++;
    for (var i = 0; i < days; i++) {
      final day = today.addDays(i);
      if (!isScheduledOn(h, day)) continue;
      if (i == 0 && isCompletedOn(h, day, data)) continue;
      // A weekly target that is met needs no more nudges that week.
      final schedule = h.schedule;
      if (schedule is TimesPerWeekSchedule &&
          weekCompletions(h, day, data) >= schedule.times) {
        continue;
      }
      out.add(
        PlannedNotification(
          id: habitReminderIdBase + slot * 10 + i,
          atUtc: DateTime(
            day.year,
            day.month,
            day.day,
            minute ~/ 60,
            minute % 60,
          ).toUtc(),
          title: h.name,
          body: 'Bugünkü alışkanlığın seni bekliyor.',
        ),
      );
    }
  }
  return out;
}

/// Android channels (iOS ignores them).
enum NotificationChannel { timer, ongoing, habits, reviews }

/// How Android wakes up for a notification. Timer phase ends use alarm-clock
/// alarms (exempt from Doze limits and most OEM battery savers, as clock
/// apps do); habit reminders stay plain exact alarms. Without the exact
/// alarm permission both fall back to inexact.
AndroidScheduleMode androidScheduleMode(
  NotificationChannel channel, {
  required bool exact,
}) {
  if (!exact) return AndroidScheduleMode.inexactAllowWhileIdle;
  return channel == NotificationChannel.timer
      ? AndroidScheduleMode.alarmClock
      : AndroidScheduleMode.exactAllowWhileIdle;
}

/// "s"/"m" for sound on/off, "v"/"n" for vibration on/off.
String _alertSuffix({required bool sound, required bool vibration}) =>
    '${sound ? 's' : 'm'}${vibration ? 'v' : 'n'}';

/// The Android channel phase ends are posted on for these settings.
String timerChannelId({required bool sound, required bool vibration}) =>
    'timer_${_alertSuffix(sound: sound, vibration: vibration)}';

/// Whether the user has silenced the timer channel the current settings use:
/// switched off, or lowered below default importance (no sound, no pop-up).
/// A channel that does not exist yet is created at full importance.
bool timerChannelMuted(
  Iterable<AndroidNotificationChannel> channels, {
  required bool sound,
  required bool vibration,
}) {
  final id = timerChannelId(sound: sound, vibration: vibration);
  final channel = channels.where((c) => c.id == id).firstOrNull;
  return channel != null &&
      channel.importance.value < Importance.defaultImportance.value;
}

/// The few plugin operations the service needs, so tests can substitute a
/// fake and the rest of the app never sees `flutter_local_notifications`.
abstract class NotificationsPlugin {
  Future<bool> requestPermission();

  Future<bool> canScheduleExact();

  Future<bool> areNotificationsEnabled();

  Future<void> openExactAlarmSettings();

  /// The app's notification page in the system settings.
  Future<void> openNotificationSettings();

  /// The timer channel for [sound] and [vibration] exists and the user has
  /// silenced it (Android).
  Future<bool> isTimerChannelMuted({
    required bool sound,
    required bool vibration,
  });

  Future<void> schedule(
    PlannedNotification n, {
    required NotificationChannel channel,
    required bool exact,
    required bool sound,
    required bool vibration,
  });

  Future<void> showOngoing({
    required String title,
    required String body,
    required DateTime phaseStartedAt,
    DateTime? phaseEndsAt,
  });

  Future<void> cancel(int id);

  Future<List<int>> pendingIds();
}

/// Real notifications. Nothing here throws: a denied permission or a plugin
/// failure only means the notification does not appear.
class LocalNotificationService implements NotificationService {
  LocalNotificationService(this._plugin, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final NotificationsPlugin _plugin;
  final DateTime Function() _now;

  Future<T> _safe<T>(Future<T> Function() call, T fallback) async {
    try {
      return await call();
    } on Object catch (e) {
      // Best effort: a denied permission or plugin error must never surface
      // to the user, but it should show up in the log.
      debugPrint('Notification call failed: $e');
      return fallback;
    }
  }

  @override
  Future<bool> requestPermission() => _safe(_plugin.requestPermission, false);

  /// When each timer notification handed to the OS by this process is due.
  /// After a restart it is empty and every pending timer id is replaceable.
  final Map<int, DateTime> _timerTimes = {};

  /// Timer notifications that are due or were just shown at [now]; see
  /// [timerDueGuard].
  Map<int, DateTime> _dueTimerNotifications(DateTime now) => {
    for (final e in _timerTimes.entries)
      if (!e.value.isAfter(now.add(timerDueGuard)) &&
          !e.value.isBefore(now.subtract(timerShownGuard)))
        e.key: e.value,
  };

  /// Set when a timer or test notification could not be scheduled even
  /// inexactly; cleared by the next timer schedule.
  bool _timerScheduleFailed = false;

  /// Set when a habit reminder could not be scheduled; cleared by the next
  /// habit plan.
  bool _habitScheduleFailed = false;

  @override
  Future<NotificationStatus> status({
    bool sound = true,
    bool vibration = true,
  }) async {
    final enabled = await _safe(_plugin.areNotificationsEnabled, false);
    // A silenced timer channel keeps the phase end quiet as well.
    final muted = await _safe(
      () => _plugin.isTimerChannelMuted(sound: sound, vibration: vibration),
      false,
    );
    return NotificationStatus(
      available: true,
      notificationsEnabled: enabled && !muted,
      exactAlarmsAllowed: await _safe(_plugin.canScheduleExact, false),
      schedulingFailed: _timerScheduleFailed,
      habitRemindersFailed: _habitScheduleFailed,
    );
  }

  @override
  Future<void> openNotificationSettings() =>
      _safe(_plugin.openNotificationSettings, null);

  /// Schedules with the wanted timing; if that throws (for instance the exact
  /// alarm permission was withdrawn after the check), retries once inexactly.
  /// Returns false when nothing could be scheduled; the caller records it.
  Future<bool> _scheduleWithFallback(
    PlannedNotification n, {
    required NotificationChannel channel,
    required bool exact,
    required bool sound,
    required bool vibration,
  }) async {
    for (final mode in exact ? const [true, false] : const [false]) {
      try {
        await _plugin.schedule(
          n,
          channel: channel,
          exact: mode,
          sound: sound,
          vibration: vibration,
        );
        return true;
      } on Object catch (e) {
        debugPrint('Scheduling ${n.id} (exact: $mode) failed: $e');
      }
    }
    return false;
  }

  @override
  Future<void> openExactAlarmSettings() =>
      _safe(_plugin.openExactAlarmSettings, null);

  @override
  Future<bool> scheduleTest({
    required bool sound,
    required bool vibration,
  }) async {
    // Nothing would show; report it instead of promising a notification.
    final current = await status(sound: sound, vibration: vibration);
    if (!current.notificationsEnabled) return false;
    final exact = await _safe(_plugin.canScheduleExact, false);
    final ok = await _scheduleWithFallback(
      PlannedNotification(
        id: testNotificationId,
        atUtc: _now().toUtc().add(testNotificationDelay),
        title: 'Deneme bildirimi',
        body: 'Bildirimler çalışıyor.',
      ),
      channel: NotificationChannel.timer,
      exact: exact,
      sound: sound,
      vibration: vibration,
    );
    if (!ok) _timerScheduleFailed = true;
    return ok;
  }

  @override
  Future<void> scheduleTimer(
    List<PhaseBoundary> boundaries, {
    required String skillName,
    required bool sound,
    required bool vibration,
  }) async {
    final now = _now().toUtc();
    // A phase end that is due may be on its way to the screen (the Odak
    // ticker re-plans right after a watched phase end): it stays, and the
    // new plan neither repeats it nor takes its id.
    final due = _dueTimerNotifications(now);
    // The ongoing notification is left alone: showOngoingTimer replaces it.
    await _cancelRange(
      timerPhaseIdBase,
      timerPhaseIdBase + timerPhaseIdCount,
      keep: due.keys.toSet(),
    );
    await _cancelRange(
      freeWarningId,
      freeWarningId + 1,
      keep: due.keys.toSet(),
    );
    _timerTimes
      ..clear()
      ..addAll(due);
    final exact = await _safe(_plugin.canScheduleExact, false);
    _timerScheduleFailed = false;
    final plan = planTimerNotifications(
      boundaries,
      skillName,
      reservedIds: due.keys.toSet(),
    );
    for (final n in plan) {
      if (!n.atUtc.isAfter(now)) continue;
      if (due.containsValue(n.atUtc)) continue; // Already on its way.
      _timerTimes[n.id] = n.atUtc;
      final ok = await _scheduleWithFallback(
        n,
        channel: NotificationChannel.timer,
        exact: exact,
        sound: sound,
        vibration: vibration,
      );
      if (!ok) _timerScheduleFailed = true;
    }
  }

  @override
  Future<void> showOngoingTimer({
    required String skillName,
    required DateTime phaseStartedAt,
    DateTime? phaseEndsAt,
  }) => _safe(
    () => _plugin.showOngoing(
      title: skillName.isEmpty ? 'Odak' : skillName,
      body: 'Zamanlayıcı çalışıyor',
      phaseStartedAt: phaseStartedAt,
      phaseEndsAt: phaseEndsAt,
    ),
    null,
  );

  /// Cancels the timer notifications, except one that is due right now: the
  /// phase did end, and cancelling would cut its chime.
  @override
  Future<void> cancelTimer() async {
    final due = _dueTimerNotifications(_now().toUtc());
    await _cancelRange(
      timerPhaseIdBase,
      freeWarningId + 1,
      keep: due.keys.toSet(),
    );
    _timerTimes
      ..clear()
      ..addAll(due);
    // Shown, not scheduled, so it is never in the pending list.
    await _safe(() => _plugin.cancel(ongoingTimerId), null);
  }

  @override
  Future<void> scheduleHabitReminders(
    List<Habit> habits,
    LocalDay today,
    HabitDayData data, {
    bool sound = true,
    bool vibration = true,
  }) async {
    await _cancelRange(habitReminderIdBase, 1 << 30);
    final exact = await _safe(_plugin.canScheduleExact, false);
    final now = _now().toUtc();
    final withReminder = habits
        .where((h) => h.archivedAt == null && h.reminderMinuteOfDay != null)
        .length;
    final days = habitReminderDays(withReminder);
    _habitScheduleFailed = false;
    for (final n in planHabitReminders(habits, today, data, days: days)) {
      if (!n.atUtc.isAfter(now)) continue;
      final ok = await _scheduleWithFallback(
        n,
        channel: NotificationChannel.habits,
        exact: exact,
        sound: sound,
        vibration: vibration,
      );
      if (!ok) _habitScheduleFailed = true;
    }
  }

  @override
  Future<void> scheduleReviewReminders(
    List<PlannedNotification> plan, {
    bool sound = true,
    bool vibration = true,
  }) async {
    await _cancelRange(
      reviewReminderIdBase,
      reviewReminderIdBase + reviewReminderDays,
    );
    final exact = await _safe(_plugin.canScheduleExact, false);
    final now = _now().toUtc();
    for (final n in plan) {
      if (!n.atUtc.isAfter(now)) continue;
      await _scheduleWithFallback(
        n,
        channel: NotificationChannel.reviews,
        exact: exact,
        sound: sound,
        vibration: vibration,
      );
    }
  }

  /// Cancels every pending id in [from, to) but those in [keep].
  Future<void> _cancelRange(
    int from,
    int to, {
    Set<int> keep = const {},
  }) async {
    final pending = await _safe(_plugin.pendingIds, const <int>[]);
    for (final id in pending.where(
      (id) => id >= from && id < to && !keep.contains(id),
    )) {
      await _safe(() => _plugin.cancel(id), null);
    }
  }
}

/// Used when the plugin cannot be initialised: the app keeps working without
/// notifications.
class NoopNotificationService implements NotificationService {
  const NoopNotificationService();

  @override
  Future<bool> requestPermission() async => false;

  @override
  Future<NotificationStatus> status({
    bool sound = true,
    bool vibration = true,
  }) async => NotificationStatus.unavailable;

  @override
  Future<void> openExactAlarmSettings() async {}

  @override
  Future<void> openNotificationSettings() async {}

  @override
  Future<bool> scheduleTest({
    required bool sound,
    required bool vibration,
  }) async => false;

  @override
  Future<void> scheduleTimer(
    List<PhaseBoundary> boundaries, {
    required String skillName,
    required bool sound,
    required bool vibration,
  }) async {}

  @override
  Future<void> showOngoingTimer({
    required String skillName,
    required DateTime phaseStartedAt,
    DateTime? phaseEndsAt,
  }) async {}

  @override
  Future<void> cancelTimer() async {}

  @override
  Future<void> scheduleHabitReminders(
    List<Habit> habits,
    LocalDay today,
    HabitDayData data, {
    bool sound = true,
    bool vibration = true,
  }) async {}

  @override
  Future<void> scheduleReviewReminders(
    List<PlannedNotification> plan, {
    bool sound = true,
    bool vibration = true,
  }) async {}
}

/// Adapter over `flutter_local_notifications`.
class FlutterNotificationsPlugin implements NotificationsPlugin {
  FlutterNotificationsPlugin(this._plugin);

  final FlutterLocalNotificationsPlugin _plugin;

  static const _androidIcon = '@drawable/ic_stat_mesk';
  static const _chime = 'chime';

  /// Initialises the plugin and the time zone database. Throws on failure;
  /// [createLocalNotificationService] turns that into a no-op service.
  static Future<FlutterNotificationsPlugin> initialize({
    required void Function(String route) onOpenRoute,
  }) async {
    tzdata.initializeTimeZones();
    try {
      final zone = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(zone.identifier));
    } on Object {
      // Instants are absolute; a wrong zone only matters for iOS wall-clock
      // matching, which this app does not use.
    }
    final plugin = FlutterLocalNotificationsPlugin();
    await plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings(_androidIcon),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestSoundPermission: false,
          requestBadgePermission: false,
          defaultPresentBanner: true,
          defaultPresentList: true,
          defaultPresentSound: true,
        ),
      ),
      onDidReceiveNotificationResponse: (r) =>
          onOpenRoute(routeForPayload(r.payload)),
    );
    return FlutterNotificationsPlugin(plugin);
  }

  /// The route of the notification that started the app from a terminated
  /// state, or null when none did.
  Future<String?> launchedFromNotification() async {
    final details = await _plugin.getNotificationAppLaunchDetails();
    if (details?.didNotificationLaunchApp != true) return null;
    return routeForPayload(details?.notificationResponse?.payload);
  }

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  IOSFlutterLocalNotificationsPlugin? get _ios => _plugin
      .resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin
      >();

  @override
  Future<bool> requestPermission() async {
    final android = _android;
    if (android != null) {
      return await android.requestNotificationsPermission() ?? false;
    }
    final ios = _ios;
    if (ios != null) {
      return await ios.requestPermissions(
            alert: true,
            sound: true,
            badge: true,
          ) ??
          false;
    }
    return false;
  }

  @override
  Future<bool> canScheduleExact() async =>
      await _android?.canScheduleExactNotifications() ?? true;

  @override
  Future<bool> areNotificationsEnabled() async {
    final android = _android;
    if (android != null) {
      return await android.areNotificationsEnabled() ?? false;
    }
    final options = await _ios?.checkPermissions();
    return options?.isEnabled ?? false;
  }

  @override
  Future<void> openExactAlarmSettings() async {
    await _android?.requestExactAlarmsPermission();
  }

  static const _settingsChannel = MethodChannel('mesk/settings');

  @override
  Future<void> openNotificationSettings() async {
    await _settingsChannel.invokeMethod<void>('openNotificationSettings');
  }

  @override
  Future<bool> isTimerChannelMuted({
    required bool sound,
    required bool vibration,
  }) async {
    final channels = await _android?.getNotificationChannels();
    return channels != null &&
        timerChannelMuted(channels, sound: sound, vibration: vibration);
  }

  // Android 8+ fixes sound and vibration per channel, so each on/off
  // combination of the timer and habit channels is its own channel.
  AndroidNotificationDetails _androidDetails(
    NotificationChannel channel, {
    required bool sound,
    required bool vibration,
  }) {
    switch (channel) {
      case NotificationChannel.timer:
        final name = switch ((sound, vibration)) {
          (true, true) => 'Zamanlayıcı',
          (true, false) => 'Zamanlayıcı (yalnızca ses)',
          (false, true) => 'Zamanlayıcı (yalnızca titreşim)',
          (false, false) => 'Zamanlayıcı (sessiz)',
        };
        return AndroidNotificationDetails(
          timerChannelId(sound: sound, vibration: vibration),
          name,
          channelDescription: 'Aşama bitişi bildirimleri',
          importance: Importance.high,
          priority: Priority.high,
          playSound: sound,
          sound: sound
              ? const RawResourceAndroidNotificationSound(_chime)
              : null,
          enableVibration: vibration,
          category: AndroidNotificationCategory.alarm,
          color: _notificationColor,
        );
      case NotificationChannel.ongoing:
        return const AndroidNotificationDetails(
          'timer_ongoing',
          'Çalışan zamanlayıcı',
          channelDescription: 'Zamanlayıcı çalışırken süreyi gösterir',
          importance: Importance.low,
          priority: Priority.low,
          playSound: false,
          enableVibration: false,
          ongoing: true,
          autoCancel: false,
          onlyAlertOnce: true,
          showWhen: true,
          usesChronometer: true,
          color: _notificationColor,
        );
      case NotificationChannel.habits:
        final suffix = _alertSuffix(sound: sound, vibration: vibration);
        final name = switch ((sound, vibration)) {
          (true, true) => 'Alışkanlıklar',
          (true, false) => 'Alışkanlıklar (yalnızca ses)',
          (false, true) => 'Alışkanlıklar (yalnızca titreşim)',
          (false, false) => 'Alışkanlıklar (sessiz)',
        };
        return AndroidNotificationDetails(
          'habits_$suffix',
          name,
          channelDescription: 'Alışkanlık hatırlatmaları',
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
          playSound: sound,
          enableVibration: vibration,
          color: _notificationColor,
        );
      case NotificationChannel.reviews:
        final suffix = _alertSuffix(sound: sound, vibration: vibration);
        final name = switch ((sound, vibration)) {
          (true, true) => 'Tekrarlar',
          (true, false) => 'Tekrarlar (yalnızca ses)',
          (false, true) => 'Tekrarlar (yalnızca titreşim)',
          (false, false) => 'Tekrarlar (sessiz)',
        };
        return AndroidNotificationDetails(
          'reviews_$suffix',
          name,
          channelDescription: 'Yanlış defteri tekrar hatırlatmaları',
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
          playSound: sound,
          enableVibration: vibration,
          color: _notificationColor,
        );
    }
  }

  @override
  Future<void> schedule(
    PlannedNotification n, {
    required NotificationChannel channel,
    required bool exact,
    required bool sound,
    required bool vibration,
  }) {
    final isTimer = channel == NotificationChannel.timer;
    return _plugin.zonedSchedule(
      id: n.id,
      title: n.title,
      body: n.body,
      scheduledDate: tz.TZDateTime.from(n.atUtc, tz.local),
      notificationDetails: NotificationDetails(
        android: _androidDetails(channel, sound: sound, vibration: vibration),
        iOS: DarwinNotificationDetails(
          presentAlert: true,
          presentBanner: true,
          presentList: true,
          presentSound: sound,
          sound: sound && isTimer ? 'chime.wav' : null,
        ),
      ),
      androidScheduleMode: androidScheduleMode(channel, exact: exact),
      payload: switch (channel) {
        NotificationChannel.timer || NotificationChannel.ongoing => focusRoute,
        NotificationChannel.reviews => reviewsRoute,
        NotificationChannel.habits => null,
      },
    );
  }

  @override
  Future<void> showOngoing({
    required String title,
    required String body,
    required DateTime phaseStartedAt,
    DateTime? phaseEndsAt,
  }) async {
    final android = _android;
    if (android == null) return; // iOS has no ongoing notification in v1.
    final base = _androidDetails(
      NotificationChannel.ongoing,
      sound: false,
      vibration: false,
    );
    final countdown = phaseEndsAt != null;
    await _plugin.show(
      id: ongoingTimerId,
      title: title,
      body: body,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          base.channelId,
          base.channelName,
          channelDescription: base.channelDescription,
          importance: base.importance,
          priority: base.priority,
          playSound: false,
          enableVibration: false,
          ongoing: true,
          autoCancel: false,
          onlyAlertOnce: true,
          showWhen: true,
          usesChronometer: true,
          chronometerCountDown: countdown,
          color: _notificationColor,
          when:
              (countdown ? phaseEndsAt : phaseStartedAt).millisecondsSinceEpoch,
        ),
      ),
      payload: focusRoute,
    );
  }

  @override
  Future<void> cancel(int id) => _plugin.cancel(id: id);

  @override
  Future<List<int>> pendingIds() async => [
    for (final r in await _plugin.pendingNotificationRequests()) r.id,
  ];
}

/// Builds the real service, or a no-op one if the plugin cannot start.
/// [onOpenRoute] runs with the route a tapped notification leads to while
/// the app is alive; the returned `launched` answers for a cold start with
/// that route, or null when no notification started the app.
Future<({NotificationService service, Future<String?> Function() launched})>
createLocalNotificationService({
  required void Function(String route) onOpenRoute,
}) async {
  try {
    final plugin = await FlutterNotificationsPlugin.initialize(
      onOpenRoute: onOpenRoute,
    );
    return (
      service: LocalNotificationService(plugin),
      launched: () async {
        try {
          return await plugin.launchedFromNotification();
        } on Object {
          return null;
        }
      },
    );
  } on Object catch (e) {
    debugPrint('Notifications unavailable: $e');
    return (
      service: const NoopNotificationService(),
      launched: () async => null,
    );
  }
}
