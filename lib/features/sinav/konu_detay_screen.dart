import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../domain/exam/exam_template.dart';
import '../../domain/exam/topic_models.dart';
import '../../ui/pixel/pixel_border.dart';
import '../../ui/pixel/pixel_glyphs.dart';
import '../../ui/pixel/pixel_icon.dart';
import '../../ui/theme.dart';
import '../../ui/widgets/buttons.dart';
import '../../ui/widgets/mesk_card.dart';
import '../../ui/widgets/pixel_switch.dart';
import '../kese/money_entry_sheet.dart' show calmErrors, CalmErrors;
import 'coverage_bar.dart';
import 'mistakes_controller.dart';

/// "Konu detayı": the topics of one course, [ders] being an
/// [ExamCourse.name].
class KonuDetayScreen extends ConsumerStatefulWidget {
  const KonuDetayScreen({super.key, required this.ders});

  final String ders;

  @override
  ConsumerState<KonuDetayScreen> createState() => _KonuDetayScreenState();
}

/// What the topic sheet chose: a status, or one of the actions.
sealed class _Pick {
  const _Pick();
}

class _PickStatus extends _Pick {
  const _PickStatus(this.status);
  final TopicStatus status;
}

class _PickRename extends _Pick {
  const _PickRename();
}

class _PickHidden extends _Pick {
  const _PickHidden();
}

class _KonuDetayScreenState extends ConsumerState<KonuDetayScreen> {
  bool _showHidden = false;

  ExamCourse? get _course {
    for (final c in ExamCourse.values) {
      if (c.name == widget.ders) return c;
    }
    return null;
  }

  MistakesController get _controller => ref.read(mistakesControllerProvider);

  /// Runs a write; a failure says so calmly.
  Future<void> _write(Future<void> Function() f) async {
    try {
      await f();
    } on Object {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Kaydedilemedi, tekrar dene.')),
      );
    }
  }

  Future<void> _menu(ExamCourse course, TopicView t) async {
    final pick = await showModalBottomSheet<_Pick>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: MeskColors.surface,
      builder: (context) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.symmetric(vertical: 12),
        children: [
          for (final s in TopicStatus.values)
            ListTile(
              minTileHeight: 48,
              title: Text(
                s.label,
                style: MeskType.body15.copyWith(color: topicStatusColor(s)),
              ),
              trailing: s == t.status
                  ? const PixelIcon(PixelGlyph.check, color: MeskColors.accent)
                  : null,
              onTap: () => Navigator.pop(context, _PickStatus(s)),
            ),
          ListTile(
            minTileHeight: 48,
            title: const Text('Yeniden adlandır', style: MeskType.body15),
            onTap: () => Navigator.pop(context, const _PickRename()),
          ),
          ListTile(
            minTileHeight: 48,
            title: Text(t.hidden ? 'Göster' : 'Gizle', style: MeskType.body15),
            onTap: () => Navigator.pop(context, const _PickHidden()),
          ),
        ],
      ),
    );
    if (pick == null || !mounted) return;
    switch (pick) {
      case _PickStatus(:final status):
        await _write(() => _controller.setTopicStatus(t.id, course, status));
      case _PickRename():
        final name = await _askName(title: 'Yeniden adlandır', initial: t.name);
        if (name != null) {
          await _write(() => _controller.renameTopic(t.id, course, name));
        }
      case _PickHidden():
        await _write(() => _controller.setTopicHidden(t.id, course, !t.hidden));
    }
  }

  Future<String?> _askName({required String title, String initial = ''}) =>
      showDialog<String>(
        context: context,
        builder: (_) => _NameDialog(title: title, initial: initial),
      );

  Future<void> _add(ExamCourse course) async {
    final name = await _askName(title: 'Konu ekle');
    if (name == null) return;
    await _write(() => _controller.addCustomTopic(course, name));
  }

  @override
  Widget build(BuildContext context) {
    final course = _course;
    if (course == null) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('Konular', style: MeskType.sectionTitle),
        ),
        body: const Padding(
          padding: EdgeInsets.all(20),
          child: Text('Ders bulunamadı.', style: MeskType.body15),
        ),
      );
    }
    final states = ref.watch(topicStatesProvider);
    final topics = states.hasValue
        ? topicsFor(course, states.value!)
        : const <TopicView>[];
    final visible = [
      for (final t in topics)
        if (!t.hidden) t,
    ];
    final hidden = [
      for (final t in topics)
        if (t.hidden) t,
    ];
    return Scaffold(
      appBar: AppBar(title: Text(course.label, style: MeskType.sectionTitle)),
      body: !states.hasValue
          ? const SizedBox.shrink()
          : ListView(
              key: const ValueKey('konu-detay'),
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
              children: [
                CoverageBar(coverage: coverageOf(topics)),
                const SizedBox(height: 16),
                for (final t in visible)
                  _TopicRow(
                    topic: t,
                    onCycle: () => _write(
                      () => _controller.setTopicStatus(
                        t.id,
                        course,
                        t.status.next,
                      ),
                    ),
                    onMenu: () => _menu(course, t),
                  ),
                const SizedBox(height: 4),
                Align(
                  alignment: Alignment.centerLeft,
                  child: MeskSecondaryButton(
                    key: const ValueKey('konu-add'),
                    label: 'Konu ekle',
                    icon: PixelGlyph.add,
                    onPressed: () => _add(course),
                  ),
                ),
                const SizedBox(height: 8),
                PixelSwitchTile(
                  key: const ValueKey('konu-show-hidden'),
                  title: const Text('Gizlileri göster', style: MeskType.body15),
                  value: _showHidden,
                  onChanged: (v) => setState(() => _showHidden = v),
                ),
                if (_showHidden) ...[
                  const SizedBox(height: 8),
                  for (final t in hidden)
                    Opacity(
                      opacity: 0.5,
                      child: _TopicRow(
                        topic: t,
                        onCycle: () => _write(
                          () => _controller.setTopicStatus(
                            t.id,
                            course,
                            t.status.next,
                          ),
                        ),
                        onMenu: () => _menu(course, t),
                      ),
                    ),
                ],
              ],
            ),
    );
  }
}

class _TopicRow extends StatelessWidget {
  _TopicRow({required this.topic, required this.onCycle, required this.onMenu})
    : super(key: ValueKey('konu-${topic.id}'));

  final TopicView topic;
  final VoidCallback onCycle;
  final VoidCallback onMenu;

  @override
  Widget build(BuildContext context) {
    final color = topicStatusColor(topic.status);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GestureDetector(
        onLongPress: onMenu,
        child: MeskCard(
          padding: const EdgeInsets.fromLTRB(12, 4, 0, 4),
          onTap: onCycle,
          child: Row(
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 6,
                    children: [
                      Text(topic.name, style: MeskType.body15),
                      DecoratedBox(
                        decoration: ShapeDecoration(
                          shape: PixelBorder(color: color, thickness: 2),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          child: Text(
                            topic.status.label,
                            style: MeskType.caption.copyWith(color: color),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              IconButton(
                key: ValueKey('konu-menu-${topic.id}'),
                tooltip: 'Konu menüsü',
                constraints: const BoxConstraints.tightFor(
                  width: 44,
                  height: 44,
                ),
                padding: EdgeInsets.zero,
                icon: const PixelIcon(
                  PixelGlyph.tune,
                  size: 20,
                  color: MeskColors.muted,
                ),
                onPressed: onMenu,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One field for a topic name. A blank name says "Ad gir" and stays open.
class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.title, required this.initial});

  final String title;
  final String initial;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _name = TextEditingController(text: widget.initial);
  bool _blank = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save() {
    final n = _name.text.trim();
    if (n.isEmpty) {
      setState(() => _blank = true);
      return;
    }
    Navigator.pop(context, n);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: MeskColors.surface,
    title: Text(widget.title, style: MeskType.sectionTitle),
    content: CalmErrors(
      child: TextField(
        key: const ValueKey('konu-name'),
        controller: _name,
        autofocus: true,
        maxLength: 60,
        textCapitalization: TextCapitalization.sentences,
        style: MeskType.body15,
        decoration: calmErrors(
          InputDecoration(
            labelText: 'Ad',
            counterText: '',
            errorText: _blank ? 'Ad gir' : null,
          ),
        ),
        onChanged: (_) {
          if (_blank) setState(() => _blank = false);
        },
        onSubmitted: (_) => _save(),
      ),
    ),
    actions: [
      MeskTextButton('Vazgeç', onPressed: () => Navigator.pop(context)),
      MeskTextButton(
        'Kaydet',
        key: const ValueKey('konu-name-save'),
        onPressed: _save,
      ),
    ],
  );
}
