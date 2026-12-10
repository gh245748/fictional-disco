import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../domain/day.dart';
import '../../domain/finance/goals_money.dart';
import '../../domain/finance/money.dart';
import '../../domain/format.dart';
import '../../domain/models.dart' show newId;
import '../../ui/theme.dart';
import '../../ui/widgets/buttons.dart';
import 'kese_controller.dart';
import '../../ui/pixel/pixel_glyphs.dart';

/// "2.400,50": [kurus] as typed into an amount field, without "₺".
String moneyInputText(int kurus) =>
    formatMoney(kurus).replaceFirst(RegExp(r'\s*₺$'), '');

/// Kese notes a field that does not read in a muted tone, never the theme's
/// red: the error line and its underline.
InputDecoration calmErrors(InputDecoration d) => d.copyWith(
  errorStyle: MeskType.caption,
  errorMaxLines: 3,
  errorBorder: const UnderlineInputBorder(
    borderSide: BorderSide(color: MeskColors.muted),
  ),
  focusedErrorBorder: const UnderlineInputBorder(
    borderSide: BorderSide(color: MeskColors.muted, width: 2),
  ),
);

/// Gives [child]'s fields a muted error color, so labels and icons of a
/// field in error do not turn red either.
class CalmErrors extends StatelessWidget {
  const CalmErrors({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Theme(
      data: theme.copyWith(
        colorScheme: theme.colorScheme.copyWith(error: MeskColors.muted),
      ),
      child: child,
    );
  }
}

/// Asks before a Kese record or payment is removed: [title], one line on
/// what follows, "Vazgeç" and [action]. True when confirmed.
Future<bool> confirmKeseRemoval(
  BuildContext context, {
  required String title,
  required String body,
  required String action,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: MeskColors.surface,
      title: Text(title, style: MeskType.sectionTitle),
      content: Text(
        body,
        style: MeskType.body14.copyWith(fontWeight: FontWeight.w400),
      ),
      actions: [
        MeskTextButton(
          'Vazgeç',
          onPressed: () => Navigator.pop(context, false),
        ),
        MeskTextButton(
          action,
          color: MeskColors.text,
          onPressed: () => Navigator.pop(context, true),
        ),
      ],
    ),
  );
  return ok ?? false;
}

/// An amount in ₺ on the numeric keyboard: digits, "." grouping and ","
/// for kuruş, read with [parseMoney]. Says calmly when the text does not
/// read as an amount.
class MoneyAmountField extends StatelessWidget {
  const MoneyAmountField({
    super.key,
    required this.controller,
    required this.label,
    this.helper,
    this.autofocus = false,
    this.onChanged,
  });

  final TextEditingController controller;
  final String label;
  final String? helper;
  final bool autofocus;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    final text = controller.text.trim();
    final invalid = text.isNotEmpty && parseMoney(text) == null;
    return CalmErrors(
      child: TextField(
        controller: controller,
        autofocus: autofocus,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[0-9.,]'))],
        maxLength: 16,
        style: MeskType.body15,
        decoration: calmErrors(
          InputDecoration(
            labelText: label,
            helperText: helper,
            helperMaxLines: 3,
            errorText: invalid ? 'Örnek: 2.400 ya da 2.400,50' : null,
            suffixText: '₺',
            counterText: '',
          ),
        ),
        onChanged: onChanged,
      ),
    );
  }
}

/// Opens the quick entry sheet: a new [kind] record (income or expense),
/// or [record] to edit, with "Sil".
Future<void> showMoneyEntrySheet(
  BuildContext context, {
  MoneyKind kind = MoneyKind.expense,
  MoneyRecord? record,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: MeskColors.surface,
  builder: (_) => MoneyEntrySheet(kind: record?.kind ?? kind, record: record),
);

/// Amount, category chips, an optional note and the date (today by
/// default). "Kaydet" waits for an amount that parses.
class MoneyEntrySheet extends ConsumerStatefulWidget {
  const MoneyEntrySheet({super.key, required this.kind, this.record});

  final MoneyKind kind;

  /// The record being edited; null for a new one.
  final MoneyRecord? record;

  @override
  ConsumerState<MoneyEntrySheet> createState() => _MoneyEntrySheetState();
}

class _MoneyEntrySheetState extends ConsumerState<MoneyEntrySheet> {
  late final _amount = TextEditingController(
    text: widget.record == null
        ? null
        : moneyInputText(widget.record!.amountKurus),
  );
  late final _note = TextEditingController(text: widget.record?.note);
  late final LocalDay _today =
      ref.read(todayProvider).value ?? todayOf(ref.read(clockProvider), 0);
  late LocalDay _day = widget.record?.day ?? _today;
  late IncomeCategory _income =
      widget.record?.incomeCategory ?? IncomeCategory.ekGelir;
  late ExpenseCategory _expense =
      widget.record?.expenseCategory ?? ExpenseCategory.ihtiyac;
  bool _busy = false;

  /// The controller refused the write: a goal's money depends on it (Y20).
  bool _refused = false;

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  String get _title {
    if (widget.record != null) return 'Kaydı düzenle';
    return widget.kind == MoneyKind.income ? 'Gelir' : 'Gider';
  }

  /// Maaş and Ek gelir; Devir only when editing the setup's Devir.
  List<IncomeCategory> get _incomeChoices => [
    IncomeCategory.maas,
    IncomeCategory.ekGelir,
    if (widget.record?.incomeCategory == IncomeCategory.devir)
      IncomeCategory.devir,
  ];

  /// Up to today: money that has not come or gone yet is not recorded.
  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: (_day.compareTo(_today) > 0 ? _today : _day).toDateTime(),
      firstDate: DateTime(2000),
      lastDate: _today.toDateTime(),
    );
    if (picked == null || !mounted) return;
    setState(() => _day = LocalDay(picked.year, picked.month, picked.day));
  }

  Future<void> _run(Future<void> Function(KeseController c) write) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await write(ref.read(keseControllerProvider));
    } on GoalOverdrawnError {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _refused = true;
      });
      return;
    } on Object {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Kaydedilemedi, tekrar dene.')),
      );
      return;
    }
    if (mounted) Navigator.pop(context);
  }

  Future<void> _delete(MoneyRecord record) async {
    final maas =
        record.kind == MoneyKind.income &&
        record.incomeCategory == IncomeCategory.maas;
    final ok = await confirmKeseRemoval(
      context,
      title: 'Kaydı sil?',
      body: maas ? 'Dönem sınırı da değişir.' : 'Bu kayıt silinir.',
      action: 'Sil',
    );
    if (!ok || !mounted) return;
    await _run((c) => c.deleteRecord(record));
  }

  Future<void> _save(int kurus) {
    final note = _note.text.trim();
    final income = widget.kind == MoneyKind.income ? _income : null;
    final expense = widget.kind == MoneyKind.expense ? _expense : null;
    final existing = widget.record;
    return _run((c) {
      if (existing != null) {
        return c.updateRecord(
          existing.copyWith(
            amountKurus: kurus,
            day: _day,
            note: note.isEmpty ? null : note,
            incomeCategory: income ?? existing.incomeCategory,
            expenseCategory: expense ?? existing.expenseCategory,
          ),
        );
      }
      return c.addRecord(
        MoneyRecord(
          id: newId(),
          kind: widget.kind,
          amountKurus: kurus,
          day: _day,
          note: note.isEmpty ? null : note,
          incomeCategory: income,
          expenseCategory: expense,
          createdAt: ref.read(clockProvider).nowUtc(),
        ),
      );
    });
  }

  /// Whether saving [record] with [kurus] would take its goal below 0.
  bool _overdraws(MoneyRecord? record, int? kurus) {
    final records = ref.watch(moneyRecordsProvider).value;
    if (record == null || record.goalId == null) return false;
    if (kurus == null || records == null) return false;
    return overdrawsGoal(records, [
      for (final r in records)
        if (r.id != record.id) r,
      record.copyWith(amountKurus: kurus),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final kurus = parseMoney(_amount.text);
    final record = widget.record;
    final overdraws = _overdraws(record, kurus);
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        24,
        20,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            header: true,
            child: Text(_title, style: MeskType.sectionTitle),
          ),
          const SizedBox(height: 16),
          MoneyAmountField(
            key: const ValueKey('money-amount'),
            controller: _amount,
            label: 'Tutar',
            autofocus: record == null,
            onChanged: (_) => setState(() => _refused = false),
          ),
          if (overdraws || _refused)
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text(goalShortMessage, style: MeskType.caption),
            ),
          if (widget.kind == MoneyKind.income ||
              widget.kind == MoneyKind.expense) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                if (widget.kind == MoneyKind.income)
                  for (final c in _incomeChoices)
                    _chip(c.label, _income == c, () => _income = c)
                else
                  for (final c in ExpenseCategory.values)
                    _chip(c.label, _expense == c, () => _expense = c),
              ],
            ),
          ],
          const SizedBox(height: 8),
          TextField(
            key: const ValueKey('money-note'),
            controller: _note,
            maxLength: 60,
            textCapitalization: TextCapitalization.sentences,
            style: MeskType.body15,
            decoration: const InputDecoration(
              labelText: 'Not (isteğe bağlı)',
              counterText: '',
            ),
          ),
          const SizedBox(height: 16),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: MeskSecondaryButton(
              key: const ValueKey('money-date'),
              label: _day == _today ? 'Bugün' : formatDate(_day.toDateTime()),
              icon: PixelGlyph.event,
              onPressed: _busy ? null : _pickDate,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            spacing: 8,
            children: [
              if (record != null)
                MeskTextButton(
                  'Sil',
                  color: MeskColors.muted,
                  onPressed: _busy ? null : () => _delete(record),
                ),
              const Spacer(),
              MeskPrimaryButton(
                key: const ValueKey('money-save'),
                label: 'Kaydet',
                onPressed: kurus == null || overdraws || _busy
                    ? null
                    : () => _save(kurus),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _chip(String label, bool selected, VoidCallback select) => ChoiceChip(
    label: Text(label),
    selected: selected,
    side: selected ? meskSelectedChipSide : null,
    onSelected: (_) => setState(select),
  );
}
