import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mesk/app/providers.dart';
import 'package:mesk/app/router.dart';
import 'package:mesk/data/db.dart';
import 'package:mesk/data/entries_repo.dart';
import 'package:mesk/data/events_repo.dart';
import 'package:mesk/data/kv_repo.dart';
import 'package:mesk/data/log_pipeline.dart';
import 'package:mesk/data/skills_repo.dart';
import 'package:mesk/domain/certificates.dart';
import 'package:mesk/domain/level_curve.dart';
import 'package:mesk/domain/level_events.dart';
import 'package:mesk/domain/models.dart';
import 'package:mesk/domain/stats.dart';
import 'package:mesk/features/celebrations/cards.dart';
import 'package:mesk/features/certificates/certificate_providers.dart';
import 'package:mesk/features/certificates/certificate_screen.dart';
import 'package:mesk/features/certificates/certificate_view.dart';
import 'package:mesk/ui/theme.dart';
import 'package:mesk/features/today/new_certificate_card.dart';

import '../support/app_harness.dart';
import '../support/demo_data.dart';
import '../support/golden.dart';

/// Records every PNG handed to the share sheet.
class _FakeSharer implements CertificateSharer {
  final shared = Completer<Uint8List>();

  @override
  Future<void> sharePng(Uint8List bytes) async => shared.complete(bytes);
}

TimeEntry _prior(String id, String skillId, int seconds) => TimeEntry(
  id: id,
  skillId: skillId,
  startedAt: DateTime.utc(2019, 1, 2, 6),
  endedAt: DateTime.utc(2019, 1, 2, 6).add(Duration(seconds: seconds)),
  offsetMinutes: 180,
  seconds: seconds,
  source: EntrySource.prior,
  pomodoros: 0,
);

/// "Gezgin" with İngilizce at Sv. 25 (Çıraklık) and Ney at Sv. 99 with the
/// Çınar and Zümrüdüanka tiers (İcazetname with two seals). The rows that
/// carry the certificate dates are written first; recomputing keeps them.
Future<void> _seedCertificates(MeskDb db) async {
  final kv = KvRepo(db);
  await kv.saveSettings(const AppSettings(onboarded: true));
  await kv.saveCharacter(const Character(name: 'Gezgin'));
  final skills = SkillsRepo(db);
  await skills.put(
    Skill(
      id: 'ingilizce',
      name: 'İngilizce',
      primary: Stat.zihin,
      createdAt: DateTime.utc(2026, 2, 4),
    ),
  );
  await skills.put(
    Skill(
      id: 'ney',
      name: 'Ney',
      primary: Stat.yaraticilik,
      createdAt: DateTime.utc(2019, 8, 5),
    ),
  );
  final entries = EntriesRepo(db);
  await entries.put(
    _prior('ingilizce-1', 'ingilizce', thresholdSeconds(25) + 600),
  );
  await entries.put(
    _prior('ney-1', 'ney', hiddenTierThresholdSeconds(HiddenTier.zumruduanka)),
  );
  final levels = LevelReachedRepo(db);
  final tiers = TierReachedRepo(db);
  for (final r in [
    LevelReached(
      skillId: 'ingilizce',
      level: 1,
      at: DateTime.utc(2026, 2, 4, 9),
    ),
    LevelReached(
      skillId: 'ingilizce',
      level: 25,
      at: DateTime.utc(2026, 9, 14, 9),
    ),
    LevelReached(skillId: 'ney', level: 1, at: DateTime.utc(2019, 8, 5, 9)),
    LevelReached(skillId: 'ney', level: 25, at: DateTime.utc(2020, 6, 1, 9)),
    LevelReached(skillId: 'ney', level: 50, at: DateTime.utc(2021, 4, 1, 9)),
    LevelReached(skillId: 'ney', level: 99, at: DateTime.utc(2024, 10, 30, 9)),
  ]) {
    await levels.put(r);
  }
  await tiers.put(
    TierReached(
      skillId: 'ney',
      tier: HiddenTier.cinar,
      at: DateTime.utc(2025, 12, 1, 9),
    ),
  );
  await tiers.put(
    TierReached(
      skillId: 'ney',
      tier: HiddenTier.zumruduanka,
      at: DateTime.utc(2026, 11, 18, 9),
    ),
  );
  await LogPipeline(db, demoClock()).recomputeAll();
}

/// The certificates' data with every certificate already seen.
Future<void> _seedCertificatesSeen(MeskDb db) async {
  await _seedCertificates(db);
  final kv = KvRepo(db);
  final all = certificatesFor(
    await LevelReachedRepo(db).all(),
    await TierReachedRepo(db).all(),
  );
  await kv.saveSettings(
    (await kv.settings()).copyWith(
      seenCertificates: {for (final c in all) ...c.seenKeys},
    ),
  );
}

/// The demo data with Yazılım's and Fitness' certificates seen: only
/// Okuma's is new.
Future<void> _seedOneUnseen(MeskDb db) async {
  await seedDemo(db);
  final kv = KvRepo(db);
  await kv.saveSettings(
    (await kv.settings()).copyWith(
      seenCertificates: {'yazilim:cirak', 'fitness:cirak'},
    ),
  );
}

/// The demo data with Fitness' certificate seen: Okuma's and Yazılım's are
/// new.
Future<void> _seedTwoUnseen(MeskDb db) async {
  await seedDemo(db);
  final kv = KvRepo(db);
  await kv.saveSettings(
    (await kv.settings()).copyWith(seenCertificates: {'fitness:cirak'}),
  );
}

/// The demo data with Hitabet raised past Sv. 25.
Future<void> _seedHitabet25(MeskDb db) async {
  await seedDemo(db);
  await EntriesRepo(db).put(
    TimeEntry(
      id: 'hitabet-25',
      skillId: 'hitabet',
      startedAt: DateTime.utc(2026, 11, 21, 6),
      endedAt: DateTime.utc(2026, 11, 21, 7),
      offsetMinutes: 180,
      seconds: thresholdSeconds(26),
      source: EntrySource.manual,
      pomodoros: 0,
    ),
  );
  await LogPipeline(db, demoClock()).recomputeAll();
}

/// One skill whose only entry gives exactly Sv. 25.
Future<void> _seedSingle25(MeskDb db) async {
  await KvRepo(db).saveSettings(const AppSettings(onboarded: true));
  await KvRepo(db).saveCharacter(const Character(name: 'Gezgin'));
  await SkillsRepo(db).put(
    Skill(
      id: 'ney',
      name: 'Ney',
      primary: Stat.yaraticilik,
      createdAt: DateTime.utc(2026),
    ),
  );
  await EntriesRepo(db).put(
    TimeEntry(
      id: 'ney-1',
      skillId: 'ney',
      startedAt: DateTime.utc(2026, 11, 1, 6),
      endedAt: DateTime.utc(2026, 11, 1, 7),
      offsetMinutes: 180,
      seconds: thresholdSeconds(25),
      source: EntrySource.manual,
      pomodoros: 0,
    ),
  );
  await LogPipeline(db, demoClock()).recomputeAll();
}

/// Lets the database streams deliver a change written outside the widgets.
Future<void> _settleDb(WidgetTester t) async {
  await t.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 50)),
  );
  await t.pumpAndSettle();
}

Future<void> _top(WidgetTester t) async {
  await t.drag(find.byType(Scrollable).first, const Offset(0, 3000));
  await t.pumpAndSettle();
}

/// Every text colour inside [root], including those of rich-text spans.
Set<Color> _textColors(WidgetTester t, Finder root) {
  final colors = <Color>{};
  for (final w in t.widgetList<Text>(
    find.descendant(of: root, matching: find.byType(Text)),
  )) {
    final c = w.style?.color;
    if (c != null) colors.add(c);
    w.textSpan?.visitChildren((span) {
      if (span is TextSpan && span.style?.color != null) {
        colors.add(span.style!.color!);
      }
      return true;
    });
  }
  return colors;
}

void main() {
  group('certificateKindIn', () {
    test('the highest certificate level in (from, to]', () {
      expect(certificateKindIn(24, 25), CertificateKind.cirak);
      expect(certificateKindIn(null, 25), CertificateKind.cirak);
      expect(certificateKindIn(24, 51), CertificateKind.kalfa);
      expect(certificateKindIn(98, 99), CertificateKind.usta);
      expect(certificateKindIn(25, 49), isNull);
      expect(certificateKindIn(5, 8), isNull);
    });
  });

  testWidgets('every text colour on the paper meets contrast', (t) async {
    final usta = Certificate(
      skillId: 'ney',
      kind: CertificateKind.usta,
      at: DateTime.utc(2024, 10, 30),
      startedAt: DateTime.utc(2019, 8, 5),
      seals: [
        TierReached(
          skillId: 'ney',
          tier: HiddenTier.cinar,
          at: DateTime.utc(2024, 10, 30),
        ),
      ],
    );
    await t.pumpWidget(
      MaterialApp(
        theme: buildMeskTheme(),
        home: Scaffold(
          body: CertificateView(
            certificate: usta,
            name: 'Gezgin',
            skillName: 'Ney',
            date: '30 Ekim 2024',
            startDate: '5 Ağustos 2019',
          ),
        ),
      ),
    );
    final colors = _textColors(t, find.byType(CertificateView));
    expect(colors, isNotEmpty);
    for (final c in colors) {
      // Text on the seal sits on the accent; everything else on the paper.
      final ground = c == MeskColors.ink ? MeskColors.paper : MeskColors.ink;
      expect(contrastRatio(c, ground), greaterThanOrEqualTo(4.5));
    }
    expect(colors, {MeskColors.ink});
    expect(contrastRatio(MeskColors.ink, MeskColors.paper), greaterThan(12));
    expect(contrastRatio(MeskColors.ink, MeskColors.accent), greaterThan(8));
  });

  testWidgets('certificate screen renders title and exact body', (t) async {
    final db = await openTestDb(t, seed: _seedCertificatesSeen);
    await pumpMeskApp(t, db, '/bugun');
    await pushRoute(t, '/belge/ingilizce/cirak');

    expect(find.text('Çıraklık Belgesi'), findsOneWidget);
    expect(
      find.text(
        'Gezgin, İngilizce meşkinde 33 saatlik emekle Sv. 25 '
        'mertebesine ulaşmıştır.',
      ),
      findsOneWidget,
    );
    expect(find.text('Başlangıç 4 Şubat 2026'), findsOneWidget);
    expect(find.text('Tarih 14 Eylül 2026'), findsOneWidget);
    // The seal shows the certificate's level.
    expect(
      find.descendant(
        of: find.byType(CertificateSeal),
        matching: find.text('25'),
      ),
      findsOneWidget,
    );
    expect(find.textContaining('saatte'), findsNothing);
    expect(find.text('Paylaş'), findsOneWidget);
  });

  testWidgets('usta shows seal lines', (t) async {
    final db = await openTestDb(t, seed: _seedCertificatesSeen);
    await pumpMeskApp(t, db, '/bugun');
    await pushRoute(t, '/belge/ney/usta');

    expect(find.text('İcazetname'), findsOneWidget);
    expect(
      find.text(
        'Gezgin, Ney meşkinde 1000 saatlik emekle Sv. 99 '
        'mertebesine ulaşmıştır. '
        'Bu yolda başkalarına meşk ettirmeye ehil görülmüştür.',
      ),
      findsOneWidget,
    );
    expect(find.text('2.500 saat mertebesi'), findsOneWidget);
    expect(find.text('5.000 saat mertebesi'), findsOneWidget);
    expect(find.text('Tarih 30 Ekim 2024'), findsOneWidget);
    expect(find.text('Başlangıç 5 Ağustos 2019'), findsOneWidget);
  });

  testWidgets('an unknown certificate says so', (t) async {
    final db = await openTestDb(t, seed: _seedCertificatesSeen);
    await pumpMeskApp(t, db, '/bugun');
    await pushRoute(t, '/belge/ingilizce/kalfa');
    expect(find.text('Belge bulunamadı.'), findsOneWidget);
    expect(find.text('Paylaş'), findsNothing);
  });

  testWidgets('Paylaş passes a PNG to the sharer', (t) async {
    final db = await openTestDb(t, seed: _seedCertificatesSeen);
    final sharer = _FakeSharer();
    await pumpMeskApp(
      t,
      db,
      '/bugun',
      overrides: [certificateSharerProvider.overrideWithValue(sharer)],
    );
    await pushRoute(t, '/belge/ney/usta');

    await t.tap(find.text('Paylaş'));
    // Rendering and encoding finish on the engine: let real time pass.
    for (var i = 0; i < 100 && !sharer.shared.isCompleted; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await t.pump();
    }
    final bytes = await sharer.shared.future;
    expect(bytes.sublist(0, 4), [0x89, 0x50, 0x4E, 0x47]);
    // pixelRatio 3 of the document's logical width.
    expect(bytes.length, greaterThan(1000));
  });

  testWidgets('Karakter lists Belgelerim and the empty state', (t) async {
    final db = await openTestDb(t);
    await pumpMeskApp(t, db, '/karakter');
    await t.scrollUntilVisible(
      find.text('Belgelerim'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Yazılım · Çıraklık'), findsOneWidget);
    expect(find.text('Okuma · Çıraklık'), findsOneWidget);
    expect(find.text('Fitness · Çıraklık'), findsOneWidget);
    expect(find.text("İlk belgen Sv. 25'te."), findsNothing);
    // Newest first.
    final rows = t
        .widgetList<CertificateRow>(find.byType(CertificateRow))
        .map((r) => r.certificate.skillId)
        .toList();
    final all = await t.container().read(certificatesProvider.future);
    expect(rows, [for (final c in all) c.skillId]);

    await tapVisible(t, find.text('Okuma · Çıraklık'));
    expect(currentLocation(t), '/belge/okuma/cirak');
    expect(find.text('Çıraklık Belgesi'), findsOneWidget);

    final empty = await openTestDb(
      t,
      seed: (db) => KvRepo(db).saveSettings(const AppSettings(onboarded: true)),
    );
    await pumpMeskApp(t, empty, '/karakter');
    await t.scrollUntilVisible(
      find.text("İlk belgen Sv. 25'te."),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Belgelerim'), findsOneWidget);
    expect(find.byType(CertificateRow), findsNothing);
  });

  testWidgets('skill detail shows its certificates', (t) async {
    final db = await openTestDb(t, seed: _seedCertificatesSeen);
    await pumpMeskApp(t, db, '/bugun');
    await pushRoute(t, '/yetenekler/ney');
    await t.scrollUntilVisible(
      find.text('Belgeler'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('İcazetname'), findsOneWidget);
    expect(find.text('Kalfalık Belgesi'), findsOneWidget);
    expect(find.text('Çıraklık Belgesi'), findsOneWidget);
    await tapVisible(t, find.text('Kalfalık Belgesi'));
    expect(currentLocation(t), '/belge/ney/kalfa');

    // No certificates: no section.
    final demo = await openTestDb(t);
    await pumpMeskApp(t, demo, '/bugun');
    await pushRoute(t, '/yetenekler/ingilizce');
    await t.scrollUntilVisible(
      find.text('Seviye başarımları'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Belgeler'), findsNothing);
  });

  testWidgets('level-up across 25 shows Belgeyi gör and navigates', (t) async {
    final db = await openTestDb(t, seed: _seedHitabet25);
    await pumpMeskApp(t, db, '/bugun');
    final queue = t.container().read(celebrationQueueProvider.notifier);

    // A level-up that crosses no certificate level has no button.
    queue.push(const [
      Celebration(
        kind: CelebrationKind.levelUp,
        skillId: 'hitabet',
        fromLevel: 5,
        toLevel: 8,
      ),
    ]);
    await t.pumpAndSettle();
    expect(find.text('Belgeyi gör'), findsNothing);
    await t.tap(find.text('Devam'));
    await t.pumpAndSettle();

    // What the pipeline queues for a jump across 25.
    queue.push(
      celebrationsFor(const [
        LevelChange(skillId: 'hitabet', fromLevel: 5, toLevel: 26),
      ]),
    );
    await t.pumpAndSettle();
    expect(find.byType(CelebrationOverlay), findsOneWidget);
    await t.tap(find.text('Belgeyi gör'));
    await t.pumpAndSettle();

    expect(find.byType(CelebrationOverlay), findsNothing);
    expect(t.container().read(celebrationQueueProvider), isEmpty);
    expect(currentLocation(t), '/belge/hitabet/cirak');
    expect(find.text('Çıraklık Belgesi'), findsOneWidget);
  });

  testWidgets('a plain level-up card across 50 opens the Kalfalık', (t) async {
    final db = await openTestDb(t, seed: _seedCertificatesSeen);
    await pumpMeskApp(t, db, '/bugun');
    t.container().read(celebrationQueueProvider.notifier).push(const [
      Celebration(
        kind: CelebrationKind.levelUp,
        skillId: 'ney',
        fromLevel: 24,
        toLevel: 51,
      ),
    ]);
    await t.pumpAndSettle();
    await t.tap(find.text('Belgeyi gör'));
    await t.pumpAndSettle();
    expect(currentLocation(t), '/belge/ney/kalfa');
  });

  group('Today', () {
    testWidgets('Yeni belgen var for one unseen; tapping marks seen', (
      t,
    ) async {
      final db = await openTestDb(t, seed: _seedOneUnseen);
      await pumpMeskApp(t, db, '/bugun');
      expect(find.text('Yeni belgen var: Okuma · Çıraklık'), findsOneWidget);

      await t.tap(find.text('Yeni belgen var: Okuma · Çıraklık'));
      await t.pumpAndSettle();
      expect(currentLocation(t), '/karakter');
      final seen = (await t.runAsync(() => KvRepo(db).settings()))!
          .seenCertificates;
      expect(seen, {'yazilim:cirak', 'fitness:cirak', 'okuma:cirak'});

      t.container().read(routerProvider).go('/bugun');
      await t.pumpAndSettle();
      expect(find.byType(NewCertificateCard), findsNothing);
      expect(find.textContaining('belgen'), findsNothing);
    });

    testWidgets('3 belgen hazır for three; × marks all seen and hides it', (
      t,
    ) async {
      final db = await openTestDb(t);
      await pumpMeskApp(t, db, '/bugun');
      expect(find.text('3 belgen hazır'), findsOneWidget);

      await t.tap(find.byTooltip('Kapat'));
      await t.pumpAndSettle();
      expect(find.byType(NewCertificateCard), findsNothing);
      expect(currentLocation(t), '/bugun');
      final seen = (await t.runAsync(() => KvRepo(db).settings()))!
          .seenCertificates;
      expect(seen, {'yazilim:cirak', 'fitness:cirak', 'okuma:cirak'});
    });

    testWidgets('opening the only new certificate marks it seen', (t) async {
      final db = await openTestDb(t, seed: _seedOneUnseen);
      await pumpMeskApp(t, db, '/bugun');
      expect(find.text('Yeni belgen var: Okuma · Çıraklık'), findsOneWidget);

      await pushRoute(t, '/belge/okuma/cirak');
      await _settleDb(t);
      final seen = (await t.runAsync(() => KvRepo(db).settings()))!
          .seenCertificates;
      expect(seen, {'yazilim:cirak', 'fitness:cirak', 'okuma:cirak'});

      t.container().read(routerProvider).go('/bugun');
      await t.pumpAndSettle();
      expect(find.byType(NewCertificateCard), findsNothing);
    });

    testWidgets('opening one of two new certificates leaves the other', (
      t,
    ) async {
      final db = await openTestDb(t, seed: _seedTwoUnseen);
      await pumpMeskApp(t, db, '/bugun');
      expect(find.text('2 belgen hazır'), findsOneWidget);

      await pushRoute(t, '/belge/okuma/cirak');
      await _settleDb(t);
      final seen = (await t.runAsync(() => KvRepo(db).settings()))!
          .seenCertificates;
      expect(seen, {'fitness:cirak', 'okuma:cirak'});

      t.container().read(routerProvider).go('/bugun');
      await t.pumpAndSettle();
      expect(find.text('Yeni belgen var: Yazılım · Çıraklık'), findsOneWidget);
    });

    testWidgets('a new seal makes the icazetname new again', (t) async {
      final db = await openTestDb(t, seed: _seedCertificatesSeen);
      await pumpMeskApp(t, db, '/bugun');
      expect(find.byType(NewCertificateCard), findsNothing);
      await t.runAsync(() async {
        final kv = KvRepo(db);
        final s = await kv.settings();
        await kv.saveSettings(
          s.copyWith(
            seenCertificates: {...s.seenCertificates}
              ..remove('ney:usta:zumruduanka'),
          ),
        );
      });
      await _settleDb(t);
      expect(find.text('Yeni belgen var: Ney · İcazet'), findsOneWidget);
    });
  });

  testWidgets('lost level: no certificate, no card', (t) async {
    final db = await openTestDb(t, seed: _seedSingle25);
    await pumpMeskApp(t, db, '/bugun');
    expect(find.text('Yeni belgen var: Ney · Çıraklık'), findsOneWidget);

    await t.runAsync(() => LogPipeline(db, demoClock()).deleteEntry('ney-1'));
    await _settleDb(t);
    expect(find.byType(NewCertificateCard), findsNothing);
    expect(await t.container().read(certificatesProvider.future), isEmpty);

    t.container().read(routerProvider).go('/karakter');
    await t.pumpAndSettle();
    await t.scrollUntilVisible(
      find.text("İlk belgen Sv. 25'te."),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byType(CertificateRow), findsNothing);
  });

  testWidgets('fits at text scale 1.3', (t) async {
    t.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    final overrides = [
      certificateSharerProvider.overrideWithValue(_FakeSharer()),
    ];
    final db = await openTestDb(t, seed: _seedCertificates);
    await pumpMeskApp(t, db, '/bugun', overrides: overrides);
    expect(find.byType(NewCertificateCard), findsOneWidget);
    expect(t.takeException(), isNull);

    final one = await openTestDb(t, seed: _seedOneUnseen);
    await pumpMeskApp(t, one, '/bugun', overrides: overrides);
    await _top(t);
    expect(find.text('Yeni belgen var: Okuma · Çıraklık'), findsOneWidget);
    expect(t.takeException(), isNull);

    await pushRoute(t, '/belge/ney/usta');
    expect(t.takeException(), isNull);
    await pushRoute(t, '/belge/okuma/cirak');
    expect(t.takeException(), isNull);
    await tapVisible(t, find.text('Paylaş'));
    expect(t.takeException(), isNull);
  });

  testWidgets('certificate cirak', (t) async {
    final db = await openTestDb(t, seed: _seedCertificates);
    await pumpPhone(
      t,
      const CertificateScreen(skillId: 'ingilizce', kind: 'cirak'),
      overrides: appOverrides(db, demoClock()),
    );
    await expectGolden(t, 'certificate_cirak');
  }, tags: 'golden');

  testWidgets('certificate usta', (t) async {
    final db = await openTestDb(t, seed: _seedCertificates);
    await pumpPhone(
      t,
      const CertificateScreen(skillId: 'ney', kind: 'usta'),
      overrides: appOverrides(db, demoClock()),
    );
    await expectGolden(t, 'certificate_usta');
  }, tags: 'golden');
}
