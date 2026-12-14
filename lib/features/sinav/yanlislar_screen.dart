import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../domain/day.dart';
import '../../domain/exam/mistakes.dart';
import '../../domain/exam/topic_models.dart';
import '../../ui/pixel/pixel_glyphs.dart';
import '../../ui/pixel/pixel_icon.dart';
import '../../ui/theme.dart';
import '../../ui/widgets/buttons.dart';
import '../../ui/widgets/mesk_card.dart';
import 'mistakes_controller.dart';

/// "Yanlış defteri": the mistakes due today, the ones waiting for their day
/// and, collapsed, the finished ones.
class YanlislarScreen extends ConsumerStatefulWidget {
  const YanlislarScreen({super.key});

  @override
  ConsumerState<YanlislarScreen> createState() => _YanlislarScreenState();
}

class _YanlislarScreenState extends ConsumerState<YanlislarScreen> {
  bool _showDone = false;

  @override
  Widget build(BuildContext context) {
    final mistakes = ref.watch(mistakesProvider);
    final today = ref.watch(todayProvider);
    final ready = mistakes.hasValue && today.hasValue;
    // A notification tap opens this page with nothing under it: back then
    // goes to Sınav (Bugün when exam mode is off) instead of leaving the app.
    return PopScope(
      canPop: GoRouter.maybeOf(context)?.canPop() ?? true,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _goBack(context);
      },
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          leading: IconButton(
            tooltip: 'Geri',
            icon: const PixelIcon(PixelGlyph.chevronLeft),
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
            onPressed: () => _goBack(context),
          ),
          title: const Text('Yanlış defteri', style: MeskType.sectionTitle),
        ),
        body: !ready
            ? const SizedBox.shrink()
            : _body(context, mistakes.value!, today.value!),
      ),
    );
  }

  void _goBack(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(ref.read(examEnabledProvider) ? '/sinav' : '/bugun');
    }
  }

  Widget _body(BuildContext context, List<Mistake> all, LocalDay today) {
    if (all.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          key: const ValueKey('yanlislar-screen'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Henüz yanlış yok.', style: MeskType.body15),
            const SizedBox(height: 16),
            _addButton(context),
          ],
        ),
      );
    }
    final due = dueOn(all, today);
    final waiting =
        [
          for (final m in all)
            if (!m.done && !m.isDueOn(today)) m,
        ]..sort((a, b) {
          final d = a.dueDay!.compareTo(b.dueDay!);
          return d != 0 ? d : a.createdAt.compareTo(b.createdAt);
        });
    final done = [
      for (final m in all)
        if (m.done) m,
    ]..sort((a, b) => b.doneDay!.compareTo(a.doneDay!));
    return ListView(
      key: const ValueKey('yanlislar-screen'),
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      children: [
        const MeskLabel('Bugün tekrar'),
        const SizedBox(height: 8),
        if (due.isEmpty)
          const Text('Bugün tekrar yok.', style: MeskType.body15)
        else
          for (final m in due) MistakeRow(mistake: m, today: today),
        if (waiting.isNotEmpty) ...[
          const SizedBox(height: 16),
          const MeskLabel('Sıradakiler'),
          const SizedBox(height: 8),
          for (final m in waiting) MistakeRow(mistake: m, today: today),
        ],
        if (done.isNotEmpty) ...[
          const SizedBox(height: 8),
          _DoneToggle(
            count: done.length,
            open: _showDone,
            onTap: () => setState(() => _showDone = !_showDone),
          ),
          if (_showDone) ...[
            const SizedBox(height: 8),
            for (final m in done) MistakeRow(mistake: m, today: today),
          ],
        ],
        const SizedBox(height: 8),
        _addButton(context),
      ],
    );
  }

  Widget _addButton(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: MeskPrimaryButton(
      key: const ValueKey('yanlis-add'),
      label: 'Yanlış ekle',
      onPressed: () => context.push('/sinav/yanlis/yeni'),
    ),
  );
}

class _DoneToggle extends StatelessWidget {
  const _DoneToggle({
    required this.count,
    required this.open,
    required this.onTap,
  });

  final int count;
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    key: const ValueKey('yanlis-done-toggle'),
    onTap: onTap,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44),
      child: Row(
        spacing: 8,
        children: [
          Expanded(
            child: Text('Tamamlananlar ($count)', style: MeskType.body15),
          ),
          PixelIcon(
            open ? PixelGlyph.expandLess : PixelGlyph.expandMore,
            color: MeskColors.muted,
          ),
        ],
      ),
    ),
  );
}

/// One mistake: where it came from, the note and its review step. A due one
/// also has the two review buttons.
class MistakeRow extends ConsumerStatefulWidget {
  MistakeRow({required this.mistake, required this.today})
    : super(key: ValueKey('mistake-${mistake.id}'));

  final Mistake mistake;
  final LocalDay today;

  @override
  ConsumerState<MistakeRow> createState() => _MistakeRowState();
}

class _MistakeRowState extends ConsumerState<MistakeRow> {
  bool _busy = false;

  Future<void> _act(
    Future<Mistake> Function(MistakesController c, String id) f,
  ) async {
    if (_busy) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final next = await f(
        ref.read(mistakesControllerProvider),
        widget.mistake.id,
      );
      if (next.done) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Tamamlandı. Bu yanlış artık sorulmayacak.'),
          ),
        );
      }
    } on Object {
      messenger.showSnackBar(
        const SnackBar(content: Text('Kaydedilemedi, tekrar dene.')),
      );
    }
    if (mounted) setState(() => _busy = false);
  }

  /// "Tarih · Konu", the course alone without a topic.
  String _where(Map<String, TopicState> states) {
    final m = widget.mistake;
    final id = m.topicId;
    if (id != null) {
      for (final t in topicsFor(m.course, states)) {
        if (t.id == id) return '${m.course.label} · ${t.name}';
      }
    }
    return m.course.label;
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.mistake;
    final states =
        ref.watch(topicStatesProvider).value ?? const <String, TopicState>{};
    final due = m.isDueOn(widget.today);
    final days = m.dueDay == null ? 0 : widget.today.daysUntil(m.dueDay!);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: MeskCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => context.push('/sinav/yanlis/${m.id}'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 6,
                children: [
                  Text(_where(states), style: MeskType.caption),
                  Text(
                    m.note,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: MeskType.body15,
                  ),
                  Wrap(
                    spacing: 12,
                    runSpacing: 2,
                    children: [
                      Text(m.source.label, style: MeskType.caption),
                      Text(
                        'Adım ${m.step + 1}/${reviewIntervals.length}',
                        style: MeskType.caption,
                      ),
                      if (!m.done && !due)
                        Text(
                          days == 1 ? 'Yarın' : '$days gün sonra',
                          style: MeskType.caption,
                        ),
                    ],
                  ),
                ],
              ),
            ),
            if (due) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  MeskPrimaryButton(
                    key: ValueKey('mistake-review-${m.id}'),
                    label: 'Tekrar ettim',
                    onPressed: _busy
                        ? null
                        : () => _act((c, id) => c.reviewed(id)),
                  ),
                  MeskSecondaryButton(
                    key: ValueKey('mistake-fail-${m.id}'),
                    label: 'Yine yapamadım',
                    onPressed: _busy
                        ? null
                        : () => _act((c, id) => c.failed(id)),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
