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
    // and data seeded.
    for (final (name, location) in [
      ('today with the exam card', '/bugun'),
      ('sinav', '/sinav'),
      ('sinav setup', '/sinav/kurulum'),
      ('new TYT deneme', '/sinav/deneme/yeni?tur=tyt'),
      ('new AYT deneme', '/sinav/deneme/yeni?tur=ayt'),
      ('new branch deneme', '/sinav/deneme/yeni?tur=brans'),
      ('deneme detail', '/sinav/deneme/$fixtureExamId'),
      ('deneme edit', '/sinav/deneme/$fixtureExamId/duzenle'),
      ('denemeler', '/sinav/denemeler'),
      ('new question log', '/sinav/soru/yeni'),
    ]) {
      testWidgets('exam: $name', (t) async {
        setTextScale13(t);
        final db = await openTestDb(t, seed: seedDemoWithExam);
        await pumpMeskApp(t, db, location);
        // Not bounced to another screen (a missing fixture, say).
        expect(currentLocation(t), location);
        await expectFitsWhileScrolling(t, reason: name);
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
