import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../domain/day.dart';
import '../../domain/exam/exam_models.dart';
import '../../domain/exam/exam_template.dart';
import '../../domain/models.dart';
import '../../ui/theme.dart';
import '../../ui/widgets/buttons.dart';
import '../../ui/widgets/mesk_card.dart';
import '../kese/money_entry_sheet.dart' show CalmErrors, calmErrors;

const int _maxSolved = 1000;
final RegExp _digits = RegExp(r'^\d{1,6}$');

/// The typed number; null when empty or unreadable (negative, letters,
/// decimals).
int? _read(String text) {
  final t = text.trim();
  return _digits.hasMatch(t) ? int.parse(t) : null;
}

/// "Soru ekle": a count of solved questions, and optionally how many were
/// right, for today and one course.
class QuestionFormScreen extends ConsumerWidget {
  const QuestionFormScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(todayProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Soru ekle', style: MeskType.sectionTitle),
      ),
      body: today.hasValue
          ? _Form(today: today.value!)
          : const SizedBox.shrink(),
    );
  }
}

class _Form extends ConsumerStatefulWidget {
  const _Form({required this.today});

  final LocalDay today;

  @override
  ConsumerState<_Form> createState() => _FormState();
}

class _FormState extends ConsumerState<_Form> {
  final _solved = TextEditingController();
  final _correct = TextEditingController();
  final _correctFocus = FocusNode();
  ExamCourse _course = ExamCourse.tarih;
  bool _submitted = false;
  bool _busy = false;

  @override
  void dispose() {
    _solved.dispose();
    _correct.dispose();
    _correctFocus.dispose();
    super.dispose();
  }

  int? get _solvedValue {
    final v = _read(_solved.text);
    return v != null && v >= 1 && v <= _maxSolved ? v : null;
  }

  String? get _solvedError {
    final text = _solved.text;
    if (text.trim().isEmpty) return _submitted ? 'Sayı gir.' : null;
    if (_read(text) == null) return 'Geçerli bir sayı gir.';
    return _solvedValue == null ? '1 ile $_maxSolved arasında olmalı' : null;
  }

  /// Null when empty (it is optional) or invalid; see [_correctError].
  int? get _correctValue {
    final v = _read(_correct.text);
    final s = _solvedValue;
    return v != null && s != null && v <= s ? v : null;
  }

  String? get _correctError {
    final text = _correct.text;
    if (text.trim().isEmpty) return null;
    final v = _read(text);
    if (v == null) return 'Geçerli bir sayı gir.';
    final s = _solvedValue;
    return s != null && v > s ? 'Doğru, çözülen sorudan fazla olamaz.' : null;
  }

  bool get _valid =>
      _solvedValue != null &&
      _correctError == null &&
      (_correct.text.trim().isEmpty || _correctValue != null);

  Future<void> _save() async {
    if (_busy) return;
    setState(() => _submitted = true);
    if (!_valid) return;
    setState(() => _busy = true);
    final repo = ref.read(questionLogsRepoProvider);
    final log = QuestionLog(
      id: newId(),
      day: widget.today,
      course: _course,
      solved: _solvedValue!,
      correct: _correct.text.trim().isEmpty ? null : _correctValue,
      createdAt: DateTime.now().toUtc(),
    );
    try {
      await repo.put(log);
    } on Object {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Kaydedilemedi, tekrar dene.')),
      );
      return;
    }
    if (!mounted) return;
    // The app's messenger: the snackbar stays as the form closes. Geri al
    // uses only [repo], as the form is gone by then.
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(
      SnackBar(
        content: const Text('Soru kaydedildi'),
        persist: false,
        action: SnackBarAction(
          label: 'Geri al',
          onPressed: () async {
            try {
              await repo.delete(log.id);
            } on Object {
              messenger.showSnackBar(
                const SnackBar(content: Text('Silinemedi, tekrar dene.')),
              );
            }
          },
        ),
      ),
    );
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/sinav');
    }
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
    child: SingleChildScrollView(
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
                  key: ValueKey('q-course-${c.name}'),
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
                  key: const ValueKey('q-solved'),
                  controller: _solved,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.next,
                  onEditingComplete: _correctFocus.requestFocus,
                  style: MeskType.body15,
                  decoration: calmErrors(
                    const InputDecoration(labelText: 'Çözülen soru'),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                _error(_solvedError),
                const SizedBox(height: 12),
                TextField(
                  key: const ValueKey('q-correct'),
                  controller: _correct,
                  focusNode: _correctFocus,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.done,
                  style: MeskType.body15,
                  decoration: calmErrors(
                    const InputDecoration(labelText: 'Doğru (isteğe bağlı)'),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                _error(_correctError),
              ],
            ),
          ),
          const SizedBox(height: 20),
          MeskPrimaryButton(
            key: const ValueKey('q-save'),
            label: 'Kaydet',
            onPressed: _busy ? null : _save,
          ),
        ],
      ),
    ),
  );
}
