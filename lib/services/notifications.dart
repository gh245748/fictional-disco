import '../domain/day.dart';
import '../domain/habits.dart';
import '../domain/models.dart';
import '../domain/timer_machine.dart';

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

/// What the OS currently allows. A timer notification that is not allowed or
/// not exact may never show, or show minutes late.
class NotificationStatus {
  const NotificationStatus({
    required this.available,
    required this.notificationsEnabled,
    required this.exactAlarmsAllowed,
    this.schedulingFailed = false,
    this.habitRemindersFailed = false,
  });

  /// No notification support at all (the plugin could not start).
  static const unavailable = NotificationStatus(
    available: false,
    notificationsEnabled: false,
    exactAlarmsAllowed: false,
  );

  static const healthy = NotificationStatus(
    available: true,
    notificationsEnabled: true,
    exactAlarmsAllowed: true,
  );

  final bool available;
  final bool notificationsEnabled;
  final bool exactAlarmsAllowed;

  /// The last attempt to schedule a timer (or test) notification failed
  /// even without exact timing, so the next phase end may pass in silence.
  final bool schedulingFailed;

  /// The last habit reminder plan could not be scheduled; it says nothing
  /// about the timer, so [needsFix] ignores it.
  final bool habitRemindersFailed;

  /// Something the user can fix is keeping notifications from arriving
  /// on time.
  bool get needsFix =>
      available &&
      !(notificationsEnabled && exactAlarmsAllowed && !schedulingFailed);
}

/// Local notifications.
abstract class NotificationService {
  Future<bool> requestPermission();

  /// Current permission and exact-alarm state; never throws. [sound] and
  /// [vibration] are the current settings, which pick the timer channel the
  /// next phase end uses.
  Future<NotificationStatus> status({bool sound = true, bool vibration = true});

  /// Opens the system page where exact alarms are allowed (Android 12+).
  Future<void> openExactAlarmSettings();

  /// Opens the app's notification page in the system settings, for when the
  /// permission prompt can no longer be shown.
  Future<void> openNotificationSettings();

  /// Schedules a test notification 10 seconds from now; false if it could
  /// not be scheduled.
  Future<bool> scheduleTest({required bool sound, required bool vibration});

  Future<void> scheduleTimer(
    List<PhaseBoundary> boundaries, {
    required String skillName,
    required bool sound,
    required bool vibration,
  });

  Future<void> showOngoingTimer({
    required String skillName,
    required DateTime phaseStartedAt,
    DateTime? phaseEndsAt,
  });

  Future<void> cancelTimer();

  Future<void> scheduleHabitReminders(
    List<Habit> habits,
    LocalDay today,
    HabitDayData data, {
    bool sound = true,
    bool vibration = true,
  });

  /// Replaces the pending review reminders (ids 1400..1413) with [plan].
  Future<void> scheduleReviewReminders(
    List<PlannedNotification> plan, {
    bool sound = true,
    bool vibration = true,
  });
}

/// Records every call by name; [requestPermission] answers
/// [permissionGranted].
class FakeNotificationService implements NotificationService {
  FakeNotificationService({this.permissionGranted = true});

  bool permissionGranted;
  bool testResult = true;
  NotificationStatus currentStatus = NotificationStatus.healthy;
  final List<String> calls = [];

  /// The plan of the last [scheduleReviewReminders] call.
  List<PlannedNotification>? lastReviewPlan;

  @override
  Future<NotificationStatus> status({
    bool sound = true,
    bool vibration = true,
  }) async {
    calls.add('status');
    return currentStatus;
  }

  @override
  Future<void> openExactAlarmSettings() async {
    calls.add('openExactAlarmSettings');
  }

  @override
  Future<void> openNotificationSettings() async {
    calls.add('openNotificationSettings');
  }

  @override
  Future<bool> scheduleTest({
    required bool sound,
    required bool vibration,
  }) async {
    calls.add('scheduleTest');
    return testResult;
  }

  @override
  Future<bool> requestPermission() async {
    calls.add('requestPermission');
    return permissionGranted;
  }

  @override
  Future<void> scheduleTimer(
    List<PhaseBoundary> boundaries, {
    required String skillName,
    required bool sound,
    required bool vibration,
  }) async {
    calls.add('scheduleTimer');
  }

  @override
  Future<void> showOngoingTimer({
    required String skillName,
    required DateTime phaseStartedAt,
    DateTime? phaseEndsAt,
  }) async {
    calls.add('showOngoingTimer');
  }

  @override
  Future<void> cancelTimer() async {
    calls.add('cancelTimer');
  }

  @override
  Future<void> scheduleHabitReminders(
    List<Habit> habits,
    LocalDay today,
    HabitDayData data, {
    bool sound = true,
    bool vibration = true,
  }) async {
    calls.add('scheduleHabitReminders');
  }

  @override
  Future<void> scheduleReviewReminders(
    List<PlannedNotification> plan, {
    bool sound = true,
    bool vibration = true,
  }) async {
    calls.add('scheduleReviewReminders');
    lastReviewPlan = plan;
  }
}
