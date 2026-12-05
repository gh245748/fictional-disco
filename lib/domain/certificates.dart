import 'level_curve.dart';
import 'models.dart';
import 'titles.dart';

enum CertificateKind { cirak, kalfa, usta }

extension CertificateKindInfo on CertificateKind {
  int get level => switch (this) {
    CertificateKind.cirak => 25,
    CertificateKind.kalfa => 50,
    CertificateKind.usta => 99,
  };

  String get title => switch (this) {
    CertificateKind.cirak => 'Çıraklık Belgesi',
    CertificateKind.kalfa => 'Kalfalık Belgesi',
    CertificateKind.usta => 'İcazetname',
  };

  String get shortName => switch (this) {
    CertificateKind.cirak => 'Çıraklık',
    CertificateKind.kalfa => 'Kalfalık',
    CertificateKind.usta => 'İcazet',
  };
}

class Certificate {
  const Certificate({
    required this.skillId,
    required this.kind,
    required this.at,
    this.startedAt,
    this.seals = const [],
  });

  final String skillId;
  final CertificateKind kind;

  /// When the certificate's level was reached.
  final DateTime at;

  /// When the skill's level 1 was reached, if recorded.
  final DateTime? startedAt;

  /// Hidden tiers reached, ordered by tier. Only the icazetname has any.
  final List<TierReached> seals;

  /// The XP threshold of the certificate's level, in whole hours.
  int get hours => thresholdSeconds(kind.level) ~/ 3600;

  String get key => '$skillId:${kind.name}';

  /// What the user has to have seen: the certificate and each of its seals.
  List<String> get seenKeys => [
    key,
    for (final s in seals) '$skillId:usta:${s.tier.name}',
  ];
}

List<TierReached> _sorted(List<TierReached>? seals) =>
    [...?seals]..sort((a, b) => a.tier.index.compareTo(b.tier.index));

/// Certificates earned, newest first. A certificate exists while the skill
/// has a [LevelReached] row for its level; the icazetname gathers the skill's
/// [TierReached] rows as seals.
List<Certificate> certificatesFor(
  Iterable<LevelReached> levels,
  Iterable<TierReached> tiers,
) {
  final firstAt = <String, Map<int, DateTime>>{};
  for (final l in levels) {
    final at = (firstAt[l.skillId] ??= {})[l.level];
    if (at == null || l.at.isBefore(at)) firstAt[l.skillId]![l.level] = l.at;
  }
  final sealsBySkill = <String, List<TierReached>>{};
  for (final t in tiers) {
    (sealsBySkill[t.skillId] ??= []).add(t);
  }
  final out = <Certificate>[];
  firstAt.forEach((skillId, byLevel) {
    for (final kind in CertificateKind.values) {
      final at = byLevel[kind.level];
      if (at == null) continue;
      out.add(
        Certificate(
          skillId: skillId,
          kind: kind,
          at: at,
          startedAt: byLevel[1],
          seals: kind == CertificateKind.usta
              ? _sorted(sealsBySkill[skillId])
              : const [],
        ),
      );
    }
  });
  out.sort((a, b) {
    final c = b.at.compareTo(a.at);
    return c != 0 ? c : b.kind.level.compareTo(a.kind.level);
  });
  return out;
}

/// Certificates with any [Certificate.seenKeys] entry not yet in [seen].
List<Certificate> unseenCertificates(List<Certificate> all, Set<String> seen) =>
    [
      for (final c in all)
        if (!c.seenKeys.every(seen.contains)) c,
    ];

String certificateBody(
  Certificate c, {
  required String name,
  required String skillName,
}) {
  final body =
      '$name, $skillName meşkinde ${c.hours} saatlik emekle '
      'Sv. ${c.kind.level} · «${titleForLevel(c.kind.level)}» '
      'mertebesine ulaşmıştır.';
  return c.kind == CertificateKind.usta
      ? '$body Bu yolda başkalarına meşk ettirmeye ehil görülmüştür.'
      : body;
}

/// The şerh line of a seal, e.g. "2500 saatte Çınar mertebesi".
String sealLine(TierReached t) =>
    '${hiddenTierThresholdSeconds(t.tier) ~/ 3600} saatte '
    '${hiddenTierName(t.tier)} mertebesi';
