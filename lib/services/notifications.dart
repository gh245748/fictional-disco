import '../domain/day.dart';
import '../domain/habits.dart';
import '../domain/models.dart';
import '../domain/timer_machine.dart';

/// What the OS currently allows. A timer notification that is not allowed or
/// not exact may never show, or show minutes late.
class NotificationStatus {
  const NotificationStatus({
    required this.available,
    required this.notificationsEnabled,
    required this.exactAlarmsAllowed,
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

  /// Something the user can fix is keeping notifications from arriving
  /// on time.
  bool get needsFix =>
      available && !(notificationsEnabled && exactAlarmsAllowed);
}

/// Local notifications.
abstract class NotificationService {
  Future<bool> requestPermission();

  /// Current permission and exact-alarm state; never throws.
  Future<NotificationStatus> status();

  /// Opens the system page where exact alarms are allowed (Android 12+).
  Future<void> openExactAlarmSettings();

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
}

/// Records every call by name; [requestPermission] answers
/// [permissionGranted].
class FakeNotificationService implements NotificationService {
  FakeNotificationService({this.permissionGranted = true});

  bool permissionGranted;
  NotificationStatus currentStatus = NotificationStatus.healthy;
  final List<String> calls = [];

  @override
  Future<NotificationStatus> status() async {
    calls.add('status');
    return currentStatus;
  }

  @override
  Future<void> openExactAlarmSettings() async {
    calls.add('openExactAlarmSettings');
  }

  @override
  Future<bool> scheduleTest({
    required bool sound,
    required bool vibration,
  }) async {
    calls.add('scheduleTest');
    return true;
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
}
