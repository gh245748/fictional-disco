import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/views.dart';
import '../../domain/certificates.dart';
import '../../domain/format.dart';
import '../../domain/stats.dart';
import '../../ui/theme.dart';
import '../../ui/widgets/buttons.dart';
import '../../ui/widgets/mesk_card.dart';
import '../../ui/widgets/radar_chart.dart';
import '../../ui/widgets/section_header.dart';
import '../../ui/widgets/stat_dot.dart';
import '../certificates/certificate_providers.dart';
import '../certificates/certificate_screen.dart';
import 'character_controller.dart';
import 'stat_detail_sheet.dart';
import '../../ui/pixel/pixel_glyphs.dart';
import '../../ui/pixel/pixel_icon.dart';

/// Karakter (§5.6): name, total level, radar and the six
/// stats. A page above the tabs, opened from Bugün's character chip.
class CharacterScreen extends ConsumerWidget {
  const CharacterScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(characterViewProvider).value;
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: IconButton(
          tooltip: 'Geri',
          icon: const PixelIcon(PixelGlyph.chevronLeft),
          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          // A deep link (old `go('/karakter')`) has nothing to pop back to.
          onPressed: () =>
              context.canPop() ? context.pop() : context.go('/bugun'),
        ),
      ),
      body: SafeArea(
        bottom: false,
        child: view == null
            ? const SizedBox.shrink()
            : ListView(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                children: [
                  const Text('Karakter', style: MeskType.screenTitle),
                  const SizedBox(height: 16),
                  _Identity(view),
                  const SizedBox(height: 20),
                  const MeskLabel('Toplam seviye'),
                  const SizedBox(height: 4),
                  Text('${view.totalLevel}', style: MeskType.bigNumber),
                  const SizedBox(height: 2),
                  Text(
                    '${formatHours(view.totalRealSeconds)} · '
                    '${view.skillCount} yetenek',
                    style: MeskType.caption,
                  ),
                  _LabeledRadar(view.stats),
                  _StatList(view.stats),
                  const SizedBox(height: 24),
                  const _Certificates(),
                  const SizedBox(height: 24),
                  const _HowItWorks(),
                  const SizedBox(height: 12),
                  MeskCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 4,
                    ),
                    onTap: () => context.push('/basarimlar'),
                    child: const SizedBox(
                      height: 48,
                      child: Row(
                        spacing: 12,
                        children: [
                          PixelIcon(
                            PixelGlyph.emojiEventsOutlined,
                            size: 20,
                            color: MeskColors.accent,
                          ),
                          Expanded(
                            child: Text('Başarımlar', style: MeskType.body15),
                          ),
                          PixelIcon(
                            PixelGlyph.chevronRight,
                            color: MeskColors.muted,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _Identity extends ConsumerWidget {
  const _Identity(this.view);

  final CharacterView view;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = view.name.isEmpty ? 'İsimsiz' : view.name;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: MeskType.sectionTitle.copyWith(fontSize: 30),
              ),
            ),
            IconButton(
              tooltip: 'Adı değiştir',
              icon: const PixelIcon(PixelGlyph.editOutlined, size: 20),
              color: MeskColors.muted,
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              onPressed: () => _editName(context, ref),
            ),
          ],
        ),
        if (view.skillCount == 0)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 12,
              children: [
                const Text(
                  'Seviyen ilk yeteneğinle birlikte başlar.',
                  style: MeskType.caption,
                ),
                MeskPrimaryButton(
                  label: 'Yetenek ekle',
                  icon: PixelGlyph.add,
                  onPressed: () => context.push('/yetenekler/yeni'),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Future<void> _editName(BuildContext context, WidgetRef ref) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _NameDialog(view.name),
    );
    if (name == null || name.trim().isEmpty) return;
    await ref.read(characterControllerProvider).setName(name);
  }
}

class _NameDialog extends StatefulWidget {
  const _NameDialog(this.initial);

  final String initial;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Karakterin adı', style: MeskType.sectionTitle),
    content: TextField(
      controller: _controller,
      autofocus: true,
      maxLength: 40,
      textCapitalization: TextCapitalization.words,
      decoration: const InputDecoration(labelText: 'Ad'),
      onSubmitted: (v) => Navigator.of(context).pop(v),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Vazgeç'),
      ),
      TextButton(
        onPressed: () => Navigator.of(context).pop(_controller.text),
        child: const Text('Kaydet'),
      ),
    ],
  );
}

/// The radar with each stat's name and value at its axis.
class _LabeledRadar extends StatelessWidget {
  const _LabeledRadar(this.stats);

  final Map<Stat, int> stats;

  static const double _radar = 260;
  static const double _height = 330;

  /// Axis length of the radar painter: 46 of its 110-unit box.
  static const double _axis = _radar * 46 / 110;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: _height,
    child: LayoutBuilder(
      builder: (context, c) {
        final center = Offset(c.maxWidth / 2, _height / 2);
        final labels = <Widget>[];
        for (var i = 0; i < radarOrder.length; i++) {
          final angle = -math.pi / 2 + i * math.pi / 3;
          final cos = math.cos(angle);
          final distance = _axis + 24 + 22 * cos * cos;
          final p = center + Offset(cos, math.sin(angle)) * distance;
          final stat = radarOrder[i];
          labels.add(
            Positioned(
              left: p.dx,
              top: p.dy,
              child: FractionalTranslation(
                translation: const Offset(-0.5, -0.5),
                child: ExcludeSemantics(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(stat.label, style: MeskType.caption),
                      Text('${stats[stat] ?? 0}', style: MeskType.body14),
                    ],
                  ),
                ),
              ),
            ),
          );
        }
        return Stack(
          children: [
            Positioned(
              left: center.dx - _radar / 2,
              top: center.dy - _radar / 2,
              child: RadarChart(
                size: _radar,
                values: {
                  for (final e in stats.entries) e.key: e.value.toDouble(),
                },
              ),
            ),
            ...labels,
          ],
        );
      },
    ),
  );
}

class _StatList extends StatelessWidget {
  const _StatList(this.stats);

  final Map<Stat, int> stats;

  @override
  Widget build(BuildContext context) => MeskCard(
    padding: EdgeInsets.zero,
    child: Column(
      children: [
        for (final (i, s) in Stat.values.indexed) ...[
          if (i > 0) const Divider(),
          InkWell(
            key: ValueKey('stat-${s.name}'),
            onTap: () => showStatDetail(context, s),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 52),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  spacing: 12,
                  children: [
                    StatDot(s, size: 10),
                    Expanded(child: Text(s.label, style: MeskType.body15)),
                    Text('${stats[s] ?? 0}', style: MeskType.levelNumber),
                    const PixelIcon(
                      PixelGlyph.chevronRight,
                      size: 20,
                      color: MeskColors.muted,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    ),
  );
}

/// Belgelerim: every certificate, newest first (skill · short name, date),
/// or where the first one comes.
class _Certificates extends ConsumerWidget {
  const _Certificates();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref.watch(certificatesProvider).value ?? const <Certificate>[];
    final names = {
      for (final s in ref.watch(skillsProvider).value ?? const []) s.id: s.name,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        const SectionHeader(title: 'Belgelerim'),
        if (all.isEmpty)
          MeskCard(
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
            child: Row(
              spacing: 8,
              children: [
                const Expanded(
                  child: Text("İlk belgen Sv. 25'te.", style: MeskType.caption),
                ),
                MeskTextButton('Odaklan', onPressed: () => context.go('/odak')),
              ],
            ),
          )
        else
          MeskCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (final (i, c) in all.indexed) ...[
                  if (i > 0) const Divider(),
                  CertificateRow(
                    certificate: c,
                    title: '${names[c.skillId] ?? ''} · ${c.kind.shortName}',
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

/// "Statlar nasıl hesaplanır?": three plain sentences from §5.6.
class _HowItWorks extends StatefulWidget {
  const _HowItWorks();

  @override
  State<_HowItWorks> createState() => _HowItWorksState();
}

class _HowItWorksState extends State<_HowItWorks> {
  bool _open = false;

  static const List<String> _sentences = [
    'Her yetenek ana statına seviyesinin tamamını, ikincil statına '
        'yarısını verir.',
    'İrade, tamamladığın alışkanlıklardan ve seri ödüllerinden gelir.',
    'Statlar zamanla düşmez; yalnızca kayıtlarını düzeltirsen değişir.',
  ];

  @override
  Widget build(BuildContext context) => MeskCard(
    padding: EdgeInsets.zero,
    child: Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        title: const Text('Statlar nasıl hesaplanır?', style: MeskType.body15),
        trailing: PixelIcon(
          _open ? PixelGlyph.expandLess : PixelGlyph.expandMore,
          color: MeskColors.muted,
        ),
        onExpansionChanged: (open) => setState(() => _open = open),
        tilePadding: const EdgeInsets.symmetric(horizontal: 16),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final s in _sentences)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(s, style: MeskType.caption.copyWith(height: 1.2)),
            ),
        ],
      ),
    ),
  );
}
