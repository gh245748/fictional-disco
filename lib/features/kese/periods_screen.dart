import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../domain/finance/karne.dart';
import '../../domain/finance/money.dart';
import '../../domain/finance/periods.dart';
import '../../ui/theme.dart';
import '../../ui/widgets/mesk_card.dart';
import '../../ui/widgets/section_header.dart';
import 'kese_providers.dart';
import 'kese_screen.dart';
import 'money_record_row.dart';
import '../../ui/pixel/pixel_glyphs.dart';
import '../../ui/pixel/pixel_icon.dart';

/// The Ay Karnesi of the period starting on [p]'s first day.
String karneRoute(Period p) => '/kese/karne/${p.start.toIso()}';

/// The records of the closed period starting on [p]'s first day.
String periodRoute(Period p) => '/kese/donem/${p.start.toIso()}';

/// Önceki dönemler: the closed periods, newest first, each opening its
/// records (and from there its Ay Karnesi).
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
                                          color: MeskColors.frameMuted,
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
      onTap: () => context.push(periodRoute(p)),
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
              const PixelIcon(PixelGlyph.chevronRight, color: MeskColors.muted),
            ],
          ),
        ),
      ),
    );
  }
}

/// A closed period: its totals, a link to its Ay Karnesi (when it has one)
/// and its records, each opening the entry sheet to correct or delete it.
/// An edit here changes this period's Kalan and so every later carry-in.
class PeriodRecordsScreen extends ConsumerWidget {
  const PeriodRecordsScreen({super.key, required this.start});

  /// The period's first day, ISO.
  final String start;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final periods = ref.watch(periodsProvider);
    final goals = ref.watch(moneyGoalsProvider);
    final Widget body;
    if (periods.hasError || goals.hasError) {
      body = _calm('Kayıtlar şu an açılamadı.');
    } else if (!periods.hasValue || !goals.hasValue) {
      body = const SizedBox.shrink();
    } else {
      final period = periods.requireValue.firstWhereOrNull(
        (p) => !p.isOpen && p.start.toIso() == start,
      );
      body = period == null
          ? _calm('Bu dönem bulunamadı.')
          : _PeriodRecords(
              period,
              goalNames: {for (final g in goals.requireValue) g.id: g.name},
            );
    }
    return Scaffold(appBar: AppBar(), body: body);
  }

  static Widget _calm(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
    child: MeskCard(child: Text(text, style: MeskType.caption)),
  );
}

class _PeriodRecords extends StatelessWidget {
  const _PeriodRecords(this.period, {required this.goalNames});

  final Period period;
  final Map<String, String> goalNames;

  @override
  Widget build(BuildContext context) {
    final p = period;
    final records = [
      for (final r in p.records)
        // An opening balance only fills a goal; it is not this period's.
        if (r.kind != MoneyKind.goalOpening) r,
    ];
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
        children: [
          Text(formatPeriodRange(p), style: MeskType.screenTitle),
          const SizedBox(height: 16),
          MeskCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 6,
              children: [
                if (p.carryInKurus != 0)
                  _Line('Önceki dönemden', p.carryInKurus),
                _Line('Gelen', p.gelenKurus),
                _Line('Giden', p.gidenKurus),
                _Line(
                  'Kalan',
                  p.kalanKurus,
                  key: const ValueKey('period-kalan'),
                ),
              ],
            ),
          ),
          if (hasKarne(p)) ...[
            const SizedBox(height: 12),
            MeskCard(
              padding: EdgeInsets.zero,
              onTap: () => context.push(karneRoute(p)),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: const Row(
                    spacing: 12,
                    children: [
                      PixelIcon(
                        PixelGlyph.workspacePremiumOutlined,
                        size: 20,
                        color: MeskColors.accent,
                      ),
                      Expanded(
                        child: Text('Ay Karnesi', style: MeskType.body15),
                      ),
                      PixelIcon(
                        PixelGlyph.chevronRight,
                        color: MeskColors.muted,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 24),
          const SectionHeader(title: 'Kayıtlar'),
          const SizedBox(height: 8),
          if (records.isEmpty)
            const MeskCard(
              child: Text('Bu dönemde kayıt yok.', style: MeskType.caption),
            )
          else ...[
            const Padding(
              padding: EdgeInsets.fromLTRB(4, 0, 4, 8),
              child: Text(
                'Düzeltmek ya da silmek için bir kayda dokun.',
                style: MeskType.caption,
              ),
            ),
            MoneyRecordList(records, goalNames: goalNames),
          ],
        ],
      ),
    );
  }
}

/// "Gelen ……… 45.000 ₺".
class _Line extends StatelessWidget {
  const _Line(this.label, this.kurus, {super.key});

  final String label;
  final int kurus;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.baseline,
    textBaseline: TextBaseline.alphabetic,
    spacing: 12,
    children: [
      Expanded(child: Text(label, style: MeskType.caption)),
      Text(formatMoney(kurus), style: MeskType.body14),
    ],
  );
}
