import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../data/exam_repos.dart';
import '../../domain/exam/exam_models.dart';
import '../../domain/exam/exam_stats.dart';
import '../../domain/exam/exam_template.dart';
import '../../domain/exam/net.dart';
import '../../domain/format.dart';
import '../../ui/pixel/pixel_glyphs.dart';
import '../../ui/pixel/pixel_icon.dart';
import '../../ui/theme.dart';
import '../../ui/widgets/buttons.dart';
import '../../ui/widgets/mesk_card.dart';

/// "21", "22,5": a target without trailing zeros.
String _target(double t) =>
    (t == t.roundToDouble() ? '${t.round()}' : '$t').replaceAll('.', ',');

/// "Son TYT 72,25 net · hedef 90", or null without a deneme of [type].
String? _latestLine(
  List<MockExam> exams,
  ExamTestType type,
  String name,
  double? target,
) {
  final latest = latestOf(exams, type);
  if (latest == null) return null;
  return 'Son $name ${formatNet(latest.net)} net'
      '${target == null ? '' : ' · hedef ${_target(target)}'}';
}

/// Bugün's exam card: the countdown, today's questions and the latest
/// TYT and AYT nets. Opens the Sınav screen. Shown only in exam mode.
class ExamTodayCard extends ConsumerWidget {
  const ExamTodayCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(examSettingsProvider).value;
    final exams = ref.watch(mockExamsProvider).value;
    final logs = ref.watch(questionLogsProvider).value;
    final today = ref.watch(todayProvider).value;
    final due = ref.watch(dueMistakesProvider).length;
    if (settings == null ||
        !settings.enabled ||
        exams == null ||
        logs == null ||
        today == null) {
      return const SizedBox.shrink();
    }
    final days = daysToExam(today, settings.examDate);
    final questions = questionsOn(logs, today);
    final accuracy = questions.accuracy;
    final tyt = _latestLine(exams, ExamTestType.tyt, 'TYT', settings.targetTyt);
    final ayt = _latestLine(exams, ExamTestType.ayt, 'AYT', settings.targetAyt);
    final over = days != null && days < 0;
    return MeskCard(
      key: const ValueKey('exam-today-card'),
      onTap: () => context.push('/sinav'),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        spacing: 12,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 4,
              children: [
                if (days == null)
                  const Text('Sınav tarihini gir', style: MeskType.body15)
                else if (days > 0)
                  MeskLabel("YKS'ye $days gün")
                else if (days == 0)
                  const MeskLabel('YKS bugün')
                else
                  const Text('Sınav bitti', style: MeskType.body15),
                if (due > 0)
                  Text('$due tekrar bekliyor', style: MeskType.body14),
                if (questions.solved > 0)
                  Text(
                    'Bugün ${questions.solved} soru'
                    '${accuracy == null ? '' : ' · ${formatPercent(accuracy)}'}',
                    style: MeskType.body14,
                  ),
                if (tyt != null) Text(tyt, style: MeskType.body14),
                if (ayt != null) Text(ayt, style: MeskType.body14),
                if (over)
                  MeskTextButton(
                    'Sınav modunu kapat',
                    onPressed: () => _close(ref, settings),
                  ),
              ],
            ),
          ),
          const PixelIcon(PixelGlyph.chevronRight, color: MeskColors.muted),
        ],
      ),
    );
  }

  Future<void> _close(WidgetRef ref, ExamSettings settings) =>
      ExamMetaRepo(ref.read(dbProvider))
          .putSettings(settings.copyWith(enabled: false));
}
