import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:mesk/app/providers.dart';
import 'package:mesk/data/backup.dart';
import 'package:mesk/data/db.dart';
import 'package:mesk/data/entries_repo.dart';
import 'package:mesk/data/exam_repos.dart';
import 'package:mesk/data/kv_repo.dart';
import 'package:mesk/data/log_pipeline.dart';
import 'package:mesk/data/money_repos.dart';
import 'package:mesk/data/skills_repo.dart';
import 'package:mesk/domain/day.dart';
import 'package:mesk/domain/exam/exam_models.dart';
import 'package:mesk/domain/exam/exam_template.dart';
import 'package:mesk/domain/finance/money.dart';
import 'package:mesk/domain/format.dart';
import 'package:mesk/domain/models.dart';
import 'package:mesk/domain/timer_machine.dart';
import 'package:mesk/features/focus/timer_controller.dart';
import 'package:mesk/features/settings/backup_actions.dart';
import 'package:mesk/features/settings/settings_screen.dart';
import 'package:mesk/services/notifications.dart';

import '../support/app_harness.dart';
import '../support/demo_data.dart';
import '../support/golden.dart';
import '../support/mockup.dart';

/// Records what would have been shared.
class _FakeShare implements ShareAdapter {
  _FakeShare({this.fail = false, this.status = ShareResultStatus.success});

  final bool fail;
  final ShareResultStatus status;
  final List<(String name, String content)> shared = [];

  @override
  Future<ShareResult> shareJsonFile(String fileName, String content) async {
    if (fail) throw StateError('share failed');
    shared.add((fileName, content));
    return ShareResult('', status);
  }
}

/// Keeps the safety copy in memory; [fail] makes staging it throw.
class _FakeSafetyCopy implements SafetyCopyStore {
  _FakeSafetyCopy({this.fail = false, this.content});

  final bool fail;

  /// The committed safety copy.
  String? content;
  String? _staged;
  final List<String> written = [];

  @override
  Future<String?> readSafetyCopy() async => content;

  @override
  Future<void> stageSafetyCopy(String text) async {
    if (fail) throw StateError('disk full');
    _staged = text;
  }

  @override
  Future<void> commitStagedSafetyCopy() async {
    content = _staged;
    written.add(_staged!);
  }
}

class _FakePicker implements BackupFilePicker {
  _FakePicker(this.content);

  final String? content;

  @override
  Future<String?> pickBackupJson() async => content;
}

/// Counts how often the habit-derived data was re-evaluated.
class _CountingPipeline extends LogPipeline {
  _CountingPipeline(super.db, super.clock);

  int habitChanges = 0;

  @override
  Future<PipelineResult> afterHabitChange() {
    habitChanges++;
    return super.afterHabitChange();
  }
}

/// The page is a lazy list; a tall screen builds all of it.
Future<void> _showWholePage(WidgetTester t) async {
  t.view.physicalSize = const Size(780, 5000);
  await t.pumpAndSettle();
}

Future<void> _pump(
  WidgetTester t,
  MeskDb db, {
  _FakeShare? share,
  _FakeSafetyCopy? safetyCopy,
  String? picked,
  FakeNotificationService? notifications,
  LogPipeline? pipeline,
}) async {
  setPhoneView(t);
  await pumpMeskApp(
    t,
    db,
    '/ayarlar',
    notifications: notifications,
    pipeline: pipeline,
    overrides: [
      shareAdapterProvider.overrideWithValue(share ?? _FakeShare()),
      safetyCopyStoreProvider.overrideWithValue(
        safetyCopy ?? _FakeSafetyCopy(),
      ),
      backupFilePickerProvider.overrideWithValue(_FakePicker(picked)),
    ],
  );
}

/// Scrolls [f] into view, then taps it (unlike `tapVisible`, the scroll
/// settles before the tap).
Future<void> _tap(WidgetTester t, Finder f) async {
  await t.scrollUntilVisible(f, 200, scrollable: find.byType(Scrollable).first);
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

Future<T> _db<T>(WidgetTester t, Future<T> Function() f) async =>
    (await t.runAsync(f)) as T;

Future<AppSettings> _settings(WidgetTester t, MeskDb db) =>
    _db(t, () => KvRepo(db).settings());

Future<String> _emptyBackup(WidgetTester t) => _db(t, () async {
  final other = await MeskDb.openMemory();
  await KvRepo(other).saveSettings(const AppSettings(onboarded: true));
  final json = await exportBackup(other, DateTime.utc(2026, 11, 1));
  await other.close();
  return json;
});

/// A backup of the demo data, made at [at].
Future<String> _demoBackup(WidgetTester t, DateTime at) => _db(t, () async {
  final other = await MeskDb.openMemory();
  await seedDemo(other);
  final json = await exportBackup(other, at);
  await other.close();
  return json;
});

/// A backup holding a single skill, made at 2026-11-01.
Future<String> _oneSkillBackup(WidgetTester t) => _db(t, () async {
  final other = await MeskDb.openMemory();
  await KvRepo(other).saveSettings(const AppSettings(onboarded: true));
  await SkillsRepo(other).put(mockupSkillsAndLevels().$1.first);
  final json = await exportBackup(other, DateTime.utc(2026, 11, 1));
  await other.close();
  return json;
});

/// A backup holding only Kese data (no skills, entries or habits): set up
/// on 1 Nov with one 2.400 ₺ record and a Kira due on the 5th of every
/// month that has not been booked yet.
Future<String> _keseOnlyBackup(WidgetTester t) => _db(t, () async {
  final other = await MeskDb.openMemory();
  await KvRepo(other).saveSettings(const AppSettings(onboarded: true));
  const nov1 = LocalDay(2026, 11, 1);
  await MoneyMetaRepo(other).putSettings(
    const KeseSettings(netSalaryKurus: 4500000, payday: 15, setupDay: nov1),
  );
  await MoneyRecordsRepo(other).put(
    MoneyRecord(
      id: 'kulaklik',
      kind: MoneyKind.expense,
      amountKurus: 240000,
      day: nov1,
      expenseCategory: ExpenseCategory.keyif,
      createdAt: DateTime.utc(2026, 11, 1, 9),
    ),
  );
  await RecurringRepo(other).put(
    const RecurringPayment(
      id: 'kira',
      name: 'Kira',
      amountKurus: 1500000,
      category: ExpenseCategory.sabit,
      dayOfMonth: 5,
      createdDay: nov1,
    ),
  );
  final json = await exportBackup(other, DateTime.utc(2026, 11, 1));
  await other.close();
  return json;
});

/// A backup holding only Sınav data: exam mode set up, one deneme and two
/// question logs.
Future<String> _examOnlyBackup(WidgetTester t) => _db(t, () async {
  final other = await MeskDb.openMemory();
  await KvRepo(other).saveSettings(const AppSettings(onboarded: true));
  await ExamMetaRepo(other).putSettings(ExamSettings(enabled: true));
  await MockExamsRepo(other).put(
    MockExam(
      id: 'd1',
      type: ExamTestType.brans,
      day: const LocalDay(2026, 11, 1),
      sections: const [],
      course: ExamCourse.tarih,
      result: const CourseResult(questions: 20, correct: 12, wrong: 4),
      createdAt: DateTime.utc(2026, 11, 1, 9),
    ),
  );
  for (final id in ['q1', 'q2']) {
    await QuestionLogsRepo(other).put(
      QuestionLog(
        id: id,
        day: const LocalDay(2026, 11, 1),
        course: ExamCourse.tarih,
        solved: 10,
        createdAt: DateTime.utc(2026, 11, 1, 9),
      ),
    );
  }
  final json = await exportBackup(other, DateTime.utc(2026, 11, 1));
  await other.close();
  return json;
});

/// [json] without the three Sınav stores, as a backup made before Sınav.
String _withoutExam(String json) {
  final root = jsonDecode(json) as Map<String, Object?>;
  final data = Map<String, Object?>.from(root['data']! as Map)
    ..removeWhere(
      (k, _) => const {'examMeta', 'mockExams', 'questionLogs'}.contains(k),
    );
  return jsonEncode({...root, 'data': data});
}

/// [json] without the five Kese stores, as a backup made before Kese.
String _withoutKese(String json) {
  final root = jsonDecode(json) as Map<String, Object?>;
  final data = Map<String, Object?>.from(root['data']! as Map)
    ..removeWhere(
      (k, _) => const {
        'moneyRecords',
        'recurring',
        'moneyGoals',
        'teraziItems',
        'moneyMeta',
      }.contains(k),
    );
  return jsonEncode({...root, 'data': data});
}

class _FailingRecompute extends LogPipeline {
  _FailingRecompute(super.db, super.clock);

  @override
  Future<void> recomputeAll() => throw StateError('recompute failed');
}

/// The demo data with a free-mode session running on Okuma.
Future<MeskDb> _dbWithTimer(WidgetTester t) => openTestDb(
  t,
  seed: (db) async {
    await seedDemo(db);
    await KvRepo(db).saveTimer(
      TimerMachine.start(
        mode: TimerMode.free,
        skillId: 'okuma',
        now: demoClock().nowUtc().subtract(const Duration(minutes: 20)),
      ),
    );
  },
);

void main() {
  group('sections', () {
    testWidgets('shows every section with the current values', (t) async {
      final db = await openTestDb(t);
      await _pump(t, db);
      await _showWholePage(t);
      expect(find.text('Ayarlar'), findsWidgets);
      expect(find.text('Pomodoro setleri'), findsOneWidget);
      expect(find.text('%10'), findsOneWidget);
      expect(find.text('Yeni kayıtlardan itibaren geçerli.'), findsOneWidget);
      expect(
        find.text('Son yedek: 3 gün önce', skipOffstage: false),
        findsOneWidget,
      );
      for (final label in [
        trUpper('Günün başlangıcı'),
        trUpper('Bağ bonusu'),
        trUpper('Yedekleme'),
        trUpper('Hakkında'),
        'Ses',
        'Titreşim',
        'Deneme bildirimi (10 sn)',
        'Yedek al',
        'Yedekten geri yükle',
        'Meşk',
        'Sürüm $appVersion ($appBuild)',
      ]) {
        expect(
          find.text(label, skipOffstage: false),
          findsWidgets,
          reason: label,
        );
      }
    });

    test('this release is 0.8.0 (build 8)', () {
      expect(appVersion, '0.8.0');
      expect(appBuild, '8');
      // The build that ships it carries the same numbers.
      expect(
        File('pubspec.yaml').readAsStringSync(),
        contains('\nversion: 0.8.0+8\n'),
      );
      expect(File('README.md').readAsStringSync(), contains('(0.8.0)'));
    });

    testWidgets('Pomodoro setleri opens the presets page', (t) async {
      final db = await openTestDb(t);
      await _pump(t, db);
      await t.tap(find.text('Pomodoro setleri'));
      await t.pumpAndSettle();
      expect(currentLocation(t), '/ayarlar/setler');
    });

    testWidgets('no backup yet', (t) async {
      final db = await openTestDb(
        t,
        seed: (db) async {
          await seedDemo(db);
          final kv = KvRepo(db);
          await kv.saveSettings(
            (await kv.settings()).copyWith(lastBackupAt: null),
          );
        },
      );
      await _pump(t, db);
      await _showWholePage(t);
      expect(find.text('Henüz yedek yok', skipOffstage: false), findsOneWidget);
    });

    testWidgets('sound and vibration switches are saved', (t) async {
      final db = await openTestDb(t);
      await _pump(t, db);
      await _tap(t, find.byKey(const ValueKey('switch-sound')));
      await _tap(t, find.byKey(const ValueKey('switch-vibration')));
      final s = await _settings(t, db);
      expect(s.sound, isFalse);
      expect(s.vibration, isFalse);
    });

    testWidgets('sound and vibration changes re-plan habit reminders', (
      t,
    ) async {
      final db = await openTestDb(t);
      final n = FakeNotificationService();
      await _pump(t, db, notifications: n);
      int plans() => n.calls.where((c) => c == 'scheduleHabitReminders').length;
      final before = plans();
      await _tap(t, find.byKey(const ValueKey('switch-sound')));
      expect(plans(), before + 1);
      await _tap(t, find.byKey(const ValueKey('switch-vibration')));
      expect(plans(), before + 2);
    });

    testWidgets('healthy notification status shows both rows as open', (
      t,
    ) async {
      final db = await openTestDb(t);
      await _pump(t, db);
      expect(find.text('Bildirimler açık'), findsOneWidget);
      expect(find.text('Tam zamanlı bildirim açık'), findsOneWidget);
      expect(find.byKey(const ValueKey('fix-notifications')), findsNothing);
      expect(find.byKey(const ValueKey('fix-exact-alarms')), findsNothing);
      expect(find.textContaining('Asla uyutulmayan uygulamalar'), findsOne);
    });

    testWidgets('disabled notifications can be asked for again', (t) async {
      final db = await openTestDb(t);
      final n = FakeNotificationService(permissionGranted: false)
        ..currentStatus = const NotificationStatus(
          available: true,
          notificationsEnabled: false,
          exactAlarmsAllowed: true,
        );
      await _pump(t, db, notifications: n);
      expect(find.text('Bildirimler kapalı'), findsOneWidget);
      await _tap(t, find.byKey(const ValueKey('fix-notifications')));
      expect(n.calls, contains('requestPermission'));

      // Denied: the system dialog will not show again, so the app's own
      // notification settings page opens.
      expect(n.calls, contains('openNotificationSettings'));

      n.permissionGranted = true;
      n.currentStatus = NotificationStatus.healthy;
      n.calls.clear();
      await _tap(t, find.byKey(const ValueKey('fix-notifications')));
      expect(find.text('Bildirimler açık'), findsOneWidget);
      expect(n.calls, isNot(contains('openNotificationSettings')));
    });

    testWidgets('a failed schedule is shown with a way out', (t) async {
      final db = await openTestDb(t);
      final n = FakeNotificationService()
        ..currentStatus = const NotificationStatus(
          available: true,
          notificationsEnabled: true,
          exactAlarmsAllowed: true,
          schedulingFailed: true,
        );
      await _pump(t, db, notifications: n);
      expect(find.text('Bildirim kurulamadı'), findsOneWidget);
      await _tap(t, find.byKey(const ValueKey('fix-scheduling')));
      expect(n.calls, contains('openNotificationSettings'));
    });

    testWidgets('a habit reminder failure is named as such', (t) async {
      final db = await openTestDb(t);
      final n = FakeNotificationService()
        ..currentStatus = const NotificationStatus(
          available: true,
          notificationsEnabled: true,
          exactAlarmsAllowed: true,
          habitRemindersFailed: true,
        );
      await _pump(t, db, notifications: n);
      expect(find.text('Bildirim kurulamadı'), findsNothing);
      expect(find.text('Alışkanlık hatırlatmaları kurulamadı'), findsOneWidget);
      await _tap(t, find.byKey(const ValueKey('fix-habit-reminders')));
      expect(n.calls, contains('openNotificationSettings'));
    });

    testWidgets('a failed test notification shows its row right away', (
      t,
    ) async {
      final db = await openTestDb(t);
      final n = FakeNotificationService()..testResult = false;
      await _pump(t, db, notifications: n);
      expect(find.text('Bildirim kurulamadı'), findsNothing);
      // The service records the failure; the screen reads it again.
      n.currentStatus = const NotificationStatus(
        available: true,
        notificationsEnabled: true,
        exactAlarmsAllowed: true,
        schedulingFailed: true,
      );
      await _tap(t, find.byKey(const ValueKey('test-notification')));
      expect(find.text('Bildirim kurulamadı'), findsOneWidget);
    });

    testWidgets('iPhone: no exact-alarm row and no Samsung tip', (t) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      try {
        final db = await openTestDb(t);
        await _pump(t, db);
        expect(find.text('Bildirimler açık'), findsOneWidget);
        expect(find.textContaining('Tam zamanlı'), findsNothing);
        expect(find.textContaining('Samsung'), findsNothing);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('inexact alarms: warning and a link to the settings', (
      t,
    ) async {
      final db = await openTestDb(t);
      final n = FakeNotificationService()
        ..currentStatus = const NotificationStatus(
          available: true,
          notificationsEnabled: true,
          exactAlarmsAllowed: false,
        );
      await _pump(t, db, notifications: n);
      expect(
        find.text('Tam zamanlı bildirim kapalı, bildirimler gecikebilir'),
        findsOneWidget,
      );
      await _tap(t, find.byKey(const ValueKey('fix-exact-alarms')));
      expect(n.calls, contains('openExactAlarmSettings'));
    });

    testWidgets('status is read again when the app resumes', (t) async {
      final db = await openTestDb(t);
      final n = FakeNotificationService()
        ..currentStatus = const NotificationStatus(
          available: true,
          notificationsEnabled: true,
          exactAlarmsAllowed: false,
        );
      await _pump(t, db, notifications: n);
      expect(find.byKey(const ValueKey('fix-exact-alarms')), findsOneWidget);

      n.currentStatus = NotificationStatus.healthy;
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
      expect(find.byKey(const ValueKey('fix-exact-alarms')), findsNothing);
      expect(find.text('Tam zamanlı bildirim açık'), findsOneWidget);
    });

    testWidgets('unavailable notifications show no fix actions', (t) async {
      final db = await openTestDb(t);
      final n = FakeNotificationService()
        ..currentStatus = NotificationStatus.unavailable;
      await _pump(t, db, notifications: n);
      expect(find.byKey(const ValueKey('fix-notifications')), findsNothing);
      expect(find.byKey(const ValueKey('test-notification')), findsNothing);
    });

    testWidgets('test notification failure says so', (t) async {
      final db = await openTestDb(t);
      final n = FakeNotificationService()..testResult = false;
      await _pump(t, db, notifications: n);
      await _tap(t, find.byKey(const ValueKey('test-notification')));
      expect(
        find.text(
          'Deneme bildirimi kurulamadı. Bildirimlerin açık olduğundan emin ol.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('test notification is scheduled and confirmed', (t) async {
      final db = await openTestDb(t);
      final n = FakeNotificationService();
      await _pump(t, db, notifications: n);
      await _tap(t, find.byKey(const ValueKey('test-notification')));
      expect(n.calls, contains('scheduleTest'));
      expect(find.text('Deneme bildirimi 10 saniye içinde gelecek.'), findsOne);
    });

    testWidgets('licenses page opens', (t) async {
      final db = await openTestDb(t);
      await _pump(t, db);
      await _tap(t, find.text('Lisanslar'));
      expect(find.byType(LicensePage), findsOneWidget);
    });
  });

  group('review reminder rows', () {
    Future<MeskDb> seeded(WidgetTester t, ExamSettings? settings) => openTestDb(
      t,
      seed: (db) async {
        await seedDemo(db);
        if (settings != null) await ExamMetaRepo(db).putSettings(settings);
      },
    );

    Future<ExamSettings> stored(WidgetTester t, MeskDb db) async =>
        (await _db<ExamSettings?>(t, () => ExamMetaRepo(db).settings()))!;

    testWidgets('the switch saves reviewRemindersOn', (t) async {
      final db = await seeded(t, ExamSettings(enabled: true));
      await _pump(t, db);
      await _tap(t, find.byKey(const ValueKey('switch-review-reminder')));
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await t.pumpAndSettle();
      expect((await stored(t, db)).reviewRemindersOn, isFalse);
    });

    testWidgets('turning it on asks for the permission when missing', (
      t,
    ) async {
      final db = await seeded(
        t,
        ExamSettings(enabled: true, reviewRemindersOn: false),
      );
      final fake = FakeNotificationService(permissionGranted: false)
        ..currentStatus = const NotificationStatus(
          available: true,
          notificationsEnabled: false,
          exactAlarmsAllowed: true,
        );
      await _pump(t, db, notifications: fake);
      await _tap(t, find.byKey(const ValueKey('switch-review-reminder')));
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await t.pumpAndSettle();
      expect((await stored(t, db)).reviewRemindersOn, isTrue);
      expect(fake.calls, contains('requestPermission'));
    });

    testWidgets('the time row shows 20:00 and saves the picked time', (
      t,
    ) async {
      final db = await seeded(t, ExamSettings(enabled: true));
      await _pump(t, db);
      await t.scrollUntilVisible(
        find.byKey(const ValueKey('review-time')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('review-time')),
          matching: find.text('20:00'),
        ),
        findsOneWidget,
      );
      await _tap(t, find.byKey(const ValueKey('review-time')));
      await t.tap(find.byIcon(Icons.keyboard_outlined));
      await t.pumpAndSettle();
      final fields = find.byType(TextField);
      await t.enterText(fields.at(0), '07');
      await t.enterText(fields.at(1), '30');
      await t.tap(find.text('Tamam'));
      await t.pumpAndSettle();
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await t.pumpAndSettle();
      expect((await stored(t, db)).reviewReminderMinute, 450);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('review-time')),
          matching: find.text('07:30'),
        ),
        findsOneWidget,
      );
    });

    for (final (name, settings) in [
      ('exam mode is off', ExamSettings(reviewRemindersOn: true)),
      ('there is no exam setup', null),
    ]) {
      testWidgets('the rows are disabled when $name', (t) async {
        final db = await seeded(t, settings);
        await _pump(t, db);
        await _tap(t, find.byKey(const ValueKey('review-time')));
        expect(find.byType(TimePickerDialog), findsNothing);
        await _tap(t, find.byKey(const ValueKey('switch-review-reminder')));
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await t.pumpAndSettle();
        expect(
          (await _db<ExamSettings?>(
            t,
            () => ExamMetaRepo(db).settings(),
          ))?.reviewRemindersOn,
          settings?.reviewRemindersOn,
        );
        final opacity = t.widget<Opacity>(
          find
              .ancestor(
                of: find.byKey(const ValueKey('review-time')),
                matching: find.byType(Opacity),
              )
              .first,
        );
        expect(opacity.opacity, lessThan(1));
      });
    }
  });

  group('rates', () {
    testWidgets('bonus rate change applies only to new entries', (t) async {
      final db = await openTestDb(t);
      await _pump(t, db);
      final oldAwards = await _db(t, () => AwardsRepo(db).all());
      expect(oldAwards.map((a) => a.rateBp).toSet(), {1000});

      final slider = t.widget<Slider>(find.byType(Slider));
      expect(slider.min, 0);
      expect(slider.max, 25);
      expect(slider.divisions, 25);
      slider.onChanged!(20);
      slider.onChangeEnd!(20);
      await t.pumpAndSettle();
      expect(find.text('%20'), findsOneWidget);
      expect((await _settings(t, db)).bonusRateBp, 2000);
      // Existing awards keep the rate they were written with.
      expect(await _db(t, () => AwardsRepo(db).all()), oldAwards);

      // A new entry earns the bonus at the new rate.
      final now = DateTime.utc(2026, 11, 21, 17);
      await _db(
        t,
        () => t
            .container()
            .read(pipelineProvider)
            .saveEntry(
              TimeEntry(
                id: 'yeni-okuma',
                skillId: 'okuma',
                startedAt: now,
                endedAt: now.add(const Duration(hours: 1)),
                offsetMinutes: 180,
                seconds: 3600,
                source: EntrySource.manual,
                pomodoros: 0,
              ),
            ),
      );
      final fresh = (await _db(
        t,
        () => AwardsRepo(db).all(),
      )).where((a) => a.entryId == 'yeni-okuma').toList();
      expect(fresh, isNotEmpty);
      expect(fresh.every((a) => a.rateBp == 2000), isTrue);
    });

    testWidgets('day start offers 00:00 to 06:00 and re-runs streaks', (
      t,
    ) async {
      final db = await openTestDb(t);
      final pipeline = _CountingPipeline(db, demoClock());
      await _pump(t, db, pipeline: pipeline);
      for (var h = 0; h <= 6; h++) {
        expect(
          find.byKey(ValueKey('daystart-$h'), skipOffstage: false),
          findsOneWidget,
        );
      }
      expect(find.text('06:00', skipOffstage: false), findsOneWidget);
      expect(find.text('07:00', skipOffstage: false), findsNothing);

      await _tap(t, find.byKey(const ValueKey('daystart-4')));
      expect((await _settings(t, db)).dayStartHour, 4);
      expect(t.container().read(settingsProvider).value!.dayStartHour, 4);
      expect(pipeline.habitChanges, 1);
    });
  });

  group('backup', () {
    testWidgets('export sets lastBackupAt', (t) async {
      final db = await openTestDb(t);
      final share = _FakeShare();
      await _pump(t, db, share: share);
      await _tap(t, find.text('Yedek al'));
      expect(share.shared, hasLength(1));
      expect(share.shared.single.$1, 'mesk-yedek-2026-11-21.json');
      expect(share.shared.single.$2, contains('"format":"mesk-backup"'));
      expect((await _settings(t, db)).lastBackupAt, demoClock().nowUtc());
      expect(find.text('Son yedek: 0 gün önce'), findsOneWidget);
    });

    testWidgets('failed share leaves lastBackupAt alone and says so', (
      t,
    ) async {
      final db = await openTestDb(t);
      final before = (await _settings(t, db)).lastBackupAt;
      await _pump(t, db, share: _FakeShare(fail: true));
      await _tap(t, find.text('Yedek al'));
      expect((await _settings(t, db)).lastBackupAt, before);
      expect(find.text('Yedek alınamadı, tekrar dene.'), findsOneWidget);
    });

    testWidgets('import error shows Turkish message and keeps data', (t) async {
      final db = await openTestDb(t);
      final skillsBefore = await _db(t, () => SkillsRepo(db).all());
      await _pump(t, db, picked: 'bu bir yedek değil');
      await _tap(t, find.text('Yedekten geri yükle'));
      // The file is rejected before the confirmation is shown.
      expect(find.text('Geri yükle'), findsNothing);
      expect(find.text('Yedek dosyası okunamadı.'), findsOneWidget);
      await t.tap(find.text('Tamam'));
      await t.pumpAndSettle();
      expect(await _db(t, () => SkillsRepo(db).all()), skillsBefore);
      expect(find.text('Yedek geri yüklendi.'), findsNothing);
    });

    testWidgets('cancelling the confirmation keeps data', (t) async {
      final db = await openTestDb(t);
      final json = await _emptyBackup(t);
      await _pump(t, db, picked: json);
      await _tap(t, find.text('Yedekten geri yükle'));
      await t.tap(find.text('Vazgeç'));
      await t.pumpAndSettle();
      expect(await _db(t, () => SkillsRepo(db).all()), isNotEmpty);
    });

    testWidgets('no file picked does nothing', (t) async {
      final db = await openTestDb(t);
      await _pump(t, db, picked: null);
      await _tap(t, find.text('Yedekten geri yükle'));
      expect(find.text('Geri yükle'), findsNothing);
      expect(await _db(t, () => SkillsRepo(db).all()), isNotEmpty);
    });

    testWidgets('import replaces data, reschedules reminders, shows snackbar', (
      t,
    ) async {
      final db = await openTestDb(t);
      final json = await _emptyBackup(t);
      final n = FakeNotificationService();
      await _pump(t, db, picked: json, notifications: n);
      await _tap(t, find.text('Yedekten geri yükle'));
      await t.tap(find.text('Geri yükle'));
      await t.pumpAndSettle();

      expect(await _db(t, () => SkillsRepo(db).all()), isEmpty);
      expect(await _db(t, () => EntriesRepo(db).all()), isEmpty);
      expect(n.calls, contains('scheduleHabitReminders'));
      expect(find.textContaining('Yedek geri yüklendi.'), findsOneWidget);
    });

    testWidgets('a dismissed share sheet does not count as a backup', (
      t,
    ) async {
      final db = await openTestDb(t);
      final before = (await _settings(t, db)).lastBackupAt;
      final share = _FakeShare(status: ShareResultStatus.dismissed);
      await _pump(t, db, share: share);
      await _tap(t, find.text('Yedek al'));
      expect(share.shared, hasLength(1));
      expect((await _settings(t, db)).lastBackupAt, before);
      expect(find.text('Son yedek: 3 gün önce'), findsOneWidget);
    });

    testWidgets('an unknown share result still counts (Android)', (t) async {
      final db = await openTestDb(t);
      await _pump(
        t,
        db,
        share: _FakeShare(status: ShareResultStatus.unavailable),
      );
      await _tap(t, find.text('Yedek al'));
      expect((await _settings(t, db)).lastBackupAt, demoClock().nowUtc());
    });

    testWidgets('the confirmation shows the backup date and counts', (t) async {
      final db = await openTestDb(t);
      final json = await _demoBackup(t, DateTime.utc(2026, 11, 1, 10));
      final s = inspectBackup(json);
      await _pump(t, db, picked: json);
      await _tap(t, find.text('Yedekten geri yükle'));
      expect(
        find.text(
          '1 Kasım 2026 tarihli yedek: ${formatCount(s.skills)} yetenek, '
          '${formatCount(s.entries)} kayıt, ${formatCount(s.habits)} alışkanlık.',
        ),
        findsOneWidget,
      );
      expect(s.skills, greaterThan(0));
      expect(find.textContaining('çalışan zamanlayıcı'), findsNothing);
      expect(find.textContaining('kopyası uygulama klasörüne'), findsOneWidget);
    });

    testWidgets('the confirmation warns about a running session', (t) async {
      final db = await _dbWithTimer(t);
      await _pump(t, db, picked: await _emptyBackup(t));
      await _tap(t, find.text('Yedekten geri yükle'));
      expect(
        find.text('Şu an çalışan zamanlayıcı oturumu da sona erecek.'),
        findsOneWidget,
      );
    });

    testWidgets('restore saves a safety copy of the current data first', (
      t,
    ) async {
      final db = await openTestDb(t);
      final copy = _FakeSafetyCopy();
      final skillsBefore = await _db(t, () => SkillsRepo(db).all());
      await _pump(t, db, picked: await _emptyBackup(t), safetyCopy: copy);
      await _tap(t, find.text('Yedekten geri yükle'));
      await t.tap(find.text('Geri yükle'));
      await t.pumpAndSettle();

      expect(await _db(t, () => SkillsRepo(db).all()), isEmpty);
      expect(copy.written, hasLength(1));
      final saved = inspectBackup(copy.written.single);
      expect(saved.skills, skillsBefore.length);
      expect(
        find.text(
          'Yedek geri yüklendi. Önceki verilerinin kopyası uygulama '
          'klasörüne kaydedildi.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('no restore when the safety copy cannot be written', (t) async {
      final db = await openTestDb(t);
      final skillsBefore = await _db(t, () => SkillsRepo(db).all());
      await _pump(
        t,
        db,
        picked: await _emptyBackup(t),
        safetyCopy: _FakeSafetyCopy(fail: true),
      );
      await _tap(t, find.text('Yedekten geri yükle'));
      await t.tap(find.text('Geri yükle'));
      await t.pumpAndSettle();
      expect(await _db(t, () => SkillsRepo(db).all()), skillsBefore);
      expect(find.textContaining('geri yükleme yapılmadı'), findsOneWidget);
    });

    testWidgets('a restored backup counts as a backup of its own date', (
      t,
    ) async {
      final db = await openTestDb(t);
      final json = await _emptyBackup(t); // exportedAt 2026-11-01
      await _pump(t, db, picked: json);
      await _tap(t, find.text('Yedekten geri yükle'));
      await t.tap(find.text('Geri yükle'));
      await t.pumpAndSettle();
      expect((await _settings(t, db)).lastBackupAt, DateTime.utc(2026, 11, 1));
      expect(find.text('Son yedek: 20 gün önce'), findsOneWidget);
    });

    testWidgets('restore ends a running session', (t) async {
      final db = await _dbWithTimer(t);
      await _pump(t, db, picked: await _emptyBackup(t));
      await _tap(t, find.text('Yedekten geri yükle'));
      await t.tap(find.text('Geri yükle'));
      await t.pumpAndSettle();
      expect(
        t.container().read(timerControllerProvider).status,
        TimerStatus.idle,
      );
    });

    testWidgets('a failure after the data was replaced says so', (t) async {
      final db = await openTestDb(t);
      await _pump(
        t,
        db,
        picked: await _emptyBackup(t),
        pipeline: _FailingRecompute(db, demoClock()),
      );
      await _tap(t, find.text('Yedekten geri yükle'));
      await t.tap(find.text('Geri yükle'));
      await t.pumpAndSettle();
      expect(await _db(t, () => SkillsRepo(db).all()), isEmpty);
      expect(find.textContaining('Yedek yüklendi ama'), findsOneWidget);
      expect(find.text('Yedek geri yüklenemedi, tekrar dene.'), findsNothing);
    });

    testWidgets('no undo action without a safety copy', (t) async {
      final db = await openTestDb(t);
      await _pump(t, db);
      expect(
        find.text('Geri yüklemeden önceki veriye dön', skipOffstage: false),
        findsNothing,
      );
    });

    testWidgets('no undo action when the safety copy holds no data', (t) async {
      final db = await openTestDb(t);
      await _pump(
        t,
        db,
        safetyCopy: _FakeSafetyCopy(content: await _emptyBackup(t)),
      );
      expect(
        find.text('Geri yüklemeden önceki veriye dön', skipOffstage: false),
        findsNothing,
      );
    });

    testWidgets('undo leaves lastBackupAt alone', (t) async {
      final db = await openTestDb(t);
      final old = await _demoBackup(t, DateTime.utc(2026, 11, 1, 10));
      await _pump(t, db, safetyCopy: _FakeSafetyCopy(content: old));
      final before = (await _settings(t, db)).lastBackupAt;
      expect(before, isNotNull);
      await _tap(t, find.text('Geri yüklemeden önceki veriye dön'));
      await t.tap(find.text('Geri yükle'));
      await t.pumpAndSettle();
      expect(find.textContaining('Önceki veriye dönüldü'), findsOneWidget);
      expect((await _settings(t, db)).lastBackupAt, before);
    });

    testWidgets('undo restores the safety copy and swaps it with today', (
      t,
    ) async {
      final db = await openTestDb(t);
      final before = await _db(t, () => SkillsRepo(db).all());
      final old = await _demoBackup(t, DateTime.utc(2026, 11, 1, 10));
      final oldSummary = inspectBackup(old);
      final copy = _FakeSafetyCopy(content: old);
      await _pump(t, db, safetyCopy: copy);

      expect(
        find.text('1 Kasım 2026 tarihli kopya', skipOffstage: false),
        findsOneWidget,
      );
      await _tap(t, find.text('Geri yüklemeden önceki veriye dön'));
      expect(
        find.textContaining(
          '1 Kasım 2026 tarihli yedek: ${formatCount(oldSummary.skills)} yetenek',
        ),
        findsOneWidget,
      );
      await t.tap(find.text('Geri yükle'));
      await t.pumpAndSettle();

      expect(await _db(t, () => SkillsRepo(db).all()), before);
      // The copy now holds the data from before the undo, not the copy itself.
      expect(copy.written, hasLength(1));
      expect(copy.content, isNot(old));
      expect(find.textContaining('Yedek geri yüklendi.'), findsNothing);
      expect(find.textContaining('Önceki veriye dönüldü'), findsOneWidget);
    });

    testWidgets('undo twice brings back the data from before the first', (
      t,
    ) async {
      final db = await openTestDb(t);
      final smallCopy = await _oneSkillBackup(t);
      final copy = _FakeSafetyCopy(content: smallCopy);
      final demoSkills = await _db(t, () => SkillsRepo(db).all());
      await _pump(t, db, safetyCopy: copy);
      for (final expectSkills in [false, true]) {
        await _tap(t, find.text('Geri yüklemeden önceki veriye dön'));
        await t.tap(find.text('Geri yükle'));
        await t.pumpAndSettle();
        final now = await _db(t, () => SkillsRepo(db).all());
        expect(now.length, expectSkills ? demoSkills.length : 1);
        if (expectSkills) expect(now, demoSkills);
      }
    });

    testWidgets('the confirmation says Kese is kept for a backup made '
        'before Kese', (t) async {
      final db = await openTestDb(t);
      await _pump(t, db, picked: _withoutKese(await _emptyBackup(t)));
      await _tap(t, find.text('Yedekten geri yükle'));
      expect(find.text('Kese verilerin korunur.'), findsOneWidget);
      expect(find.textContaining('Kese:'), findsNothing);
    });

    testWidgets("the confirmation names the backup's Kese record count", (
      t,
    ) async {
      t.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      final db = await _dbWithTimer(t);
      await _pump(t, db, picked: await _keseOnlyBackup(t));
      await _tap(t, find.text('Yedekten geri yükle'));
      expect(
        find.text('Kese: 1 kayıt (mevcut Kese bununla değişir).'),
        findsOneWidget,
      );
      // Every line fits at text scale 1.3 on 390 px.
      expect(t.takeException(), isNull);
      expect(find.text('Kese verilerin korunur.'), findsNothing);
    });

    // Made after Kese came but before it was set up: it empties Kese.
    testWidgets('a backup with empty Kese stores says Kese: 0 kayıt', (
      t,
    ) async {
      final db = await openTestDb(t);
      await _pump(t, db, picked: await _emptyBackup(t));
      await _tap(t, find.text('Yedekten geri yükle'));
      expect(
        find.text('Kese: 0 kayıt (mevcut Kese bununla değişir).'),
        findsOneWidget,
      );
    });

    testWidgets('the confirmation says Sınav is kept for a backup made '
        'before Sınav', (t) async {
      final db = await openTestDb(t);
      await _pump(t, db, picked: _withoutExam(await _emptyBackup(t)));
      await _tap(t, find.text('Yedekten geri yükle'));
      expect(find.text('Sınav verilerin korunur.'), findsOneWidget);
      expect(find.textContaining('Sınav:'), findsNothing);
    });

    testWidgets("the confirmation names the backup's Sınav counts", (t) async {
      t.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      final db = await _dbWithTimer(t);
      await _pump(t, db, picked: await _examOnlyBackup(t));
      await _tap(t, find.text('Yedekten geri yükle'));
      expect(
        find.text(
          'Sınav: 1 deneme, 2 soru kaydı (mevcut Sınav bununla değişir).',
        ),
        findsOneWidget,
      );
      // Every line fits at text scale 1.3 on 390 px.
      expect(t.takeException(), isNull);
      expect(find.text('Sınav verilerin korunur.'), findsNothing);
    });

    testWidgets('a safety copy holding only Sınav data is offered as undo', (
      t,
    ) async {
      final db = await openTestDb(t);
      await _pump(
        t,
        db,
        safetyCopy: _FakeSafetyCopy(content: await _examOnlyBackup(t)),
      );
      expect(
        find.text('Geri yüklemeden önceki veriye dön', skipOffstage: false),
        findsOneWidget,
      );
    });

    testWidgets('a safety copy holding only Kese data is offered as undo', (
      t,
    ) async {
      final db = await openTestDb(t);
      await _pump(
        t,
        db,
        safetyCopy: _FakeSafetyCopy(content: await _keseOnlyBackup(t)),
      );
      expect(
        find.text('Geri yüklemeden önceki veriye dön', skipOffstage: false),
        findsOneWidget,
      );
    });

    testWidgets('a restore books the recurring payments already due', (
      t,
    ) async {
      final db = await openTestDb(t);
      await _pump(t, db, picked: await _keseOnlyBackup(t));
      await _tap(t, find.text('Yedekten geri yükle'));
      await t.tap(find.text('Geri yükle'));
      await t.pumpAndSettle();
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      final records = await _db(t, () => MoneyRecordsRepo(db).all());
      // Kira of 5 Nov is booked at once, not at the next resume.
      expect(records.where((r) => r.recurringId == 'kira').map((r) => r.day), [
        const LocalDay(2026, 11, 5),
      ]);
      expect(records.map((r) => r.id), contains('kulaklik'));
    });

    testWidgets('about says where the data lives', (t) async {
      final db = await openTestDb(t);
      await _pump(t, db);
      await _showWholePage(t);
      expect(
        find.textContaining(
          'iCloud ya da Google cihaz yedeği',
          skipOffstage: false,
        ),
        findsOneWidget,
      );
    });
  });

  group('goldens', () {
    testWidgets('settings', (t) async {
      final db = await openTestDb(t);
      await pumpPhone(
        t,
        const SettingsScreen(),
        overrides: appOverrides(db, demoClock()),
      );
      // Tall enough to show the backup and about sections too.
      t.view.physicalSize = const Size(780, 2400);
      await t.pumpAndSettle();
      await expectGolden(t, 'settings');
    }, tags: 'golden');
  });
}
