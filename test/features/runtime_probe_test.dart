import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mesk/app/router.dart';
import 'package:mesk/ui/theme.dart';

import '../support/app_harness.dart';
import '../support/exam_fixture.dart';

/// The VT323 runs on screen set below 16 px, as `text (size)`.
List<String> _smallMonoText(WidgetTester t) {
  final bad = <String>[];
  void visit(InlineSpan span, TextStyle? parent) {
    final style = parent?.merge(span.style) ?? span.style;
    if (span is TextSpan) {
      final size = style?.fontSize;
      if (style?.fontFamily == MeskType.mono &&
          size != null &&
          size < 16 &&
          (span.text ?? '').trim().isNotEmpty) {
        bad.add('${span.text} ($size)');
      }
      for (final c in span.children ?? const <InlineSpan>[]) {
        visit(c, style);
      }
    }
  }

  for (final r in t.widgetList<RichText>(find.byType(RichText))) {
    visit(r.text, null);
  }
  return bad;
}

/// The source sweep cannot see what the framework adds by default (the AppBar
/// back arrow, an ExpansionTile's chevron, a chip's delete icon). This probe
/// opens every screen the way the user does, from Bugün, and expects no
/// Material [Icon] and no VT323 text below 16 px anywhere on it.
void main() {
  // The five tabs are switched to; every other screen is pushed on top of
  // Bugün, so it gets the automatic back button.
  const tabs = {
    '/yetenekler?gorunum=liste',
    '/odak',
    '/hesapla?skill=ingilizce',
    '/kese',
  };

  group('no Material icon and no small VT323 on any exam screen', () {
    for (final location in [
      '/bugun',
      '/sinav',
      '/sinav/kurulum',
      '/sinav/deneme/yeni?tur=tyt',
      '/sinav/deneme/yeni?tur=ayt',
      '/sinav/deneme/yeni?tur=brans',
      '/sinav/deneme/$fixtureExamId',
      '/sinav/deneme/$fixtureExamId/duzenle',
      '/sinav/denemeler',
      '/sinav/soru/yeni',
    ]) {
      testWidgets(location, (t) async {
        final db = await openTestDb(t, seed: seedDemoWithExam);
        await pumpMeskApp(t, db, '/bugun');
        if (location != '/bugun') await pushRoute(t, location);
        expect(currentLocation(t), location);
        expect(find.byType(Icon), findsNothing, reason: location);
        expect(_smallMonoText(t), isEmpty, reason: location);
      });
    }
  });

  group('no Material icon and no small VT323 on any screen', () {
    for (final location in [
      '/bugun',
      '/yetenekler?gorunum=liste',
      '/yetenekler/yazilim',
      '/yetenekler/ingilizce',
      '/odak',
      '/hesapla?skill=ingilizce',
      '/kese',
      '/ayarlar',
      '/karakter',
      '/aliskanliklar',
      '/basarimlar',
      '/yetenekler/ingilizce/unvanlar',
      '/kayit/yeni?skill=hitabet',
      '/aliskanlik/h-ingilizce',
      '/hedef/ingilizce',
      '/kese/terazi',
      '/kese/hedefler',
      '/ayarlar/setler',
      '/mozaik',
    ]) {
      testWidgets(location, (t) async {
        final db = await openTestDb(t);
        await pumpMeskApp(t, db, '/bugun');
        if (tabs.contains(location)) {
          t.container().read(routerProvider).go(location);
          await t.pumpAndSettle();
        } else if (location != '/bugun') {
          await pushRoute(t, location);
        }
        expect(find.byType(Icon), findsNothing, reason: location);
        expect(_smallMonoText(t), isEmpty, reason: location);
      });
    }

    testWidgets('the stats explainer, open and closed', (t) async {
      final db = await openTestDb(t);
      await pumpMeskApp(t, db, '/bugun');
      await pushRoute(t, '/karakter');
      final tile = find.text('Statlar nasıl hesaplanır?');
      await tapVisible(t, tile);
      expect(
        find.text(
          'İrade, tamamladığın alışkanlıklardan ve seri ödüllerinden gelir.',
        ),
        findsOneWidget,
      );
      expect(find.byType(Icon), findsNothing, reason: 'open');
      expect(_smallMonoText(t), isEmpty, reason: 'open');
      await tapVisible(t, tile);
      expect(find.byType(Icon), findsNothing, reason: 'closed');
    });
  });
}
