import 'package:flutter_test/flutter_test.dart';
import 'package:mesk/domain/certificates.dart';
import 'package:mesk/domain/level_curve.dart';
import 'package:mesk/domain/models.dart';

DateTime _at(int day) => DateTime.utc(2026, 1, day);

List<LevelReached> _rows(String skill, int upTo, {int dayOf25 = 10}) => [
  for (var l = 2; l <= upTo; l++)
    LevelReached(
      skillId: skill,
      level: l,
      at: l == 25 ? _at(dayOf25) : (l == 50 ? _at(20) : _at(1)),
    ),
];

Certificate _cert(CertificateKind k, {List<TierReached> seals = const []}) =>
    Certificate(skillId: 's', kind: k, at: _at(5), seals: seals);

void main() {
  test('levels map to kinds', () {
    final cs = certificatesFor(_rows('s', 60), const []);
    expect(cs.map((c) => c.kind), [
      CertificateKind.kalfa,
      CertificateKind.cirak,
    ]);
    expect(cs[0].at, _at(20));
    expect(cs[1].at, _at(10));
    expect(CertificateKind.cirak.level, 25);
    expect(CertificateKind.kalfa.level, 50);
    expect(CertificateKind.usta.level, 99);
    expect(CertificateKind.cirak.title, 'Çıraklık Belgesi');
    expect(CertificateKind.kalfa.title, 'Kalfalık Belgesi');
    expect(CertificateKind.usta.title, 'İcazetname');
    expect(CertificateKind.cirak.shortName, 'Çıraklık');
    expect(CertificateKind.kalfa.shortName, 'Kalfalık');
    expect(CertificateKind.usta.shortName, 'İcazet');
  });

  test('startedAt is the level 1 row when present', () {
    final withOne = [
      LevelReached(skillId: 's', level: 1, at: _at(2)),
      ..._rows('s', 25),
    ];
    expect(certificatesFor(withOne, const []).single.startedAt, _at(2));
    expect(certificatesFor(_rows('s', 25), const []).single.startedAt, isNull);
  });

  test('sorted by date descending across skills', () {
    final cs = certificatesFor([
      ..._rows('a', 25, dayOf25: 3),
      ..._rows('b', 25, dayOf25: 9),
    ], const []);
    expect(cs.map((c) => c.skillId), ['b', 'a']);
  });

  test('usta carries tier seals sorted by tier', () {
    final tiers = [
      TierReached(skillId: 's', tier: HiddenTier.efsane, at: _at(9)),
      TierReached(skillId: 's', tier: HiddenTier.cinar, at: _at(7)),
      TierReached(skillId: 'other', tier: HiddenTier.cinar, at: _at(7)),
    ];
    final cs = certificatesFor(_rows('s', 99), tiers);
    final usta = cs.firstWhere((c) => c.kind == CertificateKind.usta);
    expect(usta.seals.map((s) => s.tier), [
      HiddenTier.cinar,
      HiddenTier.efsane,
    ]);
    expect(
      cs
          .where((c) => c.kind != CertificateKind.usta)
          .every((c) => c.seals.isEmpty),
      isTrue,
    );
  });

  test('hours', () {
    expect(_cert(CertificateKind.cirak).hours, 33);
    expect(_cert(CertificateKind.kalfa).hours, 183);
    expect(_cert(CertificateKind.usta).hours, 1000);
  });

  test('keys and seenKeys', () {
    final seal = TierReached(skillId: 's', tier: HiddenTier.cinar, at: _at(1));
    final u = _cert(CertificateKind.usta, seals: [seal]);
    expect(u.key, 's:usta');
    expect(u.seenKeys, ['s:usta', 's:usta:cinar']);
    expect(_cert(CertificateKind.cirak).seenKeys, ['s:cirak']);
  });

  test('body copy', () {
    expect(
      certificateBody(
        _cert(CertificateKind.cirak),
        name: 'Burak',
        skillName: 'İngilizce',
      ),
      'Burak, İngilizce meşkinde 33 saatlik emekle Sv. 25 '
      'mertebesine ulaşmıştır.',
    );
    expect(
      certificateBody(
        _cert(CertificateKind.kalfa),
        name: 'Ada',
        skillName: 'Gitar',
      ),
      'Ada, Gitar meşkinde 183 saatlik emekle Sv. 50 '
      'mertebesine ulaşmıştır.',
    );
    final usta = certificateBody(
      _cert(CertificateKind.usta),
      name: 'Burak',
      skillName: 'İngilizce',
    );
    expect(
      usta,
      startsWith('Burak, İngilizce meşkinde 1000 saatlik emekle Sv. 99'),
    );
    expect(
      usta,
      endsWith(' Bu yolda başkalarına meşk ettirmeye ehil görülmüştür.'),
    );
  });

  test('sealLine', () {
    final t = TierReached(skillId: 's', tier: HiddenTier.cinar, at: _at(1));
    expect(sealLine(t), '2.500 saat mertebesi');
    expect(
      sealLine(TierReached(skillId: 's', tier: HiddenTier.efsane, at: _at(1))),
      '10.000 saat mertebesi',
    );
  });

  test('unseen', () {
    final all = certificatesFor(_rows('s', 60), const []);
    expect(unseenCertificates(all, {}), all);
    expect(unseenCertificates(all, {'s:cirak'}).map((c) => c.kind), [
      CertificateKind.kalfa,
    ]);
    expect(unseenCertificates(all, {'s:cirak', 's:kalfa'}), isEmpty);

    // A seal added after the usta was seen makes it unseen again.
    final seal = TierReached(skillId: 's', tier: HiddenTier.cinar, at: _at(9));
    final usta = certificatesFor(_rows('s', 99), [
      seal,
    ]).where((c) => c.kind == CertificateKind.usta).toList();
    expect(unseenCertificates(usta, {'s:usta'}), usta);
    expect(unseenCertificates(usta, {'s:usta', 's:usta:cinar'}), isEmpty);
  });

  test('lost level removes certificate', () {
    final rows = _rows('s', 60).where((r) => r.level != 25).toList();
    final cs = certificatesFor(rows, const []);
    expect(cs.map((c) => c.kind), [CertificateKind.kalfa]);
  });
}
