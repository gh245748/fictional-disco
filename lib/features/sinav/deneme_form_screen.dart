import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../data/exam_repos.dart';
import '../../domain/day.dart';
import '../../domain/exam/exam_models.dart';
import '../../domain/exam/exam_template.dart';
import '../../domain/exam/net.dart';
import '../../domain/format.dart';
import '../../domain/models.dart';
import '../../ui/pixel/pixel_glyphs.dart';
import '../../ui/pixel/pixel_icon.dart';
import '../../ui/theme.dart';
import '../../ui/widgets/buttons.dart';
import '../../ui/widgets/field_order.dart';
import '../../ui/widgets/mesk_card.dart';
import '../../ui/widgets/pixel_switch.dart';
import '../kese/money_entry_sheet.dart' show CalmErrors, calmErrors;

const int _maxBransQuestions = 200;
final RegExp _digits = RegExp(r'^\d{1,6}$');

String overflowMessage(int n) => 'Doğru + yanlış en fazla $n olabilir.';

/// One field's value: null when empty or unreadable (a negative number,
/// letters or decimals do not read).
int? _read(String text) {
  final t = text.trim();
  return _digits.hasMatch(t) ? int.parse(t) : null;
}

String? _fieldError(String text, {required bool submitted}) {
  if (text.trim().isEmpty) return submitted ? 'Sayı gir.' : null;
  return _read(text) == null ? 'Geçerli bir sayı gir.' : null;
}

/// Doğru and Yanlış of one block against its question count.
class _Pair {
  const _Pair(this.correct, this.wrong, this.error);

  final int? correct;
  final int? wrong;
  final String? error;

  bool get ok => correct != null && wrong != null;
}

/// A block as it is filled: a section, with the courses it can split into.
class _Block {
  const _Block(this.id, this.label, this.courses, this.questions);

  final String id;
  final String label;

  /// Course -> question count; one entry or none when it cannot split.
  final Map<ExamCourse, int> courses;
  final int questions;

  bool get canSplit => courses.length > 1;
}

/// The deneme form: new (with [type]) or an edit of [examId].
class DenemeFormScreen extends ConsumerWidget {
  const DenemeFormScreen({
    super.key,
    this.type = ExamTestType.tyt,
    this.examId,
  });

  final ExamTestType type;
  final String? examId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(examSettingsProvider);
    final today = ref.watch(todayProvider);
    final exams = ref.watch(mockExamsProvider);
    final ready =
        settings.hasValue &&
        today.hasValue &&
        (examId == null || exams.hasValue);
    MockExam? exam;
    if (ready && examId != null) {
      for (final e in exams.value!) {
        if (e.id == examId) exam = e;
      }
    }
    final missing = ready && examId != null && exam == null;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          examId == null ? 'Yeni deneme' : 'Denemeyi düzenle',
          style: MeskType.sectionTitle,
        ),
      ),
      body: !ready
          ? const SizedBox.shrink()
          : missing
          ? const Padding(
              padding: EdgeInsets.all(20),
              child: Text('Deneme bulunamadı.', style: MeskType.body15),
            )
          : _Form(
              exam: exam,
              type: exam?.type ?? type,
              overrides: settings.value?.countOverrides ?? const {},
              today: today.value!,
            ),
    );
  }
}

class _Form extends ConsumerStatefulWidget {
  const _Form({
    required this.exam,
    required this.type,
    required this.overrides,
    required this.today,
  });

  final MockExam? exam;
  final ExamTestType type;
  final Map<String, int> overrides;
  final LocalDay today;

  @override
  ConsumerState<_Form> createState() => _FormState();
}

class _FormState extends ConsumerState<_Form> {
  late ExamTestType _type = widget.type;
  late LocalDay _day = widget.exam?.day ?? widget.today;
  late final _name = TextEditingController(text: widget.exam?.name ?? '');
  late ExamCourse _course = widget.exam?.course ?? ExamCourse.tarih;
  final Map<String, TextEditingController> _fields = {};
  final Set<String> _split = {};

  /// Section Doğru / Yanlış as typed before "Derslere ayır" was turned on,
  /// brought back if it is turned off again.
  final Map<String, (String, String)> _stash = {};
  final FieldOrder _order = FieldOrder();
  late final List<_Block> _snapshot = _snapshotBlocks();
  bool _submitted = false;
  bool _busy = false;

  bool get _editing => widget.exam != null;

  @override
  void initState() {
    super.initState();
    final e = widget.exam;
    if (e == null) return;
    for (final s in e.sections) {
      _put('sec-${s.sectionId}-d', s.correct);
      _put('sec-${s.sectionId}-y', s.wrong);
      final split = s.split;
      if (split == null) continue;
      _split.add(s.sectionId);
      for (final c in split.entries) {
        _put('c-${s.sectionId}-${c.key.name}-d', c.value.correct);
        _put('c-${s.sectionId}-${c.key.name}-y', c.value.wrong);
      }
    }
    final r = e.result;
    if (r != null) {
      _put('brans-q', r.questions);
      _put('brans-d', r.correct);
      _put('brans-y', r.wrong);
    }
  }

  void _put(String key, int v) => _c(key).text = '$v';

  TextEditingController _c(String key) =>
      _fields.putIfAbsent(key, TextEditingController.new);

  @override
  void dispose() {
    _name.dispose();
    _order.dispose();
    for (final c in _fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  /// Blocks for an edit: the saved counts, not the current template.
  List<_Block> _snapshotBlocks() {
    final e = widget.exam;
    if (e == null) return const [];
    final template = {for (final s in sozSections()) s.id: s};
    final current = {
      for (final s in sozSections(overrides: widget.overrides)) s.id: s,
    };
    return [
      for (final s in e.sections)
        _Block(
          s.sectionId,
          template[s.sectionId]?.label ?? s.sectionId,
          s.split != null
              ? {for (final c in s.split!.entries) c.key: c.value.questions}
              : (current[s.sectionId]?.questions == s.questions
                    ? current[s.sectionId]!.courses
                    : const {}),
          s.questions,
        ),
    ];
  }

  List<_Block> get _blocks {
    if (_type == ExamTestType.brans) return const [];
    if (_editing) return _snapshot;
    return [
      for (final s in sectionsFor(_type, overrides: widget.overrides))
        _Block(s.id, s.label, s.courses, s.questions),
    ];
  }

  _Pair _pair(String dKey, String yKey, int n) {
    final d = _c(dKey).text;
    final y = _c(yKey).text;
    final error =
        _fieldError(d, submitted: _submitted) ??
        _fieldError(y, submitted: _submitted);
    final c = _read(d);
    final w = _read(y);
    if (c == null || w == null) return _Pair(null, null, error);
    if (c + w > n) return _Pair(null, null, overflowMessage(n));
    return _Pair(c, w, null);
  }

  _Pair _sectionPair(_Block b) {
    if (!_split.contains(b.id)) {
      return _pair('sec-${b.id}-d', 'sec-${b.id}-y', b.questions);
    }
    final pairs = _coursePairs(b).values;
    if (!pairs.every((p) => p.ok)) return const _Pair(null, null, null);
    return _Pair(
      pairs.fold<int>(0, (a, p) => a + p.correct!),
      pairs.fold<int>(0, (a, p) => a + p.wrong!),
      null,
    );
  }

  Map<ExamCourse, _Pair> _coursePairs(_Block b) => {
    for (final c in b.courses.entries)
      c.key: _pair(
        'c-${b.id}-${c.key.name}-d',
        'c-${b.id}-${c.key.name}-y',
        c.value,
      ),
  };

  int? get _bransQuestions {
    final q = _read(_c('brans-q').text);
    return q != null && q >= 1 && q <= _maxBransQuestions ? q : null;
  }

  String? get _bransQuestionError {
    final text = _c('brans-q').text;
    final e = _fieldError(text, submitted: _submitted);
    if (e != null) return e;
    if (text.trim().isNotEmpty && _bransQuestions == null) {
      return '1 ile $_maxBransQuestions arasında olmalı';
    }
    return null;
  }

  _Pair get _bransPair {
    final q = _bransQuestions;
    if (q == null) return const _Pair(null, null, null);
    return _pair('brans-d', 'brans-y', q);
  }

  double get _total {
    if (_type == ExamTestType.brans) {
      final p = _bransPair;
      return p.ok ? examNet(p.correct!, p.wrong!) : 0;
    }
    var sum = 0.0;
    for (final b in _blocks) {
      final p = _sectionPair(b);
      if (p.ok) sum += examNet(p.correct!, p.wrong!);
    }
    return sum;
  }

  /// Keeps the read-only section sums of split sections up to date.
  void _changed([String? _]) {
    for (final b in _blocks) {
      if (!_split.contains(b.id)) continue;
      final p = _sectionPair(b);
      _c('sec-${b.id}-d').text = p.ok ? '${p.correct}' : '';
      _c('sec-${b.id}-y').text = p.ok ? '${p.wrong}' : '';
    }
    setState(() {});
  }

  void _toggleSplit(String id, bool on) {
    final d = _c('sec-$id-d');
    final y = _c('sec-$id-y');
    if (on) {
      _stash[id] = (d.text, y.text);
      _split.add(id);
    } else {
      _split.remove(id);
      if (_stash.remove(id) case (final dText, final yText)) {
        d.text = dText;
        y.text = yText;
      }
    }
    _changed();
  }

  /// The editable number fields in visual order, after the name.
  List<String> _fieldKeys(List<_Block> blocks) => [
    'deneme-name',
    if (_type == ExamTestType.brans) ...[
      'brans-q',
      'brans-d',
      'brans-y',
    ] else
      for (final b in blocks)
        if (_split.contains(b.id))
          for (final c in b.courses.keys) ...[
            'c-${b.id}-${c.name}-d',
            'c-${b.id}-${c.name}-y',
          ]
        else ...['sec-${b.id}-d', 'sec-${b.id}-y'],
  ];

  Future<void> _pickDate() async {
    final today = widget.today;
    final picked = await showDatePicker(
      context: context,
      initialDate: _day.toDateTime(),
      firstDate: today.addDays(-3 * 366).toDateTime(),
      lastDate: (_day.compareTo(today) > 0 ? _day : today).toDateTime(),
    );
    if (picked == null || !mounted) return;
    setState(() => _day = LocalDay(picked.year, picked.month, picked.day));
  }

  MockExam? _build() {
    final name = _name.text.trim();
    final id = widget.exam?.id ?? newId();
    final createdAt = widget.exam?.createdAt ?? DateTime.now().toUtc();
    if (_type == ExamTestType.brans) {
      final p = _bransPair;
      final q = _bransQuestions;
      if (!p.ok || q == null) return null;
      return MockExam(
        id: id,
        type: _type,
        day: _day,
        name: name.isEmpty ? null : name,
        sections: const [],
        course: _course,
        result: CourseResult(
          questions: q,
          correct: p.correct!,
          wrong: p.wrong!,
        ),
        createdAt: createdAt,
      );
    }
    final sections = <SectionResult>[];
    for (final b in _blocks) {
      final p = _sectionPair(b);
      if (!p.ok) return null;
      Map<ExamCourse, CourseResult>? split;
      if (_split.contains(b.id)) {
        split = {
          for (final c in _coursePairs(b).entries)
            c.key: CourseResult(
              questions: b.courses[c.key]!,
              correct: c.value.correct!,
              wrong: c.value.wrong!,
            ),
        };
      }
      sections.add(
        SectionResult(
          sectionId: b.id,
          questions: b.questions,
          correct: p.correct!,
          wrong: p.wrong!,
          split: split,
        ),
      );
    }
    return MockExam(
      id: id,
      type: _type,
      day: _day,
      name: name.isEmpty ? null : name,
      sections: sections,
      createdAt: createdAt,
    );
  }

  Future<void> _save() async {
    if (_busy) return;
    setState(() => _submitted = true);
    final exam = _build();
    if (exam == null) return;
    setState(() => _busy = true);
    try {
      await MockExamsRepo(ref.read(dbProvider)).put(exam);
    } on Object {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Kaydedilemedi, tekrar dene.')),
      );
      return;
    }
    if (!mounted) return;
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/sinav/denemeler');
    }
  }

  Widget _numField(String key, String label, {bool readOnly = false}) =>
      TextField(
        key: ValueKey(key),
        controller: _c(key),
        focusNode: _order.node(key),
        readOnly: readOnly,
        // The sums of a split section are skipped by "next" and taps.
        canRequestFocus: !readOnly,
        textInputAction: _order.action(key),
        onEditingComplete: _order.onEditingComplete(key),
        keyboardType: TextInputType.number,
        style: MeskType.body15.copyWith(
          color: readOnly ? MeskColors.muted : null,
        ),
        decoration: calmErrors(InputDecoration(labelText: label)),
        onChanged: _changed,
      );

  Widget _pairFields(String dKey, String yKey, {bool readOnly = false}) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 12,
    children: [
      Expanded(child: _numField(dKey, 'Doğru', readOnly: readOnly)),
      Expanded(child: _numField(yKey, 'Yanlış', readOnly: readOnly)),
    ],
  );

  Widget _error(String? text) => text == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            text,
            style: MeskType.caption.copyWith(color: MeskColors.danger),
          ),
        );

  Widget _liveLine(_Pair p, int n) => p.ok
      ? Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            'Boş ${n - p.correct! - p.wrong!} · '
            'Net ${formatNet(examNet(p.correct!, p.wrong!))}',
            style: MeskType.caption,
          ),
        )
      : const SizedBox.shrink();

  Widget _sectionBlock(_Block b) {
    final split = _split.contains(b.id);
    final pair = _sectionPair(b);
    final courses = split ? _coursePairs(b) : const <ExamCourse, _Pair>{};
    return MeskCard(
      key: ValueKey('block-${b.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(b.label, style: MeskType.sectionTitle),
          Text('${b.questions} soru', style: MeskType.caption),
          const SizedBox(height: 8),
          _pairFields('sec-${b.id}-d', 'sec-${b.id}-y', readOnly: split),
          if (!split) _error(pair.error),
          _liveLine(pair, b.questions),
          if (b.canSplit) ...[
            const SizedBox(height: 4),
            PixelSwitchTile(
              key: ValueKey('split-${b.id}'),
              value: split,
              onChanged: (v) => _toggleSplit(b.id, v),
              title: const Text('Derslere ayır', style: MeskType.body15),
            ),
          ],
          if (split)
            for (final c in b.courses.entries) ...[
              const SizedBox(height: 8),
              Text('${c.key.label} · ${c.value} soru', style: MeskType.body14),
              const SizedBox(height: 4),
              _pairFields(
                'c-${b.id}-${c.key.name}-d',
                'c-${b.id}-${c.key.name}-y',
              ),
              _error(courses[c.key]!.error),
            ],
        ],
      ),
    );
  }

  Widget _bransBlock() {
    final p = _bransPair;
    final q = _bransQuestions;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const MeskLabel('Ders'),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            for (final c in ExamCourse.values)
              ChoiceChip(
                key: ValueKey('brans-course-${c.name}'),
                label: Text(c.label),
                selected: _course == c,
                side: _course == c ? meskSelectedChipSide : null,
                onSelected: (_) => setState(() => _course = c),
              ),
          ],
        ),
        const SizedBox(height: 16),
        MeskCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                key: const ValueKey('brans-q'),
                controller: _c('brans-q'),
                focusNode: _order.node('brans-q'),
                textInputAction: _order.action('brans-q'),
                onEditingComplete: _order.onEditingComplete('brans-q'),
                keyboardType: TextInputType.number,
                style: MeskType.body15,
                decoration: calmErrors(
                  const InputDecoration(labelText: 'Soru sayısı'),
                ),
                onChanged: _changed,
              ),
              _error(_bransQuestionError),
              const SizedBox(height: 8),
              _pairFields('brans-d', 'brans-y'),
              _error(q == null ? null : p.error),
              if (q != null) _liveLine(p, q),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final blocks = _blocks;
    _order.keys = _fieldKeys(blocks);
    return CalmErrors(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!_editing) ...[
              Wrap(
                spacing: 8,
                children: [
                  for (final (t, label) in const [
                    (ExamTestType.tyt, 'TYT'),
                    (ExamTestType.ayt, 'AYT'),
                    (ExamTestType.brans, 'Branş'),
                  ])
                    ChoiceChip(
                      key: ValueKey('type-${t.name}'),
                      label: Text(label),
                      selected: _type == t,
                      side: _type == t ? meskSelectedChipSide : null,
                      onSelected: (_) => setState(() => _type = t),
                    ),
                ],
              ),
              const SizedBox(height: 20),
            ],
            const MeskLabel('Tarih'),
            const SizedBox(height: 8),
            MeskCard(
              key: const ValueKey('deneme-date'),
              onTap: _pickDate,
              child: Row(
                spacing: 12,
                children: [
                  Expanded(
                    child: Text(
                      formatDate(_day.toDateTime()),
                      style: MeskType.body15,
                    ),
                  ),
                  const PixelIcon(PixelGlyph.event, color: MeskColors.faint),
                ],
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              key: const ValueKey('deneme-name'),
              controller: _name,
              focusNode: _order.node('deneme-name'),
              textInputAction: _order.action('deneme-name'),
              onEditingComplete: _order.onEditingComplete('deneme-name'),
              maxLength: 60,
              textCapitalization: TextCapitalization.sentences,
              style: MeskType.body15,
              decoration: calmErrors(
                const InputDecoration(
                  labelText: 'Deneme adı (isteğe bağlı)',
                  counterText: '',
                ),
              ),
            ),
            const SizedBox(height: 20),
            if (_type == ExamTestType.brans)
              _bransBlock()
            else
              for (final b in blocks) ...[
                _sectionBlock(b),
                const SizedBox(height: 12),
              ],
            const SizedBox(height: 8),
            Text(
              'Toplam net ${formatNet(_total)}',
              key: const ValueKey('deneme-total'),
              style: MeskType.sectionTitle,
            ),
            const SizedBox(height: 20),
            MeskPrimaryButton(
              key: const ValueKey('deneme-save'),
              label: 'Kaydet',
              onPressed: _busy ? null : _save,
            ),
          ],
        ),
      ),
    );
  }
}
