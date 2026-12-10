import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../domain/day.dart';
import '../../domain/finance/money.dart';
import '../../domain/format.dart';
import '../../domain/models.dart' show newId;
import '../../ui/theme.dart';
import '../../ui/widgets/buttons.dart';
import '../../ui/widgets/mesk_card.dart';
import 'kese_controller.dart';
import 'money_entry_sheet.dart';
import '../../ui/pixel/pixel_glyphs.dart';

/// "Her ayın 5. günü · Sabit".
String recurringDetail(RecurringPayment p) =>
    'Her ayın ${p.dayOfMonth}. günü · ${p.category.label}';

/// Düzenli ödemeler: rent, bills and subscriptions, entered once and booked
/// on their day every month.
class RecurringScreen extends ConsumerWidget {
  const RecurringScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref.watch(recurringProvider).value;
    final active = [
      for (final p in all ?? const <RecurringPayment>[])
        if (!p.archived) p,
    ]..sort((a, b) => trCompare(a.name, b.name));
    return Scaffold(
      appBar: AppBar(
        title: const Text('Düzenli ödemeler', style: MeskType.sectionTitle),
      ),
      body: all == null
          ? const SizedBox.shrink()
          : SafeArea(
              bottom: false,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 16,
                  children: [
                    const Text(
                      'Kira, fatura, abonelik: bir kez gir, her ay gününde '
                      "kendiliğinden yazılsın. Yazılan bir kaydı Kese'de "
                      'düzeltebilir ya da silebilirsin.',
                      style: MeskType.caption,
                    ),
                    if (active.isEmpty)
                      const MeskCard(
                        child: Text(
                          'Henüz düzenli ödemen yok.',
                          style: MeskType.caption,
                        ),
                      )
                    else
                      MeskCard(
                        padding: EdgeInsets.zero,
                        child: Column(
                          children: [
                            for (final (i, p) in active.indexed)
                              DecoratedBox(
                                decoration: i == active.length - 1
                                    ? const BoxDecoration()
                                    : const BoxDecoration(
                                        border: Border(
                                          bottom: BorderSide(
                                            color: MeskColors.frameMuted,
                                          ),
                                        ),
                                      ),
                                child: _RecurringRow(p),
                              ),
                          ],
                        ),
                      ),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: MeskPrimaryButton(
                        key: const ValueKey('recurring-add'),
                        label: 'Düzenli ödeme ekle',
                        icon: PixelGlyph.add,
                        onPressed: () => _showRecurringSheet(context),
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

class _RecurringRow extends StatelessWidget {
  const _RecurringRow(this.payment);

  final RecurringPayment payment;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: () => _showRecurringSheet(context, payment: payment),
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
                  Text(payment.name, style: MeskType.body15),
                  Text(recurringDetail(payment), style: MeskType.caption),
                ],
              ),
            ),
            Text(formatMoney(payment.amountKurus), style: MeskType.body15),
          ],
        ),
      ),
    ),
  );
}

Future<void> _showRecurringSheet(
  BuildContext context, {
  RecurringPayment? payment,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: MeskColors.surface,
  builder: (_) => _RecurringSheet(payment: payment),
);

/// Name, amount, category (Sabit by default) and day of the month. An
/// existing payment can be stopped; the records already booked stay.
class _RecurringSheet extends ConsumerStatefulWidget {
  const _RecurringSheet({this.payment});

  final RecurringPayment? payment;

  @override
  ConsumerState<_RecurringSheet> createState() => _RecurringSheetState();
}

class _RecurringSheetState extends ConsumerState<_RecurringSheet> {
  late final _name = TextEditingController(text: widget.payment?.name);
  late final _amount = TextEditingController(
    text: widget.payment == null
        ? null
        : moneyInputText(widget.payment!.amountKurus),
  );
  late final _day = TextEditingController(
    text: widget.payment == null ? null : '${widget.payment!.dayOfMonth}',
  );
  late ExpenseCategory _category =
      widget.payment?.category ?? ExpenseCategory.sabit;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    _day.dispose();
    super.dispose();
  }

  int? get _dayValue {
    final v = int.tryParse(_day.text.trim());
    return v != null && v >= 1 && v <= 31 ? v : null;
  }

  Future<void> _run(Future<void> Function(KeseController c) write) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await write(ref.read(keseControllerProvider));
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

  /// Asks first; the records already booked stay.
  Future<void> _stop(RecurringPayment p) async {
    final ok = await confirmKeseRemoval(
      context,
      title: 'Düzenli ödemeyi durdur?',
      body: 'Yazılmış kayıtlar kalır; yenileri yazılmaz.',
      action: 'Durdur',
    );
    if (!ok || !mounted) return;
    await _run((c) => c.putRecurring(p.copyWith(archived: true)));
  }

  Future<void> _save(String name, int kurus, int day) {
    final existing = widget.payment;
    final LocalDay today =
        ref.read(todayProvider).value ?? todayOf(ref.read(clockProvider), 0);
    return _run(
      (c) => c.putRecurring(
        existing?.copyWith(
              name: name,
              amountKurus: kurus,
              category: _category,
              dayOfMonth: day,
            ) ??
            RecurringPayment(
              id: newId(),
              name: name,
              amountKurus: kurus,
              category: _category,
              dayOfMonth: day,
              createdDay: today,
            ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final name = _name.text.trim();
    final kurus = parseMoney(_amount.text);
    final day = _dayValue;
    final existing = widget.payment;
    return CalmErrors(
      child: SingleChildScrollView(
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
              child: Text(
                existing == null ? 'Düzenli ödeme' : existing.name,
                style: MeskType.sectionTitle,
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              key: const ValueKey('recurring-name'),
              controller: _name,
              maxLength: 40,
              textCapitalization: TextCapitalization.sentences,
              style: MeskType.body15,
              decoration: const InputDecoration(
                labelText: 'Ad',
                counterText: '',
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            MoneyAmountField(
              key: const ValueKey('recurring-amount'),
              controller: _amount,
              label: 'Tutar',
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                for (final c in ExpenseCategory.values)
                  ChoiceChip(
                    label: Text(c.label),
                    selected: _category == c,
                    side: _category == c ? meskSelectedChipSide : null,
                    onSelected: (_) => setState(() => _category = c),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              key: const ValueKey('recurring-day'),
              controller: _day,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              maxLength: 2,
              style: MeskType.body15,
              decoration: calmErrors(
                InputDecoration(
                  labelText: 'Ayın kaçında',
                  helperText: 'Kısa aylarda ayın son günü yazılır.',
                  errorText: _day.text.isNotEmpty && day == null
                      ? '1 ile 31 arasında bir gün'
                      : null,
                  counterText: '',
                ),
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 16),
            Row(
              spacing: 8,
              children: [
                if (existing != null)
                  MeskTextButton(
                    'Durdur',
                    color: MeskColors.muted,
                    onPressed: _busy ? null : () => _stop(existing),
                  ),
                const Spacer(),
                MeskPrimaryButton(
                  key: const ValueKey('recurring-save'),
                  label: 'Kaydet',
                  onPressed:
                      name.isEmpty || kurus == null || day == null || _busy
                      ? null
                      : () => _save(name, kurus, day),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
