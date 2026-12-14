import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../data/exam_repos.dart';
import '../../domain/day.dart';
import '../../domain/exam/exam_models.dart';
import '../../domain/exam/exam_template.dart';
import '../../domain/format.dart';
import '../../domain/models.dart';
import '../../domain/stats.dart';
import '../../ui/pixel/pixel_glyphs.dart';
import '../../ui/pixel/pixel_icon.dart';
import '../../ui/theme.dart';
import '../../ui/widgets/buttons.dart';
import '../../ui/widgets/field_order.dart';
import '../../ui/widgets/mesk_card.dart';
import '../kese/money_entry_sheet.dart' show CalmErrors, calmErrors;
import '../skills/skills_controller.dart';

/// A target net as typed: a comma or a dot for the decimals. Empty reads as
/// "no target"; [Object] is the parsed value or [_bad] when it does not read
/// or falls outside 0..[max].
const Object _bad = Object();

Object? _parseTarget(String text, int max) {
  final t = text.trim();
  if (t.isEmpty) return null;
  final v = double.tryParse(t.replaceAll(',', '.'));
  return v == null || v < 0 || v > max ? _bad : v;
}

int? _parseCount(String text) {
  final v = int.tryParse(text.trim());
  return v != null && v >= 1 && v <= maxCountOverride ? v : null;
}

String _targetText(double? v) {
  if (v == null) return '';
  return (v == v.roundToDouble() ? '${v.round()}' : '$v').replaceFirst(
    '.',
    ',',
  );
}

/// "Sınav kurulumu": the exam date, target nets, the skill behind each
/// course and the question counts. [enableOnSave] is set when it was opened
/// by turning exam mode on, so "Kaydet" also enables it.
class SetupScreen extends ConsumerWidget {
  const SetupScreen({super.key, this.enableOnSave = false});

  final bool enableOnSave;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(examSettingsProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Sınav kurulumu', style: MeskType.sectionTitle),
      ),
      // The form reads its start values once, when the stored ones arrive.
      body: settings.hasValue
          ? _SetupForm(initial: settings.value, enableOnSave: enableOnSave)
          : const SizedBox.shrink(),
    );
  }
}

class _SetupForm extends ConsumerStatefulWidget {
  const _SetupForm({required this.initial, required this.enableOnSave});

  final ExamSettings? initial;
  final bool enableOnSave;

  @override
  ConsumerState<_SetupForm> createState() => _SetupFormState();
}

class _SetupFormState extends ConsumerState<_SetupForm> {
  late final ExamSettings _base = widget.initial ?? ExamSettings();
  late final _tyt = TextEditingController(text: _targetText(_base.targetTyt));
  late final _ayt = TextEditingController(text: _targetText(_base.targetAyt));
  late LocalDay? _date = _base.examDate;
  late Map<ExamCourse, String> _links = {..._base.links};

  /// One controller per `'<sectionId>.<course>'`, kept while the section is
  /// collapsed.
  late final Map<String, TextEditingController> _counts = {
    for (final s in sozSections(overrides: _base.countOverrides))
      for (final c in s.courses.entries)
        '${s.id}.${c.key.name}': TextEditingController(text: '${c.value}'),
  };
  bool _countsOpen = false;
  bool _busy = false;
  final FieldOrder _order = FieldOrder();

  @override
  void dispose() {
    _tyt.dispose();
    _ayt.dispose();
    _order.dispose();
    for (final c in _counts.values) {
      c.dispose();
    }
    super.dispose();
  }

  Object? get _tytValue => _parseTarget(_tyt.text, maxTargetTyt);
  Object? get _aytValue => _parseTarget(_ayt.text, maxTargetAyt);

  bool get _valid =>
      !identical(_tytValue, _bad) &&
      !identical(_aytValue, _bad) &&
      _counts.values.every((c) => _parseCount(c.text) != null);

  void _changed([String? _]) => setState(() {});

  Future<void> _pickDate() async {
    final today = await ref.read(todayProvider.future);
    if (!mounted) return;
    final current = _date;
    final initial = current != null && current.compareTo(today) >= 0
        ? current
        : today;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial.toDateTime(),
      firstDate: today.toDateTime(),
      lastDate: DateTime(today.year + 2, today.month, today.day),
    );
    if (picked == null || !mounted) return;
    setState(() => _date = LocalDay(picked.year, picked.month, picked.day));
  }

  List<Skill> get _skills => ref.read(skillsProvider).value ?? const [];

  Skill? _linkedSkill(ExamCourse course) {
    final id = _links[course];
    if (id == null) return null;
    for (final s in _skills) {
      if (s.id == id && !s.archived) return s;
    }
    return null;
  }

  void _link(ExamCourse course, String skillId) {
    setState(() {
      _links = {
        for (final e in _links.entries)
          if (e.value != skillId) e.key: e.value,
        course: skillId,
      };
    });
  }

  Future<void> _pickSkill(ExamCourse course) async {
    final taken = {
      for (final e in _links.entries)
        if (e.key != course) e.value,
    };
    final choices = [
      for (final s in _skills)
        if (!s.archived && !taken.contains(s.id)) s,
    ];
    final current = _linkedSkill(course)?.id;
    final picked = await showModalBottomSheet<_Pick>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: MeskColors.surface,
      builder: (context) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.symmetric(vertical: 12),
        children: [
          for (final s in choices)
            ListTile(
              minTileHeight: 48,
              title: Text(s.name, style: MeskType.body15),
              trailing: s.id == current
                  ? const PixelIcon(PixelGlyph.check, color: MeskColors.accent)
                  : null,
              onTap: () => Navigator.pop(context, _Pick.skill(s.id)),
            ),
          if (_links.containsKey(course))
            ListTile(
              minTileHeight: 48,
              title: const Text('Bağlantıyı kaldır', style: MeskType.body15),
              onTap: () => Navigator.pop(context, const _Pick.unlink()),
            ),
          ListTile(
            minTileHeight: 48,
            title: Text(
              'Yeni yetenek: ${course.label}',
              style: MeskType.body15,
            ),
            onTap: () => Navigator.pop(context, const _Pick.create()),
          ),
        ],
      ),
    );
    if (picked == null || !mounted) return;
    switch (picked.kind) {
      case _PickKind.skill:
        _link(course, picked.skillId!);
      case _PickKind.unlink:
        setState(() => _links = {..._links}..remove(course));
      case _PickKind.create:
        await _createFor(course);
    }
  }

  /// Links the same-name skill when there is one, else makes it.
  Future<void> _createFor(ExamCourse course) async {
    final name = trLower(course.label);
    Skill? same;
    for (final s in _skills) {
      if (!s.archived && trLower(s.name) == name) {
        same = s;
        break;
      }
    }
    try {
      final id =
          same?.id ??
          await ref
              .read(skillsControllerProvider)
              .create(name: course.label, primary: Stat.zihin);
      if (mounted) _link(course, id);
    } on Object {
      _failed();
    }
  }

  void _failed() {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Kaydedilemedi, tekrar dene.')),
    );
  }

  void _resetCounts() {
    for (final s in sozSections()) {
      for (final c in s.courses.entries) {
        _counts['${s.id}.${c.key.name}']!.text = '${c.value}';
      }
    }
    setState(() {});
  }

  Future<void> _save() async {
    if (!_valid || _busy) return;
    setState(() => _busy = true);
    final overrides = <String, int>{
      for (final s in sozSections())
        for (final c in s.courses.entries)
          if (_parseCount(_counts['${s.id}.${c.key.name}']!.text) case final v?
              when v != c.value)
            '${s.id}.${c.key.name}': v,
    };
    try {
      await ExamMetaRepo(ref.read(dbProvider)).putSettings(
        _base.copyWith(
          // The first save turns the mode on, whichever way setup was
          // opened; later saves from the Kurulum row leave it as it was.
          enabled: widget.enableOnSave || widget.initial == null
              ? true
              : _base.enabled,
          examDate: _date,
          targetTyt: _tytValue as double?,
          targetAyt: _aytValue as double?,
          links: _links,
          countOverrides: overrides,
        ),
      );
    } on Object {
      if (mounted) setState(() => _busy = false);
      _failed();
      return;
    }
    if (!mounted) return;
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/ayarlar');
    }
  }

  Widget _targetField(
    String key,
    TextEditingController c,
    String label,
    int max,
  ) {
    final invalid = identical(_parseTarget(c.text, max), _bad);
    return TextField(
      key: ValueKey(key),
      controller: c,
      focusNode: _order.node(key),
      textInputAction: _order.action(key),
      onEditingComplete: _order.onEditingComplete(key),
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[0-9.,]'))],
      style: MeskType.body15,
      decoration: calmErrors(
        InputDecoration(
          labelText: label,
          helperText: 'İsteğe bağlı',
          errorText: invalid ? '0 ile $max arasında olmalı' : null,
        ),
      ),
      onChanged: _changed,
    );
  }

  Widget _courseRow(ExamCourse course) {
    final linked = _linkedSkill(course);
    return InkWell(
      key: ValueKey('course-${course.name}'),
      onTap: () => _pickSkill(course),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          spacing: 12,
          children: [
            Expanded(child: Text(course.label, style: MeskType.body15)),
            // Both halves are fixed, so every chevron sits at the end.
            Expanded(
              child: Text(
                linked?.name ?? 'bağlı değil',
                textAlign: TextAlign.end,
                style: MeskType.body14.copyWith(
                  fontWeight: FontWeight.w400,
                  color: linked == null ? MeskColors.faint : MeskColors.accent,
                ),
              ),
            ),
            const PixelIcon(PixelGlyph.chevronRight, color: MeskColors.faint),
          ],
        ),
      ),
    );
  }

  Widget _countField(String key, String label) {
    final c = _counts[key]!;
    final invalid = _parseCount(c.text) == null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          spacing: 12,
          children: [
            Expanded(child: Text(label, style: MeskType.body15)),
            SizedBox(
              width: 88,
              child: TextField(
                key: ValueKey('count-$key'),
                controller: c,
                focusNode: _order.node('count-$key'),
                textInputAction: _order.action('count-$key'),
                onEditingComplete: _order.onEditingComplete('count-$key'),
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                maxLength: 2,
                textAlign: TextAlign.end,
                style: MeskType.body15,
                decoration: calmErrors(const InputDecoration(counterText: '')),
                onChanged: _changed,
              ),
            ),
          ],
        ),
        if (invalid)
          const Text(
            '1 ile $maxCountOverride arasında olmalı',
            style: MeskType.caption,
          ),
      ],
    );
  }

  Widget _countsBody() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 8,
    children: [
      for (final s in sozSections()) ...[
        if (s.courses.length == 1)
          _countField('${s.id}.${s.courses.keys.single.name}', s.label)
        else ...[
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              '${s.test.name == 'tyt' ? 'TYT' : 'AYT'} · ${s.label}',
              style: MeskType.sectionTitle,
            ),
          ),
          for (final c in s.courses.keys)
            _countField('${s.id}.${c.name}', c.label),
        ],
      ],
      MeskSecondaryButton(
        key: const ValueKey('exam-counts-reset'),
        label: 'Varsayılana dön',
        onPressed: _resetCounts,
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    // Rebuild when the skills load or change (names, archived).
    ref.watch(skillsProvider);
    final date = _date;
    _order.keys = [
      'target-tyt',
      'target-ayt',
      if (_countsOpen)
        for (final s in sozSections())
          for (final c in s.courses.keys) 'count-${s.id}.${c.name}',
    ];
    return CalmErrors(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Alan: Sözel (SÖZ)', style: MeskType.body15),
            const SizedBox(height: 24),
            const MeskLabel('Sınav tarihi'),
            const SizedBox(height: 8),
            MeskCard(
              key: const ValueKey('exam-date'),
              onTap: _pickDate,
              child: Row(
                spacing: 12,
                children: [
                  Expanded(
                    child: Text(
                      date == null
                          ? 'Tarih seç'
                          : formatDate(date.toDateTime()),
                      style: MeskType.body15,
                    ),
                  ),
                  const PixelIcon(PixelGlyph.event, color: MeskColors.faint),
                ],
              ),
            ),
            const SizedBox(height: 24),
            const MeskLabel('Hedef netler'),
            const SizedBox(height: 8),
            _targetField('target-tyt', _tyt, 'TYT hedefi', maxTargetTyt),
            const SizedBox(height: 12),
            _targetField('target-ayt', _ayt, 'AYT hedefi', maxTargetAyt),
            const SizedBox(height: 24),
            const MeskLabel('Dersler ve yetenekler'),
            const SizedBox(height: 8),
            MeskCard(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                children: [
                  for (final (i, c) in ExamCourse.values.indexed) ...[
                    if (i > 0) const Divider(),
                    _courseRow(c),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 24),
            const MeskLabel('Soru sayıları'),
            const SizedBox(height: 8),
            MeskCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 8,
                children: [
                  InkWell(
                    key: const ValueKey('exam-counts-toggle'),
                    onTap: () => setState(() => _countsOpen = !_countsOpen),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 44),
                      child: Row(
                        spacing: 12,
                        children: [
                          const Expanded(
                            child: Text(
                              'Soru sayılarını değiştir',
                              style: MeskType.body15,
                            ),
                          ),
                          PixelIcon(
                            _countsOpen
                                ? PixelGlyph.expandLess
                                : PixelGlyph.expandMore,
                            color: MeskColors.faint,
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (_countsOpen) _countsBody(),
                ],
              ),
            ),
            const SizedBox(height: 28),
            MeskPrimaryButton(
              key: const ValueKey('exam-save'),
              label: 'Kaydet',
              onPressed: _valid && !_busy ? _save : null,
            ),
          ],
        ),
      ),
    );
  }
}

enum _PickKind { skill, unlink, create }

class _Pick {
  const _Pick.skill(String id) : kind = _PickKind.skill, skillId = id;
  const _Pick.unlink() : kind = _PickKind.unlink, skillId = null;
  const _Pick.create() : kind = _PickKind.create, skillId = null;

  final _PickKind kind;
  final String? skillId;
}
