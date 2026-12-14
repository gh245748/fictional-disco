import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../data/exam_repos.dart';
import '../../domain/exam/exam_template.dart';
import '../../domain/exam/mistakes.dart';
import '../../domain/exam/topic_models.dart';
import '../../ui/pixel/pixel_glyphs.dart';
import '../../ui/pixel/pixel_icon.dart';
import '../../ui/theme.dart';
import '../../ui/widgets/buttons.dart';
import '../../ui/widgets/mesk_card.dart';
import '../kese/money_entry_sheet.dart'
    show CalmErrors, calmErrors, confirmKeseRemoval;
import 'mistakes_controller.dart';

/// "Yanlış ekle" (no [id]) or "Yanlışı düzenle". [course] and [source] are
/// the defaults of a new mistake.
class YanlisFormScreen extends ConsumerWidget {
  const YanlisFormScreen({super.key, this.id, this.course, this.source});

  final String? id;
  final ExamCourse? course;
  final MistakeSource? source;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final editing = id != null;
    final mistakes = ref.watch(mistakesProvider);
    Mistake? existing;
    for (final m in mistakes.value ?? const <Mistake>[]) {
      if (m.id == id) existing = m;
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(
          editing ? 'Yanlışı düzenle' : 'Yanlış ekle',
          style: MeskType.sectionTitle,
        ),
      ),
      body: !editing
          ? _Form(course: course, source: source)
          : existing != null
          ? _Form(existing: existing)
          : mistakes.hasValue
          ? const Padding(
              padding: EdgeInsets.all(20),
              child: Text('Yanlış bulunamadı.', style: MeskType.body15),
            )
          : const SizedBox.shrink(),
    );
  }
}

class _Form extends ConsumerStatefulWidget {
  const _Form({this.existing, this.course, this.source});

  final Mistake? existing;
  final ExamCourse? course;
  final MistakeSource? source;

  @override
  ConsumerState<_Form> createState() => _FormState();
}

class _FormState extends ConsumerState<_Form> {
  late final TextEditingController _note = TextEditingController(
    text: widget.existing?.note ?? '',
  );
  late ExamCourse _course =
      widget.existing?.course ?? widget.course ?? ExamCourse.tarih;
  late String? _topicId = widget.existing?.topicId;
  late MistakeSource _source =
      widget.existing?.source ?? widget.source ?? MistakeSource.deneme;
  bool _submitted = false;
  bool _busy = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  int get _length => _note.text.trim().length;

  String? get _noteError {
    if (_length > maxMistakeNote) return 'En fazla $maxMistakeNote karakter';
    if (_length == 0 && _submitted) return 'Not yaz';
    return null;
  }

  /// "Konu yok", the visible topics of the course, and the chosen topic even
  /// when it is hidden.
  List<TopicView> _options(Map<String, TopicState> states) {
    final all = topicsFor(_course, states);
    return [
      for (final t in all)
        if (!t.hidden || t.id == _topicId) t,
    ];
  }

  String _topicLabel(Map<String, TopicState> states) {
    for (final t in topicsFor(_course, states)) {
      if (t.id == _topicId) return t.name;
    }
    return 'Konu yok';
  }

  /// A topic, or `''` for "Konu yok"; null when the dialog is dismissed.
  Future<String?> _pickTopic(List<TopicView> options) => showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: MeskColors.surface,
      title: const Text('Konu', style: MeskType.sectionTitle),
      content: SizedBox(
        width: double.maxFinite,
        child: ListView(
          shrinkWrap: true,
          children: [
            _Option(
              key: const ValueKey('y-topic-none'),
              label: 'Konu yok',
              selected: _topicId == null,
              onTap: () => Navigator.pop(context, ''),
            ),
            for (final t in options)
              _Option(
                key: ValueKey('y-topic-${t.id}'),
                label: t.name,
                selected: _topicId == t.id,
                onTap: () => Navigator.pop(context, t.id),
              ),
          ],
        ),
      ),
      actions: [
        MeskTextButton('Vazgeç', onPressed: () => Navigator.pop(context)),
      ],
    ),
  );

  Future<void> _chooseTopic(Map<String, TopicState> states) async {
    final picked = await _pickTopic(_options(states));
    if (picked == null || !mounted) return;
    setState(() => _topicId = picked.isEmpty ? null : picked);
  }

  void _toast(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  void _leave() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/sinav/yanlislar');
    }
  }

  Future<void> _save() async {
    if (_busy) return;
    setState(() => _submitted = true);
    if (_length == 0 || _length > maxMistakeNote) return;
    setState(() => _busy = true);
    final controller = ref.read(mistakesControllerProvider);
    final existing = widget.existing;
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (existing == null) {
        await controller.add(
          course: _course,
          topicId: _topicId,
          note: _note.text,
          source: _source,
        );
      } else {
        // The latest stored mistake, not the one the form opened with: a
        // review made meanwhile keeps its step and due day.
        final latest = await MistakesRepo(ref.read(dbProvider))
            .get(existing.id);
        if (latest == null) {
          if (!mounted) return;
          setState(() => _busy = false);
          _toast('Yanlış bulunamadı.');
          return;
        }
        await controller.update(
          latest.copyWith(
            course: _course,
            topicId: _topicId,
            note: _note.text,
            source: _source,
          ),
        );
      }
    } on Object {
      if (!mounted) return;
      setState(() => _busy = false);
      _toast('Kaydedilemedi, tekrar dene.');
      return;
    }
    if (existing == null) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Yanlış eklendi. Yarın tekrar sırası gelir.'),
        ),
      );
    }
    if (!mounted) return;
    _leave();
  }

  Future<void> _delete() async {
    final ok = await confirmKeseRemoval(
      context,
      title: 'Yanlışı sil?',
      body: 'Bu yanlış defterden silinir.',
      action: 'Sil',
    );
    if (!ok || !mounted) return;
    // Taken before the await: the screen swaps the form for "not found" as
    // soon as the mistake is gone, which may dispose this state before the
    // delete returns.
    final router = GoRouter.of(context);
    try {
      await ref.read(mistakesControllerProvider).delete(widget.existing!.id);
    } on Object {
      if (mounted) _toast('Silinemedi, tekrar dene.');
      return;
    }
    if (router.canPop()) {
      router.pop();
    } else {
      router.go('/sinav/yanlislar');
    }
  }

  @override
  Widget build(BuildContext context) {
    final states =
        ref.watch(topicStatesProvider).value ?? const <String, TopicState>{};
    final error = _noteError;
    return CalmErrors(
      child: SingleChildScrollView(
        key: const ValueKey('yanlis-form'),
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const MeskLabel('Ders'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final c in ExamCourse.values)
                  ChoiceChip(
                    key: ValueKey('y-course-${c.name}'),
                    label: Text(c.label),
                    selected: _course == c,
                    side: _course == c ? meskSelectedChipSide : null,
                    onSelected: (_) => setState(() {
                      if (_course != c) _topicId = null;
                      _course = c;
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            MeskCard(
              key: const ValueKey('y-topic'),
              onTap: () => _chooseTopic(states),
              child: Row(
                spacing: 12,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 4,
                      children: [
                        const Text(
                          'Konu (isteğe bağlı)',
                          style: MeskType.caption,
                        ),
                        Text(_topicLabel(states), style: MeskType.body15),
                      ],
                    ),
                  ),
                  const PixelIcon(
                    PixelGlyph.expandMore,
                    color: MeskColors.muted,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            MeskCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    key: const ValueKey('y-note'),
                    controller: _note,
                    minLines: 3,
                    maxLines: 6,
                    keyboardType: TextInputType.multiline,
                    textCapitalization: TextCapitalization.sentences,
                    style: MeskType.body15,
                    decoration: calmErrors(
                      InputDecoration(
                        labelText: 'Not',
                        counterText: '',
                        errorText: error,
                      ),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 4),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                      '$_length/$maxMistakeNote',
                      style: MeskType.caption,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            const MeskLabel('Kaynak'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final s in MistakeSource.values)
                  ChoiceChip(
                    key: ValueKey('y-source-${s.name}'),
                    label: Text(s.label),
                    selected: _source == s,
                    side: _source == s ? meskSelectedChipSide : null,
                    onSelected: (_) => setState(() => _source = s),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            MeskPrimaryButton(
              key: const ValueKey('y-save'),
              label: 'Kaydet',
              onPressed: _busy ? null : _save,
            ),
            if (widget.existing != null) ...[
              const SizedBox(height: 12),
              MeskSecondaryButton(
                key: const ValueKey('y-delete'),
                label: 'Sil',
                onPressed: _delete,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// One choice of the topic dialog, 44 px tall at least.
class _Option extends StatelessWidget {
  const _Option({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44),
      child: Row(
        spacing: 8,
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                label,
                style: selected
                    ? MeskType.body15.copyWith(color: MeskColors.accent)
                    : MeskType.body15,
              ),
            ),
          ),
          if (selected)
            const PixelIcon(PixelGlyph.check, color: MeskColors.accent),
        ],
      ),
    ),
  );
}
