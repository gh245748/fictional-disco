import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../data/entries_repo.dart';
import '../../data/exam_repos.dart';
import '../../data/log_pipeline.dart';
import '../../domain/day.dart';
import '../../domain/exam/exam_models.dart';
import '../../domain/exam/exam_template.dart';
import '../../domain/format.dart';
import '../../domain/models.dart';
import '../../domain/mosaic.dart';
import '../../domain/stats.dart';
import '../../domain/timer_machine.dart';
import '../../ui/theme.dart';
import '../../ui/widgets/buttons.dart';
import '../../ui/pixel/pixel_glyphs.dart';
import '../../ui/pixel/pixel_icon.dart';
import '../celebrations/celebration_host.dart';
import '../kese/money_entry_sheet.dart' show CalmErrors, calmErrors;
import '../mosaic/mosaic_providers.dart';
import 'timer_controller.dart';

final RegExp _digits = RegExp(r'^\d{1,6}$');
const int _maxSolved = 1000;

/// The typed number; null when unreadable (negative, letters, decimals).
int? _readCount(String text) {
  final t = text.trim();
  return _digits.hasMatch(t) ? int.parse(t) : null;
}

enum SummaryOutcome { saved, tooShort, discarded }

/// The "Oturum özeti" sheet (§5.7) for the active session. Returns what
/// happened, or null when the sheet was dismissed and the session goes on.
Future<SummaryOutcome?> showSessionSummarySheet(BuildContext context) =>
    showModalBottomSheet<SummaryOutcome>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: MeskColors.surface,
      builder: (_) => const SessionSummarySheet(),
    );

class SessionSummarySheet extends ConsumerStatefulWidget {
  const SessionSummarySheet({super.key});

  @override
  ConsumerState<SessionSummarySheet> createState() =>
      _SessionSummarySheetState();
}

class _SessionSummarySheetState extends ConsumerState<SessionSummarySheet> {
  late final TimerMode _mode;
  late final SessionSummary _summary;
  late String _skillId;
  late int _minutes;
  final TextEditingController _note = TextEditingController();
  final TextEditingController _solved = TextEditingController();
  final TextEditingController _correct = TextEditingController();
  bool _busy = false;
  bool _submitted = false;

  /// Whole minutes of work the slider can reach.
  int get _maxMinutes => _summary.workSeconds ~/ 60;

  /// The work time to save: the slider's minutes, or every second when the
  /// slider is at its end.
  int get _seconds =>
      _minutes >= _maxMinutes ? _summary.workSeconds : _minutes * 60;

  @override
  void initState() {
    super.initState();
    _mode = ref.read(timerControllerProvider).mode;
    _summary = ref.read(timerControllerProvider.notifier).preview();
    _skillId = _summary.skillId;
    _minutes = _maxMinutes;
  }

  @override
  void dispose() {
    _note.dispose();
    _solved.dispose();
    _correct.dispose();
    super.dispose();
  }

  /// The course the chosen skill is linked to, while exam mode is on. An
  /// archived skill counts as unlinked, as the setup shows it.
  ExamCourse? get _course {
    final settings = ref.read(examSettingsProvider).value;
    if (settings == null || !settings.enabled) return null;
    final skills = ref.read(skillsProvider).value ?? const <Skill>[];
    if (skills.any((s) => s.id == _skillId && s.archived)) return null;
    return settings.courseForSkill(_skillId);
  }

  /// The valid solved count; null when empty or invalid.
  int? get _solvedValue {
    final v = _readCount(_solved.text);
    return v != null && v >= 1 && v <= _maxSolved ? v : null;
  }

  String? get _solvedError {
    final text = _solved.text;
    if (text.trim().isEmpty) {
      return _submitted && _correct.text.trim().isNotEmpty ? 'Sayı gir.' : null;
    }
    if (_readCount(text) == null) return 'Geçerli bir sayı gir.';
    return _solvedValue == null ? '1 ile $_maxSolved arasında olmalı' : null;
  }

  String? get _correctError {
    final text = _correct.text;
    if (text.trim().isEmpty) return null;
    final v = _readCount(text);
    if (v == null) return 'Geçerli bir sayı gir.';
    final s = _solvedValue;
    return s != null && v > s ? 'Doğru, çözülen sorudan fazla olamaz.' : null;
  }

  /// Whether the question fields (shown only for a linked skill) allow
  /// saving. "Doğru" without "Çözülen soru" is an error too.
  bool get _questionsValid {
    if (_course == null) return true;
    if (_solvedError != null || _correctError != null) return false;
    return _correct.text.trim().isEmpty || _solved.text.trim().isNotEmpty;
  }

  /// Writes the question log of the entry just saved. The pipeline offers no
  /// hook for another store, so this runs right after its transaction. It
  /// uses no `ref`: the sheet may be gone by then (dragged down).
  static Future<void> _saveQuestions({
    required EntriesRepo entries,
    required QuestionLogsRepo logs,
    required int dayStartHour,
    required ExamCourse course,
    required String entryId,
    required int solved,
    required int? correct,
  }) async {
    final entry = await entries.get(entryId);
    if (entry == null) return;
    await logs.put(
      QuestionLog(
        id: 'q-$entryId',
        day: dayOfInstant(entry.startedAt, entry.offsetMinutes, dayStartHour),
        course: course,
        solved: solved,
        correct: correct,
        entryId: entryId,
        createdAt: DateTime.now().toUtc(),
      ),
    );
  }

  Future<void> _save() async {
    if (_busy) return;
    setState(() => _submitted = true);
    if (!_questionsValid) return;
    setState(() => _busy = true);
    // Everything from `ref` is read now, before the first await.
    final ctl = ref.read(timerControllerProvider.notifier);
    final entries = EntriesRepo(ref.read(dbProvider));
    final logs = ref.read(questionLogsRepoProvider);
    final dayStartHour = ref.read(settingsProvider).value?.dayStartHour ?? 0;
    // The course of the skill chosen now, and the typed counts, kept for
    // after the save.
    final course = _course;
    final solved = _solvedValue;
    final correct = _correct.text.trim().isEmpty
        ? null
        : _readCount(_correct.text);
    final entryId = 'timer-${_summary.startedAt.microsecondsSinceEpoch}';
    PipelineResult? saved;
    try {
      await runAndCelebrate(ref, () async {
        // Capped at what the sheet shows, though the timer kept running.
        saved = await ctl.finishAndSave(
          skillId: _skillId,
          trimToSeconds: _seconds,
          note: _note.text,
        );
        return saved ?? const PipelineResult([]);
      });
    } on Object {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Kaydedilemedi, tekrar dene.')),
      );
      return;
    }
    var questionsLost = false;
    if (saved != null && course != null && solved != null) {
      try {
        await _saveQuestions(
          entries: entries,
          logs: logs,
          dayStartHour: dayStartHour,
          course: course,
          entryId: entryId,
          solved: solved,
          correct: correct,
        );
      } on Object {
        questionsLost = true;
      }
    }
    if (!mounted) return;
    if (questionsLost) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Oturum kaydedildi, soru sayısı kaydedilemedi.'),
        ),
      );
    }
    Navigator.pop(
      context,
      saved == null ? SummaryOutcome.tooShort : SummaryOutcome.saved,
    );
  }

  Future<void> _discard() async {
    if (_busy) return;
    if (!_summary.tooShort) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          backgroundColor: MeskColors.surface,
          title: const Text(
            'Oturum kaydedilmeden bitsin mi?',
            style: MeskType.sectionTitle,
          ),
          content: Text(
            '${formatDuration(_summary.workSeconds)} çalışma kaydedilmeyecek.',
            style: MeskType.body14.copyWith(fontWeight: FontWeight.w400),
          ),
          actions: [
            MeskTextButton(
              'Geri dön',
              onPressed: () => Navigator.pop(context, false),
            ),
            MeskTextButton(
              'Bitir',
              color: MeskColors.danger,
              onPressed: () => Navigator.pop(context, true),
            ),
          ],
        ),
      );
      if (!(ok ?? false) || !mounted) return;
    }
    setState(() => _busy = true);
    await ref.read(timerControllerProvider.notifier).discard();
    if (mounted) Navigator.pop(context, SummaryOutcome.discarded);
  }

  @override
  Widget build(BuildContext context) {
    final skills = ref.watch(skillsProvider).value ?? const <Skill>[];
    final choices = [
      for (final s in skills)
        if (!s.archived || s.id == _summary.skillId) s,
    ]..sort((a, b) => trCompare(a.name, b.name));
    final tracked = ref.watch(trackedSecondsProvider).value;
    final tiles = tracked == null ? 0 : tilesGained(tracked, _seconds);
    final skill = skills.where((s) => s.id == _skillId).firstOrNull;
    // No back or tap outside while saving: the sheet waits for the save.
    return PopScope(
      canPop: !_busy,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          24,
          20,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              header: true,
              child: const Text('Oturum özeti', style: MeskType.sectionTitle),
            ),
            const SizedBox(height: 16),
            if (choices.any((s) => s.id == _skillId))
              DropdownButtonFormField<String>(
                key: const ValueKey('summary-skill'),
                initialValue: _skillId,
                isExpanded: true,
                icon: const PixelIcon(
                  PixelGlyph.expandMore,
                  color: MeskColors.muted,
                ),
                decoration: const InputDecoration(labelText: 'Yetenek'),
                dropdownColor: MeskColors.surface,
                style: MeskType.body15,
                items: [
                  for (final s in choices)
                    DropdownMenuItem(value: s.id, child: Text(s.name)),
                ],
                onChanged: (id) => setState(() => _skillId = id ?? _skillId),
              ),
            if (ref.watch(examEnabledProvider) && _course != null)
              _QuestionFields(
                course: _course!,
                solved: _solved,
                correct: _correct,
                solvedError: _solvedError,
                correctError: _correctError,
                onChanged: () => setState(() {}),
              ),
            const SizedBox(height: 20),
            _Row(
              label: 'Çalışma süresi',
              value: Text(formatDuration(_seconds), style: MeskType.body15),
            ),
            if (_maxMinutes > 1)
              SliderTheme(
                data: SliderTheme.of(context)
                    .copyWith(tickMarkShape: SliderTickMarkShape.noTickMark),
                child: Slider(
                  key: const ValueKey('summary-trim'),
                  value: _minutes.toDouble(),
                  min: 1,
                  max: _maxMinutes.toDouble(),
                  divisions: _maxMinutes - 1,
                  activeColor: MeskColors.accent,
                  inactiveColor: MeskColors.track,
                  semanticFormatterCallback: (v) =>
                      formatDuration(v.round() * 60),
                  onChanged: (v) => setState(() => _minutes = v.round()),
                ),
              ),
            if (tiles > 0) _TileGain(tiles: tiles, stat: skill?.primary),
            if (_mode == TimerMode.pomodoro) ...[
              const SizedBox(height: 8),
              _Row(
                label: 'Tamamlanan pomodoro',
                value: Text(
                  '${_summary.pomodoros}',
                  style: MeskType.levelNumber,
                ),
              ),
            ],
            const SizedBox(height: 16),
            TextField(
              key: const ValueKey('summary-note'),
              controller: _note,
              maxLength: 200,
              minLines: 1,
              maxLines: 3,
              textCapitalization: TextCapitalization.sentences,
              style: MeskType.body15,
              decoration: const InputDecoration(
                labelText: 'Not (isteğe bağlı)',
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              spacing: 8,
              children: [
                MeskTextButton('Vazgeç', onPressed: _busy ? null : _discard),
                MeskPrimaryButton(
                  label: 'Kaydet',
                  onPressed: _busy ? null : _save,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// The optional "Çözülen soru" and "Doğru" fields of the linked course.
class _QuestionFields extends StatefulWidget {
  const _QuestionFields({
    required this.course,
    required this.solved,
    required this.correct,
    required this.solvedError,
    required this.correctError,
    required this.onChanged,
  });

  final ExamCourse course;
  final TextEditingController solved;
  final TextEditingController correct;
  final String? solvedError;
  final String? correctError;
  final VoidCallback onChanged;

  @override
  State<_QuestionFields> createState() => _QuestionFieldsState();
}

class _QuestionFieldsState extends State<_QuestionFields> {
  final FocusNode _correctFocus = FocusNode();

  @override
  void dispose() {
    _correctFocus.dispose();
    super.dispose();
  }

  Widget _error(String? text) => text == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            text,
            style: MeskType.caption.copyWith(color: MeskColors.danger),
          ),
        );

  @override
  Widget build(BuildContext context) => CalmErrors(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 16),
        MeskLabel(widget.course.label),
        const SizedBox(height: 4),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            Expanded(
              child: TextField(
                key: const ValueKey('summary-solved'),
                controller: widget.solved,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.next,
                onEditingComplete: _correctFocus.requestFocus,
                style: MeskType.body15,
                decoration: calmErrors(
                  const InputDecoration(labelText: 'Çözülen soru'),
                ),
                onChanged: (_) => widget.onChanged(),
              ),
            ),
            Expanded(
              child: TextField(
                key: const ValueKey('summary-correct'),
                controller: widget.correct,
                focusNode: _correctFocus,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.done,
                style: MeskType.body15,
                decoration: calmErrors(
                  const InputDecoration(labelText: 'Doğru'),
                ),
                onChanged: (_) => widget.onChanged(),
              ),
            ),
          ],
        ),
        _error(widget.solvedError),
        _error(widget.correctError),
      ],
    ),
  );
}

/// "+2 karo" with a small tile in the color the new tiles will take.
class _TileGain extends StatelessWidget {
  const _TileGain({required this.tiles, this.stat});

  final int tiles;

  /// Primary stat of the chosen skill: the color of the new tiles.
  final Stat? stat;

  @override
  Widget build(BuildContext context) {
    final stat = this.stat;
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        spacing: 6,
        children: [
          if (stat != null)
            SizedBox.square(
              dimension: 10,
              child: ColoredBox(color: MeskColors.statTile(stat)),
            ),
          Text(
            '+$tiles karo',
            style: MeskType.caption.copyWith(
              color: MeskColors.accent,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.label, required this.value});

  final String label;
  final Widget value;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 32),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: MeskType.body14.copyWith(
              color: MeskColors.muted,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        value,
      ],
    ),
  );
}
