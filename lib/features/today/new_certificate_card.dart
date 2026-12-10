import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../domain/certificates.dart';
import '../../ui/theme.dart';
import '../../ui/widgets/mesk_card.dart';
import '../certificates/certificate_providers.dart';
import '../certificates/certificate_view.dart';
import '../../ui/pixel/pixel_glyphs.dart';
import '../../ui/pixel/pixel_icon.dart';

/// Today's note while a certificate is unseen: "Yeni belgen var: İngilizce ·
/// Çıraklık", or "3 belgen hazır". Opening Karakter (where Belgelerim is)
/// or closing the card marks every certificate seen.
class NewCertificateCard extends ConsumerWidget {
  const NewCertificateCard({super.key});

  /// Marks everything seen; reads what it needs before the caller navigates
  /// away.
  Future<void> _markSeen(WidgetRef ref) => markCertificatesSeen(
    ref.read(dbProvider),
    ref.read(certificatesProvider).value ?? const <Certificate>[],
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unseen =
        ref.watch(unseenCertificatesProvider).value ?? const <Certificate>[];
    final skills = ref.watch(skillsProvider).value ?? const [];
    if (unseen.isEmpty) return const SizedBox.shrink();
    final first = unseen.first;
    final String text;
    if (unseen.length == 1) {
      final skill = skills.where((s) => s.id == first.skillId).firstOrNull;
      text = 'Yeni belgen var: ${skill?.name ?? ''} · ${first.kind.shortName}';
    } else {
      text = '${unseen.length} belgen hazır';
    }
    return MeskCard(
      padding: const EdgeInsets.fromLTRB(14, 6, 4, 6),
      onTap: () {
        final saved = _markSeen(ref);
        context.push('/karakter');
        saved.ignore();
      },
      child: Row(
        spacing: 12,
        children: [
          CertificateSeal(
            mark: unseen.length == 1
                ? first.kind.shortName.characters.first
                : 'M',
            size: 32,
          ),
          Expanded(child: Text(text, style: MeskType.body15)),
          IconButton(
            tooltip: 'Kapat',
            constraints: const BoxConstraints.tightFor(width: 44, height: 44),
            padding: EdgeInsets.zero,
            icon: const PixelIcon(
              PixelGlyph.close,
              size: 18,
              color: MeskColors.muted,
            ),
            onPressed: () => _markSeen(ref).ignore(),
          ),
        ],
      ),
    );
  }
}
