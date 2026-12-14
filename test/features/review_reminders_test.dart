import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mesk/data/db.dart';
import 'package:mesk/data/exam_repos.dart';
import 'package:mesk/data/kv_repo.dart';
import 'package:mesk/domain/day.dart';
import 'package:mesk/domain/exam/exam_models.dart';
import 'package:mesk/domain/exam/exam_template.dart';
import 'package:mesk/domain/exam/mistakes.dart';
import 'package:mesk/features/sinav/mistakes_controller.dart';
import 'package:mesk/features/sinav/review_reminders.dart';
import 'package:mesk/services/local_notifications.dart';
import 'package:mesk/services/notifications.dart';

import '../support/app_harness.dart';
import '../support/demo_data.dart';

const _today = LocalDay(2026, 11, 23);

Mistake _mistake(String id, {LocalDay? due, LocalDay? done}) => Mistake(
  id: id,
  course: ExamCourse.tarih,
  note: 'Not',
  source: MistakeSource.kitap,
  createdAt: DateTime.utc(2026, 11, 10, 12),
  createdDay: const LocalDay(2026, 11, 10),
  step: 0,
  dueDay: done == null ? due : null,
  doneDay: done,
);

DateTime _at(LocalDay d, int hour, [int minute = 0]) =>
    DateTime(d.year, d.month, d.day, hour, minute).toUtc();

void main() {
  group('planReviewReminders', () {
    test('plans only the days with something due', () {
      final plan = planReviewReminders(
        [
          _mistake('a', due: _today.addDays(3)),
          _mistake('b', due: _today.addDays(5)),
        ],
        _today,
        minuteOfDay: 1200,
        dayStartHour: 0,
      );
      final ids = plan.map((n) => n.id).toList();
      expect(ids, [for (var id = 1403; id <= 1413; id++) id]);
      for (final n in plan) {
        final i = n.id - reviewReminderIdBase;
        expect(n.title, 'Tekrar');
        expect(
          n.body,
          i < 5 ? 'Bugün 1 tekrar var.' : 'Bugün 2 tekrar var.',
          reason: 'id ${n.id}',
        );
        expect(n.atUtc, _at(_today.addDays(i), 20));
      }
    });

    test('an overdue mistake is due on every planned day', () {
      final plan = planReviewReminders(
        [_mistake('a', due: _today.addDays(-4))],
        _today,
        minuteOfDay: 1200,
        dayStartHour: 0,
      );
      expect(plan, hasLength(reviewReminderDays));
      expect(plan.first.id, 1400);
      expect(plan.first.body, 'Bugün 1 tekrar var.');
    });

    test('respects the exam date', () {
      final plan = planReviewReminders(
        [_mistake('a', due: _today)],
        _today,
        minuteOfDay: 1200,
        dayStartHour: 0,
        examDate: _today.addDays(5),
      );
      expect(plan.map((n) => n.id), [for (var id = 1400; id <= 1405; id++) id]);
    });

    test('a reminder before the day starts is on the next calendar day', () {
      final plan = planReviewReminders(
        [_mistake('a', due: _today)],
        _today,
        minuteOfDay: 120,
        dayStartHour: 4,
        days: 2,
      );
      expect(plan[0].atUtc, _at(_today.addDays(1), 2));
      expect(plan[1].atUtc, _at(_today.addDays(2), 2));
      // 04:00 itself is on the calendar day.
      final edge = planReviewReminders(
        [_mistake('a', due: _today)],
        _today,
        minuteOfDay: 240,
        dayStartHour: 4,
        days: 1,
      );
      expect(edge.single.atUtc, _at(_today, 4));
    });

    test('done mistakes are ignored', () {
      expect(
        planReviewReminders(
          [_mistake('a', done: _today.addDays(-1))],
          _today,
          minuteOfDay: 1200,
          dayStartHour: 0,
        ),
        isEmpty,
      );
    });
  });

  group('ReviewReminders.reschedule', () {
    late MeskDb db;
    late FakeNotificationService fake;
    late FixedClock clock;
    late ReviewReminders reminders;

    setUp(() async {
      db = await MeskDb.openMemory();
      // 12:00 in Istanbul on 2026-12-20.
      clock = FixedClock(DateTime.utc(2026, 12, 20, 9), offsetMinutes: 180);
      fake = FakeNotificationService();
      reminders = ReviewReminders(db, clock, fake);
      await MistakesRepo(db)
          .put(_mistake('a', due: const LocalDay(2026, 12, 21)));
    });
    tearDown(() => db.close());

    Future<void> setExam(ExamSettings? s) async {
      if (s != null) await ExamMetaRepo(db).putSettings(s);
    }

    test('plans from the stored data when enabled', () async {
      await setExam(ExamSettings(enabled: true, reviewReminderMinute: 450));
      await reminders.reschedule();
      final plan = fake.lastReviewPlan!;
      expect(plan.first.id, 1401);
      expect(plan.first.atUtc, _at(const LocalDay(2026, 12, 21), 7, 30));
    });

    for (final (name, settings) in [
      ('exam settings are missing', null),
      ('exam mode is off', ExamSettings()),
      (
        'the reminder is off',
        ExamSettings(enabled: true, reviewRemindersOn: false),
      ),
    ]) {
      test('plans nothing when $name', () async {
        await setExam(settings);
        await reminders.reschedule();
        expect(fake.calls, ['scheduleReviewReminders']);
        expect(fake.lastReviewPlan, isEmpty);
      });
    }

    test('a quick on then off ends with nothing planned', () async {
      final slow = _Slow();
      final r = ReviewReminders(db, clock, slow);
      await setExam(ExamSettings(enabled: true));
      final first = r.reschedule();
      await Future<void>.delayed(const Duration(milliseconds: 10));
      // Turned off while the first run is still inside the service.
      await ExamMetaRepo(db).putSettings(ExamSettings(enabled: false));
      final second = r.reschedule();
      slow.release.complete();
      await Future.wait([first, second]);
      expect(slow.plans, hasLength(2));
      expect(slow.plans.first, isNotEmpty);
      expect(slow.plans.last, isEmpty);
      expect(slow.pending, isEmpty);
    });

    test('calls meanwhile coalesce into one more run', () async {
      final slow = _Slow();
      final r = ReviewReminders(db, clock, slow);
      await setExam(ExamSettings(enabled: true));
      final calls = [for (var i = 0; i < 5; i++) r.reschedule()];
      slow.release.complete();
      await Future.wait(calls);
      expect(slow.plans, hasLength(2));
    });

    test('swallows a failing service', () async {
      await setExam(ExamSettings(enabled: true));
      await ReviewReminders(db, clock, _Throwing()).reschedule();
    });

    test('uses the day start hour of the settings', () async {
      await setExam(ExamSettings(enabled: true, reviewReminderMinute: 120));
      final kv = KvRepo(db);
      await kv.saveSettings((await kv.settings()).copyWith(dayStartHour: 4));
      await reminders.reschedule();
      // LocalDay 12-21 at 02:00 is calendar 12-22.
      expect(
        fake.lastReviewPlan!.first.atUtc,
        _at(const LocalDay(2026, 12, 22), 2),
      );
    });
  });

  testWidgets('turning exam mode off cancels the reminders', (t) async {
    final fake = FakeNotificationService();
    final db = await openTestDb(
      t,
      seed: (db) async {
        await seedDemo(db);
        await ExamMetaRepo(db).putSettings(ExamSettings(enabled: true));
        await MistakesRepo(db)
            .put(_mistake('a', due: const LocalDay(2026, 11, 21)));
      },
    );
    await pumpMeskApp(t, db, '/ayarlar', notifications: fake);
    await settleUntil(t, () => fake.lastReviewPlan?.isNotEmpty ?? false);
    expect(fake.lastReviewPlan, isNotEmpty);
    await t.runAsync(
      () => ExamMetaRepo(db).putSettings(ExamSettings(enabled: false)),
    );
    await settleUntil(t, () => fake.lastReviewPlan?.isEmpty ?? false);
    expect(fake.lastReviewPlan, isEmpty);
  });

  testWidgets('the app reschedules when a mistake is added', (t) async {
    final fake = FakeNotificationService();
    final db = await openTestDb(
      t,
      seed: (db) async {
        await seedDemo(db);
        await ExamMetaRepo(db).putSettings(ExamSettings(enabled: true));
      },
    );
    await pumpMeskApp(t, db, '/ayarlar', notifications: fake);
    fake.calls.clear();
    await t.runAsync(
      () => MistakesController(
        db,
        demoClock(),
      ).add(course: ExamCourse.tarih, note: 'Not', source: MistakeSource.kitap),
    );
    await settleUntil(t, () => fake.calls.contains('scheduleReviewReminders'));
    expect(fake.calls, contains('scheduleReviewReminders'));
    expect(fake.lastReviewPlan, isNotEmpty);
  });
}

class _Throwing extends FakeNotificationService {
  @override
  Future<void> scheduleReviewReminders(
    List<PlannedNotification> plan, {
    bool sound = true,
    bool vibration = true,
  }) async => throw StateError('boom');
}

/// Holds the first call until [release]; tracks what would be pending.
class _Slow extends FakeNotificationService {
  final release = Completer<void>();
  final plans = <List<PlannedNotification>>[];
  var pending = <int>[];

  @override
  Future<void> scheduleReviewReminders(
    List<PlannedNotification> plan, {
    bool sound = true,
    bool vibration = true,
  }) async {
    plans.add(plan);
    await release.future;
    pending = [for (final n in plan) n.id];
  }
}
