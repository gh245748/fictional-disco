import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../data/exam_repos.dart';
import '../../domain/exam/exam_models.dart';
import '../../domain/exam/exam_template.dart';
import '../../domain/exam/net.dart';
import '../../domain/format.dart';
import '../../ui/theme.dart';
import '../../ui/widgets/buttons.dart';
import '../../ui/widgets/mesk_card.dart';
import '../kese/money_entry_sheet.dart' show confirmKeseRemoval;

String testLabel(ExamTestType t) => switch (t) {
  ExamTestType.tyt => 'TYT',
  ExamTestType.ayt => 'AYT',
  ExamTestType.brans => 'Branş',
};

/// "TYT denemesi", "Tarih denemesi", or the exam's own name.
String denemeTitle(MockExam e) {
  final name = e.name;
  if (name != null && name.isNotEmpty) return name;
  return switch (e.type) {
    ExamTestType.brans => '${e.course!.label} denemesi',
    _ => '${testLabel(e.type)} denemesi',
  };
}

String _counts(int correct, int wrong, int blank) =>
    'D $correct · Y $wrong · B $blank';

/// One mock exam: its sections, per-course rows where split, and the total.
class DenemeDetailScreen extends ConsumerWidget {
  const DenemeDetailScreen({super.key, required this.examId});

  final String examId;

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final ok = await confirmKeseRemoval(
      context,
      title: 'Denemeyi sil?',
      body: 'Bu denemenin netleri de silinir.',
      action: 'Sil',
    );
    if (!ok || !context.mounted) return;
    try {
      await MockExamsRepo(ref.read(dbProvider)).delete(examId);
    } on Object {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Silinemedi, tekrar dene.')),
        );
      }
      return;
    }
    if (!context.mounted) return;
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/sinav/denemeler');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final exams = ref.watch(mockExamsProvider);
    MockExam? exam;
    for (final e in exams.value ?? const <MockExam>[]) {
      if (e.id == examId) exam = e;
    }
    final labels = {for (final s in sozSections()) s.id: s.label};
    return Scaffold(
      appBar: AppBar(title: const Text('Deneme', style: MeskType.sectionTitle)),
      body: exam == null
          ? (exams.hasValue
                ? const Padding(
                    padding: EdgeInsets.all(20),
                    child: Text('Deneme bulunamadı.', style: MeskType.body15),
                  )
                : const SizedBox.shrink())
          : SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(denemeTitle(exam), style: MeskType.sectionTitle),
                  const SizedBox(height: 4),
                  Text(
                    '${formatDate(exam.day.toDateTime())} · '
                    '${testLabel(exam.type)}',
                    style: MeskType.caption,
                  ),
                  const SizedBox(height: 16),
                  if (exam.result case final r?)
                    _row(
                      '${exam.course!.label} · ${r.questions} soru',
                      r.correct,
                      r.wrong,
                      r.blank,
                      r.net,
                    )
                  else
                    for (final s in exam.sections) ...[
                      _section(s, labels[s.sectionId] ?? s.sectionId),
                      const SizedBox(height: 12),
                    ],
                  const SizedBox(height: 8),
                  Text(
                    'Toplam net ${formatNet(exam.net)}',
                    style: MeskType.sectionTitle,
                  ),
                  const SizedBox(height: 24),
                  MeskPrimaryButton(
                    key: const ValueKey('deneme-edit'),
                    label: 'Düzenle',
                    onPressed: () =>
                        context.push('/sinav/deneme/${exam!.id}/duzenle'),
                  ),
                  const SizedBox(height: 12),
                  MeskSecondaryButton(
                    key: const ValueKey('deneme-yanlis'),
                    label: 'Yanlış ekle',
                    onPressed: () => context.push(
                      '/sinav/yanlis/yeni?kaynak=deneme'
                      '${exam!.course == null ? '' : '&ders=${exam.course!.name}'}',
                    ),
                  ),
                  const SizedBox(height: 12),
                  MeskSecondaryButton(
                    key: const ValueKey('deneme-delete'),
                    label: 'Sil',
                    onPressed: () => _delete(context, ref),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _row(String title, int d, int y, int b, double net) => MeskCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title, style: MeskType.sectionTitle),
        const SizedBox(height: 4),
        Text(_counts(d, y, b), style: MeskType.body15),
        Text('Net ${formatNet(net)}', style: MeskType.body15),
      ],
    ),
  );

  Widget _section(SectionResult s, String label) => MeskCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(label, style: MeskType.sectionTitle),
        const SizedBox(height: 4),
        Text(_counts(s.correct, s.wrong, s.blank), style: MeskType.body15),
        Text('Net ${formatNet(s.net)}', style: MeskType.body15),
        if (s.split case final split?)
          for (final c in split.entries) ...[
            const SizedBox(height: 8),
            Text('${c.key.label} · ${c.value.questions} soru'),
            Text(
              '${_counts(c.value.correct, c.value.wrong, c.value.blank)}'
              ' · Net ${formatNet(c.value.net)}',
              style: MeskType.caption,
            ),
          ],
      ],
    ),
  );
}
