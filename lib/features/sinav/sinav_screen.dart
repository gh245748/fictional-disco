import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../domain/day.dart';
import '../../domain/exam/exam_models.dart';
import '../../domain/exam/exam_stats.dart';
import '../../domain/exam/exam_template.dart';
import '../../domain/exam/mistakes.dart';
import '../../domain/exam/net.dart';
import '../../domain/exam/topic_models.dart';
import '../../domain/format.dart';
import '../../ui/pixel/pixel_border.dart';
import '../../ui/pixel/pixel_glyphs.dart';
import '../../ui/pixel/pixel_icon.dart';
import '../../ui/theme.dart';
import '../../ui/widgets/buttons.dart';
import '../../ui/widgets/mesk_card.dart';
import '../../ui/widgets/mode_switch.dart';
import '../kese/money_entry_sheet.dart' show confirmKeseRemoval;
import 'coverage_bar.dart';
import 'deneme_list_screen.dart';
import 'net_chart_painter.dart';
import 'yanlislar_screen.dart';

const List<ExamTestType> _tabs = [ExamTestType.tyt, ExamTestType.ayt];

String _tabTitle(ExamTestType t) => t == ExamTestType.tyt ? 'TYT' : 'AYT';

String _dayLabel(LocalDay d) =>
    DateFormat('d MMM', 'tr').format(d.toDateTime());

/// "Sınav": the countdown, the deneme chart with its summary and the
/// question counts.
class SinavScreen extends ConsumerStatefulWidget {
  const SinavScreen({super.key});

  @override
  ConsumerState<SinavScreen> createState() => _SinavScreenState();
}

class _SinavScreenState extends ConsumerState<SinavScreen> {
  ExamTestType _type = ExamTestType.tyt;

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(examSettingsProvider);
    final exams = ref.watch(mockExamsProvider);
    final logs = ref.watch(questionLogsProvider);
    final today = ref.watch(todayProvider);
    final topics = ref.watch(topicStatesProvider);
    final mistakes = ref.watch(mistakesProvider);
    final due = ref.watch(dueMistakesProvider);
    final ready =
        settings.hasValue && exams.hasValue && logs.hasValue && today.hasValue;
    // The last three of any type, branş too: they are not on the chart.
    final recent = ready
        ? newestFirst(exams.value!).take(3).toList()
        : const <MockExam>[];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Sınav', style: MeskType.sectionTitle),
        actions: [
          IconButton(
            key: const ValueKey('sinav-setup'),
            tooltip: 'Sınav kurulumu',
            onPressed: () => context.push('/sinav/kurulum'),
            style: IconButton.styleFrom(
              fixedSize: const Size.square(44),
              backgroundColor: MeskColors.surface,
              foregroundColor: MeskColors.muted,
              shape: const PixelBorder(color: MeskColors.frameMuted),
            ),
            icon: const PixelIcon(PixelGlyph.tune, size: 20),
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: !ready
          ? const SizedBox.shrink()
          : ListView(
              key: const ValueKey('sinav-screen'),
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
              children: [
                _Countdown(
                  today: today.value!,
                  examDate: settings.value?.examDate,
                ),
                const SizedBox(height: 24),
                const MeskLabel('Denemeler'),
                const SizedBox(height: 8),
                MeskModeSwitch<ExamTestType>(
                  values: _tabs,
                  selected: _type,
                  titleOf: _tabTitle,
                  onChanged: (t) => setState(() => _type = t),
                ),
                const SizedBox(height: 12),
                _Denemeler(
                  type: _type,
                  settings: settings.value ?? ExamSettings(),
                  exams: exams.value!,
                  today: today.value!,
                ),
                if (recent.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  const Text('Son denemeler', style: MeskType.caption),
                  const SizedBox(height: 8),
                  for (final e in recent)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: DenemeRow(e),
                    ),
                ],
                const SizedBox(height: 24),
                const MeskLabel('Sorular'),
                const SizedBox(height: 8),
                _Sorular(logs: logs.value!, today: today.value!),
                if (topics.hasValue) ...[
                  const SizedBox(height: 24),
                  const MeskLabel('Konular'),
                  const SizedBox(height: 8),
                  _Konular(states: topics.value!),
                ],
                if (mistakes.hasValue) ...[
                  const SizedBox(height: 24),
                  const MeskLabel('Tekrar'),
                  const SizedBox(height: 8),
                  _Tekrar(due: due, today: today.value!),
                ],
              ],
            ),
    );
  }
}

class _Countdown extends StatelessWidget {
  const _Countdown({required this.today, required this.examDate});

  final LocalDay today;
  final LocalDay? examDate;

  @override
  Widget build(BuildContext context) {
    final days = daysToExam(today, examDate);
    return MeskCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (days == null)
            Align(
              alignment: Alignment.centerLeft,
              child: MeskSecondaryButton(
                key: const ValueKey('sinav-date-set'),
                label: 'Sınav tarihini gir',
                onPressed: () => context.push('/sinav/kurulum'),
              ),
            )
          else if (days > 0) ...[
            Text.rich(
              TextSpan(
                children: [
                  const TextSpan(text: "YKS'ye ", style: MeskType.sectionTitle),
                  TextSpan(text: '$days', style: MeskType.bigNumber),
                  const TextSpan(text: ' gün', style: MeskType.sectionTitle),
                ],
              ),
            ),
            const SizedBox(height: 4),
            Text(formatDate(examDate!.toDateTime()), style: MeskType.caption),
          ] else if (days == 0)
            const Text('YKS bugün', style: MeskType.bigNumber)
          else
            const Text('Sınav bitti', style: MeskType.sectionTitle),
        ],
      ),
    );
  }
}

class _Denemeler extends StatelessWidget {
  const _Denemeler({
    required this.type,
    required this.settings,
    required this.exams,
    required this.today,
  });

  final ExamTestType type;
  final ExamSettings settings;
  final List<MockExam> exams;
  final LocalDay today;

  @override
  Widget build(BuildContext context) {
    final summary = summarize(exams, type);
    final maxNet = maxNetFor(type, overrides: settings.countOverrides);
    final target = type == ExamTestType.tyt
        ? settings.targetTyt
        : settings.targetAyt;
    final projection = projectNet(
      exams: exams,
      type: type,
      today: today,
      examDate: settings.examDate,
      maxNet: maxNet,
    );
    final latest = summary.latest;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MeskCard(
          child: summary.count < 2
              ? const Text(
                  'Grafik için en az 2 deneme gir.',
                  style: MeskType.body14,
                )
              : Semantics(
                  label: 'Deneme netleri grafiği',
                  child: AspectRatio(
                    aspectRatio: 312 / 230,
                    child: CustomPaint(
                      key: const ValueKey('net-chart'),
                      painter: NetChartPainter(
                        data: NetChartData.of(
                          exams: exams,
                          type: type,
                          maxNet: maxNet,
                          examDate: settings.examDate,
                          target: target,
                          projection: projection,
                          labelOf: _dayLabel,
                        ),
                        textScaler: MediaQuery.textScalerOf(context),
                      ),
                    ),
                  ),
                ),
        ),
        if (latest != null) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 16,
            runSpacing: 4,
            children: [
              Text('Son ${formatNet(latest.net)}', style: MeskType.body14),
              Text(
                'Ort. ${formatNet(summary.lastFiveAverage!)}',
                style: MeskType.body14,
              ),
              Text(
                'En iyi ${formatNet(summary.best!)}',
                style: MeskType.body14,
              ),
              if (target != null)
                Text(
                  latest.net < target
                      ? 'Hedefe ${formatNet(target - latest.net)}'
                      : 'Hedef aşıldı',
                  style: MeskType.body14,
                ),
            ],
          ),
        ],
        if (projection != null) ...[
          const SizedBox(height: 8),
          Text(
            'Sınav günü tahmini '
            '${formatNet(projection.low)}–${formatNet(projection.high)}',
            style: MeskType.body14,
          ),
        ],
        const SizedBox(height: 12),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            MeskPrimaryButton(
              key: const ValueKey('deneme-add'),
              label: 'Deneme ekle',
              onPressed: () =>
                  context.push('/sinav/deneme/yeni?tur=${type.name}'),
            ),
            MeskSecondaryButton(
              key: const ValueKey('deneme-all'),
              label: 'Tümü',
              onPressed: () => context.push('/sinav/denemeler'),
            ),
          ],
        ),
      ],
    );
  }
}

class _Sorular extends ConsumerWidget {
  const _Sorular({required this.logs, required this.today});

  final List<QuestionLog> logs;
  final LocalDay today;

  /// Asks, then deletes only [log]: an Odak session it came with stays.
  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    QuestionLog log,
  ) async {
    final repo = ref.read(questionLogsRepoProvider);
    final ok = await confirmKeseRemoval(
      context,
      title: 'Kaydı sil?',
      body:
          '${log.course.label}: ${log.solved} soru silinir.'
          '${log.entryId == null ? '' : ' Odak oturumu silinmez.'}',
      action: 'Sil',
    );
    if (!ok) return;
    try {
      await repo.delete(log.id);
    } on Object {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Silinemedi, tekrar dene.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = questionsOn(logs, today);
    final todays = [
      for (final l in logs)
        if (l.day == today) l,
    ]..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    final from = today.weekStart;
    final week = questionsByCourse(logs, from, from.addDays(6));
    final accuracy = now.accuracy;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          now.solved == 0
              ? 'Bugün henüz soru yok'
              : 'Bugün ${now.solved} soru'
                    '${accuracy == null ? '' : ' · ${formatPercent(accuracy)}'}',
          style: MeskType.body15,
        ),
        if (todays.isNotEmpty) ...[
          const SizedBox(height: 16),
          const Text('Bugünkü kayıtlar', style: MeskType.caption),
          const SizedBox(height: 4),
          for (final l in todays)
            Row(
              key: ValueKey('qlog-${l.id}'),
              spacing: 12,
              children: [
                Expanded(child: Text(l.course.label, style: MeskType.body14)),
                Text(
                  l.correct == null
                      ? '${l.solved} soru'
                      : '${l.solved} soru · ${l.correct} doğru',
                  style: MeskType.body14,
                ),
                IconButton(
                  key: ValueKey('qlog-delete-${l.id}'),
                  tooltip: 'Kaydı sil',
                  constraints: const BoxConstraints.tightFor(
                    width: 44,
                    height: 44,
                  ),
                  padding: EdgeInsets.zero,
                  icon: const PixelIcon(
                    PixelGlyph.deleteOutline,
                    size: 18,
                    color: MeskColors.muted,
                  ),
                  onPressed: () => _delete(context, ref, l),
                ),
              ],
            ),
        ],
        if (week.isNotEmpty) ...[
          const SizedBox(height: 16),
          const Text('Bu hafta', style: MeskType.caption),
          const SizedBox(height: 4),
          for (final c in ExamCourse.values)
            if (week[c] != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 12,
                  children: [
                    Expanded(child: Text(c.label, style: MeskType.body14)),
                    Text('${week[c]!.solved} soru', style: MeskType.body14),
                    SizedBox(
                      width: 56,
                      child: Text(
                        week[c]!.accuracy == null
                            ? ''
                            : formatPercent(week[c]!.accuracy!),
                        textAlign: TextAlign.end,
                        style: MeskType.body14,
                      ),
                    ),
                  ],
                ),
              ),
        ],
        const SizedBox(height: 16),
        Align(
          alignment: Alignment.centerLeft,
          child: MeskPrimaryButton(
            key: const ValueKey('soru-add'),
            label: 'Soru ekle',
            onPressed: () => context.push('/sinav/soru/yeni'),
          ),
        ),
      ],
    );
  }
}

/// The topic coverage: the total and the three weakest courses.
class _Konular extends StatelessWidget {
  const _Konular({required this.states});

  final Map<String, TopicState> states;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 12,
    children: [
      CoverageRow(
        key: const ValueKey('konu-total'),
        label: 'Toplam',
        coverage: totalCoverage(states),
      ),
      for (final e in weakestCourses(states, 3))
        CoverageRow(
          key: ValueKey('konu-weak-${e.key.name}'),
          label: e.key.label,
          coverage: e.value,
        ),
      Align(
        alignment: Alignment.centerLeft,
        child: MeskSecondaryButton(
          key: const ValueKey('konular-all'),
          label: 'Tüm konular',
          onPressed: () => context.push('/sinav/konular'),
        ),
      ),
    ],
  );
}

/// The reviews due today: the first three with their buttons.
class _Tekrar extends StatelessWidget {
  const _Tekrar({required this.due, required this.today});

  final List<Mistake> due;
  final LocalDay today;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Text(
          due.isEmpty ? 'Bugün tekrar yok.' : 'Bugün ${due.length} tekrar',
          style: MeskType.body15,
        ),
      ),
      for (final m in due.take(3)) MistakeRow(mistake: m, today: today),
      Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          MeskPrimaryButton(
            key: const ValueKey('tekrar-add'),
            label: 'Yanlış ekle',
            onPressed: () => context.push('/sinav/yanlis/yeni'),
          ),
          MeskSecondaryButton(
            key: const ValueKey('tekrar-defter'),
            label: 'Defter',
            onPressed: () => context.push('/sinav/yanlislar'),
          ),
        ],
      ),
    ],
  );
}
