import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mesk/data/db.dart';
import 'package:mesk/data/entries_repo.dart';
import 'package:mesk/data/kv_repo.dart';
import 'package:mesk/data/skills_repo.dart';
import 'package:mesk/domain/day.dart';
import 'package:mesk/domain/models.dart';
import 'package:mesk/domain/stats.dart';
import 'package:mesk/domain/rust.dart';
import 'package:mesk/features/rust/rust_ring.dart';
import 'package:mesk/features/skills/skills_screen.dart';
import 'package:mesk/ui/theme.dart';
import 'package:mesk/features/today/rust_nudge.dart';

import '../support/app_harness.dart';
import '../support/demo_data.dart';
import '../support/golden.dart';

/// The demo clock's day is 21 November 2026.
const _today = LocalDay(2026, 11, 21);

/// Onboarded, with a skill (and a second one, archived, when [archived])
/// whose last working day was [daysAgo] days before the demo's today.
Future<void> Function(MeskDb) _seedRust(int daysAgo, {bool archived = false}) =>
    (db) async {
      await KvRepo(db).saveSettings(const AppSettings(onboarded: true));
      await SkillsRepo(db).put(
        Skill(
          id: 'gitar',
          name: 'Gitar',
          primary: Stat.yaraticilik,
          createdAt: DateTime.utc(2026, 1, 1),
          archivedAt: archived ? DateTime.utc(2026, 11, 20) : null,
        ),
      );
      await _entry(db, 'gitar', 'e1', daysAgo);
    };

Future<void> _entry(MeskDb db, String skill, String id, int daysAgo) async {
  final start = DateTime.utc(2026, 11, 21, 6).subtract(Duration(days: daysAgo));
  await EntriesRepo(db).put(
    TimeEntry(
      id: id,
      skillId: skill,
      startedAt: start,
      endedAt: start.add(const Duration(minutes: 25)),
      offsetMinutes: 180,
      seconds: 1500,
      source: EntrySource.manual,
      pomodoros: 0,
    ),
  );
}

void main() {
  test('ring: alpha and width step with the shade', () {
    expect(
      [for (final s in RustShade.values) rustRingColor(s).a],
      [closeTo(0.5, 0.005), closeTo(0.75, 0.005), closeTo(1, 0.005)],
    );
    expect([for (final s in RustShade.values) rustRingWidth(s)], [2, 2.5, 3]);
    expect(
      rustRingColor(RustShade.deep).toARGB32(),
      MeskColors.rust.toARGB32(),
    );
  });

  testWidgets('rusty skill shows the nudge on Today', (t) async {
    final db = await openTestDb(t, seed: _seedRust(20));
    await pumpMeskApp(t, db, '/bugun');
    expect(find.byType(RustNudge), findsOneWidget);
    expect(find.text('Gitar 20 gündür dinleniyor'), findsOneWidget);
  });

  testWidgets('Şimdilik değil hides it and stores snooze until today+7', (
    t,
  ) async {
    final db = await openTestDb(t, seed: _seedRust(20));
    await pumpMeskApp(t, db, '/bugun');
    await tapVisible(t, find.text('Şimdilik değil'));
    expect(find.text('Gitar 20 gündür dinleniyor'), findsNothing);
    final s = await t.runAsync(() => KvRepo(db).settings());
    expect(s!.rustSnoozedUntil, {'gitar': _today.addDays(7)});
  });

  testWidgets('Odaklan navigates to /odak?skill=id', (t) async {
    final db = await openTestDb(t, seed: _seedRust(20));
    await pumpMeskApp(t, db, '/bugun');
    await tapVisible(
      t,
      find.descendant(
        of: find.byType(RustNudge),
        matching: find.text('Odaklan'),
      ),
    );
    expect(currentLocation(t), '/odak?skill=gitar');
  });

  testWidgets('skill detail shows 20 gündür dinleniyor', (t) async {
    final db = await openTestDb(t, seed: _seedRust(20));
    await pumpMeskApp(t, db, '/yetenekler/gitar');
    expect(
      find.text('20 gündür dinleniyor · bir oturum pası siler'),
      findsOneWidget,
    );
  });

  testWidgets('fresh skill shows no nudge', (t) async {
    final db = await openTestDb(t, seed: _seedRust(3));
    await pumpMeskApp(t, db, '/bugun');
    expect(find.byType(RustNudge), findsNothing);
    expect(find.textContaining('dinleniyor'), findsNothing);
    await pushRoute(t, '/yetenekler/gitar');
    expect(find.textContaining('dinleniyor'), findsNothing);
  });

  testWidgets('archived rusty skill shows nothing', (t) async {
    final db = await openTestDb(t, seed: _seedRust(20, archived: true));
    await pumpMeskApp(t, db, '/bugun');
    expect(find.textContaining('dinleniyor'), findsNothing);
  });

  testWidgets('the nudge fits at text scale 1.3', (t) async {
    final db = await openTestDb(t, seed: _seedRust(20));
    await pumpMeskApp(t, db, '/bugun');
    t.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await t.pumpAndSettle();
    expect(find.text('Gitar 20 gündür dinleniyor'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('skills list rings rusty skills', (t) async {
    final db = await openTestDb(t, seed: _seedRust(20));
    await pumpMeskApp(t, db, '/yetenekler');
    expect(find.byKey(const ValueKey('rust-ring')), findsOneWidget);
  });

  testWidgets('skills rust', (t) async {
    final db = await openTestDb(
      t,
      seed: (db) async {
        await _seedRust(15)(db); // light (T 14)
        for (final (id, name, ago) in [
          ('okuma', 'Okuma', 30),
          ('yoga', 'Yoga', 45),
        ]) {
          await SkillsRepo(db).put(
            Skill(
              id: id,
              name: name,
              primary: Stat.zihin,
              createdAt: DateTime.utc(2026, 1, 1),
            ),
          );
          await _entry(db, id, 'e-$id', ago);
        }
      },
    );
    await pumpPhone(
      t,
      const SkillsScreen(),
      overrides: appOverrides(db, demoClock()),
    );
    expect(find.byKey(const ValueKey('rust-ring')), findsNWidgets(3));
    await expectGolden(t, 'skills_rust');
  }, tags: 'golden');
}
