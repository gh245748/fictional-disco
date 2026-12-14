import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../domain/exam/exam_template.dart';
import '../../domain/exam/topic_models.dart';
import '../../ui/pixel/pixel_glyphs.dart';
import '../../ui/pixel/pixel_icon.dart';
import '../../ui/theme.dart';
import '../../ui/widgets/mesk_card.dart';
import 'coverage_bar.dart';

/// "Konular": the coverage of all visible topics, then one row per course.
class KonularScreen extends ConsumerWidget {
  const KonularScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final states = ref.watch(topicStatesProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Konular', style: MeskType.sectionTitle),
      ),
      body: !states.hasValue
          ? const SizedBox.shrink()
          : ListView(
              key: const ValueKey('konular-screen'),
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
              children: [
                MeskCard(
                  child: CoverageRow(
                    key: const ValueKey('konu-total'),
                    label: 'Toplam',
                    coverage: totalCoverage(states.value!),
                    bold: true,
                  ),
                ),
                const SizedBox(height: 16),
                for (final c in ExamCourse.values)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: MeskCard(
                      key: ValueKey('konu-course-${c.name}'),
                      onTap: () => context.push('/sinav/konular/${c.name}'),
                      child: Row(
                        spacing: 12,
                        children: [
                          Expanded(
                            child: CoverageRow(
                              label: c.label,
                              coverage: coverageOf(topicsFor(c, states.value!)),
                            ),
                          ),
                          const PixelIcon(
                            PixelGlyph.chevronRight,
                            color: MeskColors.faint,
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}
