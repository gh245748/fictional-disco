import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../data/db.dart';
import '../../data/exam_repos.dart';
import '../../data/kv_repo.dart';
import '../../domain/day.dart';
import '../../domain/exam/mistakes.dart';
import '../../services/local_notifications.dart';
import '../../services/notifications.dart';

/// One reminder per day, for the next [days] days from [today], on each day
/// with at least one mistake to review: the body counts the open mistakes
/// due by that day, so a mistake left unanswered is counted again the next
/// day. Days after [examDate] are skipped.
///
/// A reminder is at [minuteOfDay] on its calendar day. A time before the day
/// starts ([dayStartHour]) belongs to the next calendar day instead, which
/// is still inside the same LocalDay.
List<PlannedNotification> planReviewReminders(
  Iterable<Mistake> mistakes,
  LocalDay today, {
  required int minuteOfDay,
  required int dayStartHour,
  LocalDay? examDate,
  int days = reviewReminderDays,
}) {
  final open = [
    for (final m in mistakes)
      if (!m.done) m,
  ];
  final out = <PlannedNotification>[];
  for (var i = 0; i < days; i++) {
    final day = today.addDays(i);
    if (examDate != null && day.compareTo(examDate) > 0) continue;
    final n = open.where((m) => m.dueDay!.compareTo(day) <= 0).length;
    if (n == 0) continue;
    final calendar = minuteOfDay < dayStartHour * 60 ? day.addDays(1) : day;
    out.add(
      PlannedNotification(
        id: reviewReminderIdBase + i,
        atUtc: DateTime(
          calendar.year,
          calendar.month,
          calendar.day,
          minuteOfDay ~/ 60,
          minuteOfDay % 60,
        ).toUtc(),
        title: 'Tekrar',
        body: 'Bugün $n tekrar var.',
      ),
    );
  }
  return out;
}

/// Keeps the pending review reminders in line with the mistakes and the exam
/// settings.
class ReviewReminders {
  ReviewReminders(this.db, this.clock, this.notifications);

  final MeskDb db;
  final Clock clock;
  final NotificationService notifications;

  /// Replaces the pending reminders with the plan for the current data; an
  /// empty plan (which cancels them all) when exam mode or the reminder is
  /// off. A failing notification service never fails the caller.
  Future<void> reschedule() {
    final running = _running;
    if (running != null) {
      _again = true;
      return running;
    }
    return _running = _loop().whenComplete(() => _running = null);
  }

  /// One run in flight; calls meanwhile only mark that another run is due,
  /// which then reads the data as it is by then.
  Future<void>? _running;
  bool _again = false;

  Future<void> _loop() async {
    do {
      _again = false;
      await _once();
    } while (_again);
  }

  Future<void> _once() async {
    try {
      final settings = await KvRepo(db).settings();
      final exam = await ExamMetaRepo(db).settings();
      final plan = exam == null || !exam.enabled || !exam.reviewRemindersOn
          ? const <PlannedNotification>[]
          : planReviewReminders(
              await MistakesRepo(db).all(),
              todayOf(clock, settings.dayStartHour),
              minuteOfDay: exam.reviewReminderMinute,
              dayStartHour: settings.dayStartHour,
              examDate: exam.examDate,
            );
      await notifications.scheduleReviewReminders(
        plan,
        sound: settings.sound,
        vibration: settings.vibration,
      );
    } on Object {
      // Reminders are best effort; the next change, start or resume retries.
    }
  }
}

final reviewRemindersProvider = Provider<ReviewReminders>(
  (ref) => ReviewReminders(
    ref.watch(dbProvider),
    ref.watch(clockProvider),
    ref.watch(notificationsProvider),
  ),
);
