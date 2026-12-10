import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../domain/certificates.dart';
import '../../ui/theme.dart';
import '../../ui/widgets/buttons.dart';
import 'certificate_providers.dart';
import 'certificate_view.dart';
import '../../ui/pixel/pixel_glyphs.dart';
import '../../ui/pixel/pixel_icon.dart';

/// `/belge/:skillId/:kind`: one certificate, full screen, with "Paylaş",
/// which shares it as a PNG. Opening it marks it (and its seals) seen.
class CertificateScreen extends ConsumerStatefulWidget {
  const CertificateScreen({
    super.key,
    required this.skillId,
    required this.kind,
  });

  final String skillId;

  /// A [CertificateKind] name.
  final String kind;

  @override
  ConsumerState<CertificateScreen> createState() => _CertificateScreenState();
}

class _CertificateScreenState extends ConsumerState<CertificateScreen> {
  final _boundary = GlobalKey();
  bool _sharing = false;

  /// The [Certificate.seenKeys] already marked seen from this screen.
  String? _marked;

  /// Marks [c] and its seals seen once it is on screen; other certificates
  /// stay unseen.
  void _markSeen(Certificate c) {
    final keys = c.seenKeys.join(',');
    if (_marked == keys) return;
    _marked = keys;
    final seen = ref.read(settingsProvider).value?.seenCertificates;
    if (seen != null && c.seenKeys.every(seen.contains)) return;
    final db = ref.read(dbProvider);
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => markCertificatesSeen(db, [c]).ignore(),
    );
  }

  Future<void> _share() async {
    final sharer = ref.read(certificateSharerProvider);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _sharing = true);
    try {
      final boundary =
          _boundary.currentContext!.findRenderObject()!
              as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 3);
      final ByteData? png;
      try {
        png = await image.toByteData(format: ui.ImageByteFormat.png);
      } finally {
        image.dispose();
      }
      await sharer.sharePng(png!.buffer.asUint8List());
    } on Object {
      messenger.showSnackBar(
        const SnackBar(content: Text('Paylaşılamadı, tekrar dene.')),
      );
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(certificatesProvider);
    final skills = ref.watch(skillsProvider).value;
    final character = ref.watch(characterProvider);
    if (!all.hasValue || skills == null || !character.hasValue) {
      return Scaffold(appBar: AppBar());
    }
    final kind = CertificateKind.values.asNameMap()[widget.kind];
    final certificate = all.requireValue
        .where((c) => c.skillId == widget.skillId && c.kind == kind)
        .firstOrNull;
    final skill = skills.where((s) => s.id == widget.skillId).firstOrNull;
    if (certificate == null || skill == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(
          child: Text('Belge bulunamadı.', style: MeskType.caption),
        ),
      );
    }
    _markSeen(certificate);
    final clock = ref.watch(clockProvider);
    final name = character.value?.name ?? '';
    final started = certificate.startedAt;
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
          children: [
            RepaintBoundary(
              key: _boundary,
              child: CertificateView(
                certificate: certificate,
                name: name.isEmpty ? 'İsimsiz' : name,
                skillName: skill.name,
                date: certificateDate(certificate.at, clock),
                startDate: started == null
                    ? null
                    : certificateDate(started, clock),
              ),
            ),
            const SizedBox(height: 24),
            Center(
              child: MeskPrimaryButton(
                label: 'Paylaş',
                icon: PixelGlyph.iosShare,
                onPressed: _sharing ? null : _share,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A certificate in a list: its seal, [title] and date; opens the
/// certificate.
class CertificateRow extends ConsumerWidget {
  const CertificateRow({
    super.key,
    required this.certificate,
    required this.title,
  });

  final Certificate certificate;
  final String title;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = certificate;
    return InkWell(
      onTap: () => context.push(certificateRoute(c.skillId, c.kind)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            spacing: 12,
            children: [
              CertificateSeal(
                mark: c.kind.shortName.characters.first,
                size: 30,
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: [
                    Text(title, style: MeskType.body15),
                    Text(
                      certificateDate(c.at, ref.watch(clockProvider)),
                      style: MeskType.caption,
                    ),
                  ],
                ),
              ),
              const PixelIcon(
                PixelGlyph.chevronRight,
                size: 20,
                color: MeskColors.muted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
