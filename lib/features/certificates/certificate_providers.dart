import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/providers.dart';
import '../../data/db.dart';
import '../../data/kv_repo.dart';
import '../../domain/certificates.dart';
import '../../domain/day.dart';
import '../../domain/format.dart';

/// Certificates of the skills that exist (archived ones included), newest
/// first.
final certificatesProvider = FutureProvider<List<Certificate>>((ref) async {
  final levels = await ref.watch(levelReachedProvider.future);
  final tiers = await ref.watch(tierReachedProvider.future);
  final skills = await ref.watch(skillsProvider.future);
  final ids = {for (final s in skills) s.id};
  return [
    for (final c in certificatesFor(levels, tiers))
      if (ids.contains(c.skillId)) c,
  ];
});

/// Certificates the user has not seen yet, or whose icazetname got a new
/// seal since.
final unseenCertificatesProvider = FutureProvider<List<Certificate>>((
  ref,
) async {
  final all = await ref.watch(certificatesProvider.future);
  final seen = await ref.watch(
    settingsProvider.selectAsync((s) => s.seenCertificates),
  );
  return unseenCertificates(all, seen);
});

/// Adds every key of [all] to the seen certificates.
Future<void> markCertificatesSeen(MeskDb db, List<Certificate> all) async {
  final kv = KvRepo(db);
  final settings = await kv.settings();
  await kv.saveSettings(
    settings.copyWith(
      seenCertificates: {
        ...settings.seenCertificates,
        for (final c in all) ...c.seenKeys,
      },
    ),
  );
}

/// "14 Eylül 2026": the day of [utc] where the user was.
String certificateDate(DateTime utc, Clock clock) =>
    formatDate(utc.add(Duration(minutes: clock.offsetMinutesAt(utc))));

/// The route of a certificate's full screen.
String certificateRoute(String skillId, CertificateKind kind) =>
    '/belge/$skillId/${kind.name}';

/// Hands a rendered certificate to the system share sheet.
abstract class CertificateSharer {
  /// Shares [bytes], a PNG image. Throws when sharing fails.
  Future<void> sharePng(Uint8List bytes);
}

class SystemCertificateSharer implements CertificateSharer {
  const SystemCertificateSharer();

  static const fileName = 'mesk-belge.png';

  @override
  Future<void> sharePng(Uint8List bytes) => SharePlus.instance.share(
    ShareParams(
      files: [XFile.fromData(bytes, mimeType: 'image/png', name: fileName)],
      // On iOS and Android the name of an in-memory file is not kept.
      fileNameOverrides: const [fileName],
    ),
  );
}

final certificateSharerProvider = Provider<CertificateSharer>(
  (ref) => const SystemCertificateSharer(),
);
