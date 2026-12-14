import 'package:flutter_test/flutter_test.dart';
import 'package:mesk/features/graph/graph_screen.dart';

import '../support/app_harness.dart';
import '../support/demo_data.dart';
import '../support/exam_fixture.dart';
import '../support/text_scale.dart';

/// Every screen on a 390 px phone at text scale 1.3: no overflow anywhere
/// down the page, and every icon button keeps a 44 px target.
void main() {
  group('every screen fits at 1.3', () {
    for (final (name, location) in [
      ('today', '/bugun'),
      ('skills', '/yetenekler?gorunum=liste'),
      ('skill detail', '/yetenekler/yazilim'),
      ('skill detail, hidden tiers', '/yetenekler/ingilizce'),
      ('focus', '/odak'),
      ('hesapla', '/hesapla?skill=ingilizce'),
      ('kese', '/kese'),
      ('settings', '/ayarlar'),
      ('character', '/karakter'),
      ('habits', '/aliskanliklar'),
      ('achievements', '/basarimlar'),
      ('level path', '/yetenekler/ingilizce/unvanlar'),
      ('new entry', '/kayit/yeni?skill=hitabet'),
      ('habit edit', '/aliskanlik/h-ingilizce'),
      ('goal edit', '/hedef/ingilizce'),
      ('terazi', '/kese/terazi'),
      ('presets', '/ayarlar/setler'),
      ('mosaic', '/mozaik'),
    ]) {
      testWidgets(name, (t) async {
        setTextScale13(t);
        final db = await openTestDb(t);
        await pumpMeskApp(t, db, location);
        await expectFitsWhileScrolling(t, reason: name);
      });
    }

    // The Sınav screens, and Bugün with its countdown card, with exam mode on
    // and data seeded. Each must have drawn its content, not a loading body.
    for (final e in examRouteAnchors.entries) {
      testWidgets('exam: ${e.key}', (t) async {
        setTextScale13(t);
        final db = await openTestDb(t, seed: seedDemoWithExam);
        await pumpMeskApp(t, db, e.key);
        await settleUntil(t, () => e.value.evaluate().isNotEmpty);
        expect(currentLocation(t), e.key);
        expect(e.value, findsWidgets, reason: e.key);
        await expectFitsWhileScrolling(t, reason: e.key);
      });
    }

    testWidgets('graph', (t) async {
      setTextScale13(t);
      final db = await openTestDb(t);
      await pumpMeskApp(t, db, '/yetenekler?gorunum=ag');
      await t.pump(const Duration(seconds: 2));
      await t.pumpAndSettle();
      expect(find.byType(GraphScreen), findsOneWidget);
      expect(t.takeException(), isNull);
      expectIconButtonTargets(t, reason: 'graph');
    });

    testWidgets('focus while running and its summary', (t) async {
      setTextScale13(t);
      final db = await openTestDb(t);
      final clock = demoClock();
      await pumpMeskApp(t, db, '/odak', clock: clock);
      await tapVisible(t, find.text('Başlat'));
      await expectFitsWhileScrolling(t, reason: 'running');
      await tapVisible(t, find.text('Bitir'));
      expect(find.text('Oturum özeti'), findsOneWidget);
      expect(t.takeException(), isNull);
      expectIconButtonTargets(t, reason: 'summary');
    });
  });
}
