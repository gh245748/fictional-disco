import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../domain/day.dart';
import '../../domain/finance/karne.dart';
import '../../domain/finance/money.dart';
import '../../domain/finance/periods.dart';
import '../../ui/theme.dart';
import '../../ui/widgets/buttons.dart';
import '../../ui/widgets/mesk_card.dart';
import '../../ui/widgets/section_header.dart';
import 'kese_providers.dart';
import 'kese_setup.dart';
import 'money_entry_sheet.dart';

/// "14 Kas". Requires `initializeDateFormatting('tr')`.
String formatShortDay(LocalDay d) =>
    DateFormat('d MMM', 'tr').format(d.toDateTime());

/// "14 Kas – 14 Ara": the period's first and (expected) last day.
String formatPeriodRange(Period p) =>
    '${formatShortDay(p.start)} – ${formatShortDay(p.end ?? p.expectedEnd)}';

/// The thin Giden bar's tones: graphite, never alarm colors.
const Map<ExpenseCategory, Color> _categoryColors = {
  ExpenseCategory.sabit: Color(0xFF6E675E),
  ExpenseCategory.ihtiyac: MeskColors.muted,
  ExpenseCategory.keyif: MeskColors.text,
};

const _rowDivider = BoxDecoration(
  border: Border(bottom: BorderSide(color: MeskColors.divider)),
);

/// The Kese tab: the setup until it is done, then the open period.
class KeseScreen extends ConsumerWidget {
  const KeseScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(keseSettingsProvider);
    if (settings.hasError) return const _KeseUnavailable();
    if (!settings.hasValue) return const Scaffold();
    if (settings.value == null) return const KeseSetup();
    return const _KeseMain();
  }
}

class _KeseMain extends ConsumerWidget {
  const _KeseMain();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final inputs = [
      ref.watch(periodsProvider),
      ref.watch(todayProvider),
      ref.watch(moneyGoalsProvider),
      ref.watch(teraziItemsProvider),
    ];
    if (inputs.any((i) => i.hasError)) return const _KeseUnavailable();
    final periods = ref.watch(periodsProvider).value;
    final today = ref.watch(todayProvider).value;
    final goals = ref.watch(moneyGoalsProvider).value;
    final items = ref.watch(teraziItemsProvider).value;
    if (periods == null ||
        periods.isEmpty ||
        today == null ||
        goals == null ||
        items == null) {
      return const Scaffold();
    }
    final open = periods.last;
    final goalNames = {for (final g in goals) g.id: g.name};
    final records = [
      for (final r in open.records)
        // An opening balance only fills a goal; it is not this period's.
        if (r.kind != MoneyKind.goalOpening) r,
    ];
    final waiting = [
      for (final i in items)
        if (i.status == TeraziStatus.waiting) i,
    ]..sort((a, b) => a.decidedAt.compareTo(b.decidedAt));
    final saved = seri(periods);
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Kese', style: MeskType.screenTitle),
              const SizedBox(height: 16),
              _PeriodHeader(open, today),
              if (saved >= 1)
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 12, 4, 0),
                  child: Text(
                    '$saved aydır biriktiriyorsun',
                    style: MeskType.titleItalic.copyWith(
                      color: MeskColors.accent,
                    ),
                  ),
                ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  MeskPrimaryButton(
                    key: const ValueKey('kese-add-expense'),
                    label: 'Gider',
                    icon: Icons.add,
                    onPressed: () => showMoneyEntrySheet(context),
                  ),
                  MeskSecondaryButton(
                    key: const ValueKey('kese-add-income'),
                    label: 'Gelir',
                    icon: Icons.add,
                    onPressed: () =>
                        showMoneyEntrySheet(context, kind: MoneyKind.income),
                  ),
                  MeskSecondaryButton(
                    key: const ValueKey('kese-terazi'),
                    label: 'Terazi',
                    icon: Icons.balance,
                    onPressed: () => context.push('/kese/terazi'),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              const SectionHeader(title: 'Bu dönem'),
              const SizedBox(height: 8),
              if (records.isEmpty)
                const MeskCard(
                  child: Text(
                    'Bu dönemde henüz kayıt yok. "Gider" ile ilkini ekle.',
                    style: MeskType.caption,
                  ),
                )
              else
                MeskCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      for (final (i, r) in records.indexed)
                        DecoratedBox(
                          decoration: i == records.length - 1
                              ? const BoxDecoration()
                              : _rowDivider,
                          child: _RecordRow(r, goalName: goalNames[r.goalId]),
                        ),
                    ],
                  ),
                ),
              if (waiting.isNotEmpty) ...[
                const SizedBox(height: 24),
                const SectionHeader(title: 'Bekleme listesi'),
                const SizedBox(height: 8),
                _WaitingList(waiting),
              ],
              const SizedBox(height: 24),
              const _Links(),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shown instead of a blank page when Kese's data cannot be read.
class _KeseUnavailable extends StatelessWidget {
  const _KeseUnavailable();

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 16,
          children: [
            const Text('Kese', style: MeskType.screenTitle),
            Text(
              'Kese şu an açılamadı.',
              style: MeskType.body14.copyWith(fontWeight: FontWeight.w400),
            ),
          ],
        ),
      ),
    ),
  );
}

/// The period card: range and days left, the carry-in, Gelen · Giden ·
/// Kalan, the category bar and what is free per day.
class _PeriodHeader extends StatelessWidget {
  const _PeriodHeader(this.open, this.today);

  final Period open;
  final LocalDay today;

  @override
  Widget build(BuildContext context) {
    final daysLeft = today.daysUntil(open.expectedEnd) + 1;
    final kalan = open.kalanKurus;
    final daily = dailyFreeKurus(open, today);
    final carryIn = open.carryInKurus;
    return MeskCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            spacing: 12,
            children: [
              Expanded(
                child: Text(formatPeriodRange(open), style: MeskType.body15),
              ),
              Text(
                daysLeft >= 1 ? '$daysLeft gün kaldı' : 'maaş bekleniyor',
                style: MeskType.caption,
              ),
            ],
          ),
          if (carryIn != 0) ...[
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              spacing: 12,
              children: [
                const Expanded(
                  child: Text('Önceki dönemden', style: MeskType.caption),
                ),
                Text(
                  formatMoney(carryIn),
                  key: const ValueKey('kese-carry-in'),
                  style: MeskType.body14,
                ),
              ],
            ),
          ],
          const SizedBox(height: 14),
          Row(
            spacing: 12,
            children: [
              _Figure(
                'Gelen',
                open.gelenKurus,
                valueKey: 'kese-gelen',
                color: MeskColors.accent,
              ),
              _Figure('Giden', open.gidenKurus, valueKey: 'kese-giden'),
              _Figure('Kalan', kalan, valueKey: 'kese-kalan'),
            ],
          ),
          if (open.gidenKurus > 0) ...[
            const SizedBox(height: 14),
            _CategoryBar(open.gidenByCategory),
          ],
          const SizedBox(height: 14),
          if (kalan <= 0)
            Text(
              'Bu dönem bütçe aşıldı; yastık bunun için var.',
              style: MeskType.body14.copyWith(fontWeight: FontWeight.w400),
            )
          else if (daily != null)
            Text(
              'günlük ~${formatMoney(daily)} serbest',
              style: MeskType.body14.copyWith(fontWeight: FontWeight.w400),
            ),
        ],
      ),
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure(
    this.label,
    this.kurus, {
    required this.valueKey,
    this.color = MeskColors.text,
  });

  final String label;
  final int kurus;
  final String valueKey;
  final Color color;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 4,
      children: [
        MeskLabel(label),
        // A large amount shrinks to its column instead of wrapping.
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Text(
            formatMoney(kurus),
            key: ValueKey(valueKey),
            maxLines: 1,
            style: MeskType.levelNumber.copyWith(color: color),
          ),
        ),
      ],
    ),
  );
}

/// Giden split into Sabit · İhtiyaç · Keyif: a thin bar and its legend.
class _CategoryBar extends StatelessWidget {
  const _CategoryBar(this.byCategory);

  final Map<ExpenseCategory, int> byCategory;

  @override
  Widget build(BuildContext context) {
    final parts = [
      for (final c in ExpenseCategory.values)
        if ((byCategory[c] ?? 0) > 0) (c, byCategory[c]!),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(2),
          child: SizedBox(
            height: 4,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 2,
              children: [
                for (final (c, kurus) in parts)
                  Expanded(
                    // Flex in whole lira keeps the ratio and the int small.
                    flex: (kurus ~/ 100).clamp(1, 1 << 30),
                    child: ColoredBox(color: _categoryColors[c]!),
                  ),
              ],
            ),
          ),
        ),
        Wrap(
          spacing: 14,
          runSpacing: 4,
          children: [
            for (final (c, kurus) in parts)
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 6,
                children: [
                  SizedBox.square(
                    dimension: 8,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: _categoryColors[c],
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                  Text(
                    '${c.label} ${formatMoney(kurus)}',
                    style: MeskType.caption,
                  ),
                ],
              ),
          ],
        ),
      ],
    );
  }
}

/// One record: its note (or category), the category and day, the amount.
/// Tapping opens it in the entry sheet.
class _RecordRow extends StatelessWidget {
  const _RecordRow(this.record, {this.goalName});

  final MoneyRecord record;

  /// The goal of a transfer or a goal-funded expense.
  final String? goalName;

  @override
  Widget build(BuildContext context) {
    final r = record;
    final (String kindLabel, String amount, Color color) = switch (r.kind) {
      MoneyKind.income => (
        r.incomeCategory?.label ?? 'Gelir',
        '+${formatMoney(r.amountKurus)}',
        MeskColors.accent,
      ),
      // Paid from a goal: Kalan does not change.
      MoneyKind.expense when r.goalId != null => (
        r.expenseCategory?.label ?? 'Gider',
        formatMoney(r.amountKurus),
        MeskColors.muted,
      ),
      MoneyKind.expense => (
        r.expenseCategory?.label ?? 'Gider',
        formatMoney(r.amountKurus),
        MeskColors.text,
      ),
      MoneyKind.toGoal => (
        'Kenara koy',
        formatMoney(r.amountKurus),
        MeskColors.muted,
      ),
      MoneyKind.fromGoal => (
        'Hedeften çek',
        '+${formatMoney(r.amountKurus)}',
        MeskColors.muted,
      ),
      MoneyKind.goalOpening => (
        'Açılış',
        formatMoney(r.amountKurus),
        MeskColors.muted,
      ),
    };
    final note = r.note;
    final title = note ?? kindLabel;
    final isTransfer =
        r.kind == MoneyKind.toGoal || r.kind == MoneyKind.fromGoal;
    final detail = [
      if (note != null) kindLabel,
      if (isTransfer && goalName != null) goalName!,
      formatShortDay(r.day),
    ].join(' · ');
    final fromGoal = r.kind == MoneyKind.expense && r.goalId != null;
    return InkWell(
      onTap: () => showMoneyEntrySheet(context, record: r),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            spacing: 12,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: [
                    Wrap(
                      spacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(title, style: MeskType.body15),
                        if (fromGoal) const _GoalTag(),
                      ],
                    ),
                    Text(detail, style: MeskType.caption),
                  ],
                ),
              ),
              Text(amount, style: MeskType.body15.copyWith(color: color)),
            ],
          ),
        ),
      ),
    );
  }
}

/// "hedeften": the expense was paid from a goal's money.
class _GoalTag extends StatelessWidget {
  const _GoalTag();

  @override
  Widget build(BuildContext context) => const DecoratedBox(
    decoration: ShapeDecoration(
      shape: StadiumBorder(side: BorderSide(color: MeskColors.giltDeep)),
    ),
    child: Padding(
      padding: EdgeInsets.symmetric(horizontal: 8, vertical: 1),
      child: Text(
        'hedeften',
        style: TextStyle(
          fontFamily: MeskType.sans,
          fontWeight: FontWeight.w600,
          fontSize: 11,
          color: MeskColors.accent,
        ),
      ),
    ),
  );
}

/// The Terazi items waiting their 48 hours, oldest first.
class _WaitingList extends ConsumerWidget {
  const _WaitingList(this.items);

  final List<TeraziItem> items;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(clockProvider).nowUtc();
    return MeskCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (final (i, item) in items.indexed)
            DecoratedBox(
              decoration: i == items.length - 1
                  ? const BoxDecoration()
                  : _rowDivider,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  child: Row(
                    spacing: 12,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 2,
                          children: [
                            Text(item.name, style: MeskType.body15),
                            Text(
                              _waitLeft(item.waitUntil, now),
                              style: MeskType.caption,
                            ),
                          ],
                        ),
                      ),
                      Text(
                        formatMoney(item.priceKurus),
                        style: MeskType.body15,
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// "40 saat sonra sorarım", or "karar zamanı" once the wait is over.
  static String _waitLeft(DateTime? until, DateTime now) {
    if (until == null || !until.isAfter(now)) return 'karar zamanı';
    final hours = (until.difference(now).inMinutes / 60).ceil();
    return '$hours saat sonra sorarım';
  }
}

/// Hedefler, Düzenli ödemeler and Önceki dönemler.
class _Links extends StatelessWidget {
  const _Links();

  @override
  Widget build(BuildContext context) {
    const links = [
      (Icons.savings_outlined, 'Hedefler', '/kese/hedefler'),
      (Icons.event_repeat, 'Düzenli ödemeler', '/kese/duzenli'),
      (Icons.history, 'Önceki dönemler', '/kese/donemler'),
    ];
    return MeskCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (final (i, (icon, label, path)) in links.indexed)
            DecoratedBox(
              decoration: i == links.length - 1
                  ? const BoxDecoration()
                  : _rowDivider,
              child: InkWell(
                onTap: () => context.push(path),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Row(
                      spacing: 12,
                      children: [
                        Icon(icon, size: 20, color: MeskColors.accent),
                        Expanded(child: Text(label, style: MeskType.body15)),
                        const Icon(
                          Icons.chevron_right,
                          color: MeskColors.muted,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
