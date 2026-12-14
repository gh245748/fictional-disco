import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../domain/exam/exam_models.dart';
import '../../domain/exam/net.dart';
import '../../domain/format.dart';
import '../../ui/theme.dart';
import '../../ui/widgets/mesk_card.dart';
import 'deneme_detail_screen.dart';

/// Every deneme, newest first by day and then by creation time.
class DenemeListScreen extends ConsumerWidget {
  const DenemeListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final exams = ref.watch(mockExamsProvider);
    final sorted = [...exams.value ?? const <MockExam>[]]
      ..sort((a, b) {
        final c = b.day.compareTo(a.day);
        return c != 0 ? c : b.createdAt.compareTo(a.createdAt);
      });
    return Scaffold(
      appBar: AppBar(
        title: const Text('Denemeler', style: MeskType.sectionTitle),
      ),
      body: !exams.hasValue
          ? const SizedBox.shrink()
          : ListView(
              key: const ValueKey('deneme-list'),
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
              children: [
                if (sorted.isEmpty)
                  const Text('Henüz deneme yok.', style: MeskType.body15),
                for (final e in sorted)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: MeskCard(
                      key: ValueKey('deneme-row-${e.id}'),
                      onTap: () => context.push('/sinav/deneme/${e.id}'),
                      child: Row(
                        spacing: 12,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(denemeTitle(e), style: MeskType.body15),
                                Text(
                                  '${formatDate(e.day.toDateTime())} · '
                                  '${testLabel(e.type)}',
                                  style: MeskType.caption,
                                ),
                              ],
                            ),
                          ),
                          Text(formatNet(e.net), style: MeskType.sectionTitle),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}
