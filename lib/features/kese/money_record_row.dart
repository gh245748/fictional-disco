import 'package:material_ui/material_ui.dart';

import '../../domain/finance/money.dart';
import '../../ui/theme.dart';
import '../../ui/widgets/mesk_card.dart';
import 'kese_screen.dart';
import 'money_entry_sheet.dart';

/// [records] in one card, divided by thin lines, each a [MoneyRecordRow].
/// [goalNames] maps goal ids to names for transfers.
class MoneyRecordList extends StatelessWidget {
  const MoneyRecordList(this.records, {super.key, required this.goalNames});

  final List<MoneyRecord> records;
  final Map<String, String> goalNames;

  @override
  Widget build(BuildContext context) => MeskCard(
    padding: EdgeInsets.zero,
    child: Column(
      children: [
        for (final (i, r) in records.indexed)
          DecoratedBox(
            decoration: i == records.length - 1
                ? const BoxDecoration()
                : const BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: MeskColors.divider),
                    ),
                  ),
            child: MoneyRecordRow(r, goalName: goalNames[r.goalId]),
          ),
      ],
    ),
  );
}

/// One record: its note (or category), the category and day, the amount.
/// Tapping opens it in the entry sheet.
class MoneyRecordRow extends StatelessWidget {
  const MoneyRecordRow(this.record, {super.key, this.goalName});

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
