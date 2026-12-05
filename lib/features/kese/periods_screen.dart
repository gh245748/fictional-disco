import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/finance/money.dart';
import '../../domain/finance/periods.dart';
import '../../ui/theme.dart';
import '../../ui/widgets/mesk_card.dart';
import 'kese_providers.dart';
import 'kese_screen.dart';

/// The Ay Karnesi of the period starting on [p]'s first day.
String karneRoute(Period p) => '/kese/karne/${p.start.toIso()}';

/// Önceki dönemler: the closed periods, newest first, each opening its Ay
/// Karnesi.
class PeriodsScreen extends ConsumerWidget {
  const PeriodsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final periods = ref.watch(periodsProvider).value;
    final closed = [
      for (final p in (periods ?? const <Period>[]).reversed)
        if (!p.isOpen) p,
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Önceki dönemler', style: MeskType.sectionTitle),
      ),
      body: periods == null
          ? const SizedBox.shrink()
          : SafeArea(
              bottom: false,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                children: [
                  if (closed.isEmpty)
                    const MeskCard(
                      child: Text(
                        'Henüz kapanmış dönem yok. Bir sonraki maaşla bu '
                        'dönem kapanır ve karnesi burada olur.',
                        style: MeskType.caption,
                      ),
                    )
                  else
                    MeskCard(
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          for (final (i, p) in closed.indexed)
                            DecoratedBox(
                              decoration: i == closed.length - 1
                                  ? const BoxDecoration()
                                  : const BoxDecoration(
                                      border: Border(
                                        bottom: BorderSide(
                                          color: MeskColors.divider,
                                        ),
                                      ),
                                    ),
                              child: _PeriodRow(p),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}

class _PeriodRow extends StatelessWidget {
  const _PeriodRow(this.period);

  final Period period;

  @override
  Widget build(BuildContext context) {
    final p = period;
    final biriken = p.birikenKurus;
    return InkWell(
      onTap: () => context.push(karneRoute(p)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
          child: Row(
            spacing: 12,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: [
                    Text(formatPeriodRange(p), style: MeskType.body15),
                    Text(
                      'Gelen ${formatMoney(p.gelenKurus)} · '
                      'Giden ${formatMoney(p.gidenKurus)}',
                      style: MeskType.caption,
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                spacing: 2,
                children: [
                  const MeskLabel('Biriken'),
                  Text(
                    formatMoney(biriken),
                    style: MeskType.body15.copyWith(
                      color: biriken > 0 ? MeskColors.accent : MeskColors.text,
                    ),
                  ),
                ],
              ),
              const Icon(Icons.chevron_right, color: MeskColors.muted),
            ],
          ),
        ),
      ),
    );
  }
}
