import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mesk/data/db.dart';
import 'package:mesk/data/habits_repo.dart';
import 'package:mesk/domain/day.dart';
import 'package:mesk/domain/models.dart';
import 'package:mesk/domain/habits.dart';
import 'package:mesk/features/habits/habit_row.dart';
import 'package:mesk/features/habits/habits_screen.dart';

import '../support/app_harness.dart';
import '../support/demo_data.dart';
import '../support/golden.dart';

// The demo clock is Saturday 21 Nov 2026.
Habit _habit(
  String id,
  String name,
  HabitSchedule schedule, {
  DateTime? archivedAt,
}) => Habit(
  id: id,
  name: name,
  kind: HabitKind.simple,
  schedule: schedule,
  createdAt: DateTime.utc(2026, 11, 2),
  archivedAt: archivedAt,
);

Future<void> _seedAll(MeskDb db) async {
  await seedDemo(db);
  final repo = HabitsRepo(db);
  await repo.put(_habit('h-spor', 'Spor', const WeekdaysSchedule({1, 3})));
  await repo.put(
    _habit('h-cmt', 'Cumartesi gezisi', const WeekdaysSchedule({6})),
  );
  await repo.put(_habit('h-yuzme', 'Yüzme', const TimesPerWeekSchedule(3)));
  await repo.put(_habit('h-kitap', 'Kitap', const TimesPerWeekSchedule(2)));
  await repo.toggleCheck('h-yuzme', const LocalDay(2026, 11, 16));
  await repo.toggleCheck('h-kitap', const LocalDay(2026, 11, 21));
  await repo.put(
    _habit(
      'h-eski',
      'Eski alışkanlık',
      const DailySchedule(),
      archivedAt: DateTime.utc(2026, 11, 10),
    ),
  );
}

void main() {
  test('weekly timed habit keeps its minutes in the subtitle', () {
    final habit = Habit(
      id: 'h',
      name: 'Yüzme',
      kind: HabitKind.timed,
      targetMinutes: 30,
      schedule: const TimesPerWeekSchedule(3),
      createdAt: DateTime.utc(2026, 11, 2),
    );
    final t = TodayHabit(
      habit: habit,
      done: false,
      progressSeconds: 1200,
      weekDone: 1,
      weekTarget: 3,
      streak: 0,
    );
    expect(habitSubtitle(t), 'Haftada 3 gün · bu hafta 1/3 · 20 / 30 dk');
  });

  testWidgets('groups every habit and uses the clear labels', (t) async {
    final db = await openTestDb(t, seed: _seedAll);
    await pumpMeskApp(t, db, '/aliskanliklar');

    for (final g in ['Bugün', 'Bu hafta', 'Başka günler', 'Arşiv (1)']) {
      expect(find.text(g), findsWidgets, reason: g);
    }
    // Today: scheduled today, plus a times-per-week habit done today.
    expect(find.text('Tik atmalı · bekliyor'), findsWidgets);
    expect(find.textContaining('Süreli · '), findsOneWidget);
    expect(find.text('Cumartesi gezisi'), findsOneWidget);
    expect(find.text('Kitap'), findsOneWidget);
    expect(find.text('Haftada 2 gün · bu hafta 1/2'), findsOneWidget);
    // This week: not done today, with the remaining count.
    expect(find.text('Yüzme'), findsOneWidget);
    expect(find.text('Haftada 3 gün · 2 kalan'), findsOneWidget);
    // Other days: the weekdays.
    expect(find.text('Spor'), findsOneWidget);
    expect(find.text('Pzt · Çar'), findsOneWidget);
  });

  test('a timed weekly habit in "Bu hafta" keeps its minutes', () {
    final habit = Habit(
      id: 'h',
      name: 'Yüzme',
      kind: HabitKind.timed,
      targetMinutes: 30,
      schedule: const TimesPerWeekSchedule(3),
      createdAt: DateTime.utc(2026, 11, 2),
    );
    final t = TodayHabit(
      habit: habit,
      done: false,
      progressSeconds: 1200,
      weekDone: 1,
      weekTarget: 3,
      streak: 0,
    );
    expect(habitWeekSubtitle(t), 'Haftada 3 gün · 2 kalan · 20 / 30 dk');
  });

  testWidgets('habits are listed in creation order, like on Today', (t) async {
    final db = await openTestDb(
      t,
      seed: (db) async {
        await seedDemo(db);
        final repo = HabitsRepo(db);
        await repo.put(
          Habit(
            id: 'h-a',
            name: 'Sonra eklenen',
            kind: HabitKind.simple,
            schedule: const WeekdaysSchedule({1}),
            createdAt: DateTime.utc(2026, 11, 5),
          ),
        );
        await repo.put(
          Habit(
            id: 'h-b',
            name: 'Önce eklenen',
            kind: HabitKind.simple,
            schedule: const WeekdaysSchedule({1}),
            createdAt: DateTime.utc(2026, 11, 3),
          ),
        );
      },
    );
    await pumpMeskApp(t, db, '/aliskanliklar');
    expect(
      t.getTopLeft(find.text('Önce eklenen')).dy,
      lessThan(t.getTopLeft(find.text('Sonra eklenen')).dy),
    );
  });

  testWidgets('archive is collapsed and shows its count', (t) async {
    final db = await openTestDb(t, seed: _seedAll);
    await pumpMeskApp(t, db, '/aliskanliklar');

    expect(find.text('Arşiv (1)'), findsOneWidget);
    expect(find.text('Eski alışkanlık'), findsNothing);
    await tapVisible(t, find.text('Arşiv (1)'));
    expect(find.text('Eski alışkanlık'), findsOneWidget);
    await tapVisible(t, find.text('Eski alışkanlık'));
    expect(currentLocation(t), '/aliskanlik/h-eski');
  });

  testWidgets('no archive group without archived habits', (t) async {
    final db = await openTestDb(t);
    await pumpMeskApp(t, db, '/aliskanliklar');
    expect(find.textContaining('Arşiv'), findsNothing);
    expect(find.text('Başka günler'), findsNothing);
  });

  testWidgets('empty state guides to the first habit', (t) async {
    final db = await openTestDb(
      t,
      seed: (db) async {
        await seedDemo(db);
        for (final id in ['h-ingilizce', 'h-erken', 'h-sekersiz']) {
          await HabitsRepo(db).deleteWithChecks(id);
        }
      },
    );
    await pumpMeskApp(t, db, '/aliskanliklar');
    expect(find.text('Henüz alışkanlık yok. İlkini ekle.'), findsOneWidget);
    await tapVisible(t, find.text('Yeni alışkanlık').last);
    expect(currentLocation(t), '/aliskanlik/yeni');
  });

  testWidgets('app bar plus and rows navigate', (t) async {
    final db = await openTestDb(t, seed: _seedAll);
    await pumpMeskApp(t, db, '/aliskanliklar');
    await tapVisible(t, find.byTooltip('Yeni alışkanlık'));
    expect(currentLocation(t), '/aliskanlik/yeni');

    await pumpMeskApp(t, db, '/aliskanliklar');
    await tapVisible(t, find.text('Spor'));
    expect(currentLocation(t), '/aliskanlik/h-spor');
  });

  testWidgets('Today "Tümü" opens the screen', (t) async {
    final db = await openTestDb(t);
    await pumpMeskApp(t, db, '/bugun');
    await tapVisible(t, find.byKey(const ValueKey('habits-all')));
    expect(currentLocation(t), '/aliskanliklar');
  });

  testWidgets('habits screen', (t) async {
    final db = await openTestDb(t, seed: _seedAll);
    await pumpPhone(
      t,
      const HabitsScreen(),
      overrides: appOverrides(db, demoClock()),
    );
    await expectGolden(t, 'habits_screen');
  }, tags: 'golden');
}
