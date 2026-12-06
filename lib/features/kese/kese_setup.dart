import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/finance/money.dart';
import '../../ui/theme.dart';
import '../../ui/widgets/buttons.dart';
import 'kese_controller.dart';
import 'kese_fields.dart';
import 'money_entry_sheet.dart';

/// The Kese setup, a required gate: net salary and payday, and optionally
/// the monthly hours, the money to spend now (the first period's Devir),
/// the essentials estimate and the cushion that opens Yastık.
class KeseSetup extends ConsumerStatefulWidget {
  const KeseSetup({super.key});

  @override
  ConsumerState<KeseSetup> createState() => _KeseSetupState();
}

class _KeseSetupState extends ConsumerState<KeseSetup> {
  final _salary = TextEditingController();
  final _payday = TextEditingController();
  final _hours = TextEditingController(text: '225');
  final _spendable = TextEditingController();
  final _essentials = TextEditingController();
  final _cushion = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [
      _salary,
      _payday,
      _hours,
      _spendable,
      _essentials,
      _cushion,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  /// An optional amount: 0 when empty, null when it does not parse.
  static int? _optional(TextEditingController c) {
    final text = c.text.trim();
    return text.isEmpty ? 0 : parseMoney(text);
  }

  int? get _paydayValue => parsePayday(_payday.text);

  int? get _hoursValue => parseMonthlyHours(_hours.text);

  bool get _valid =>
      parseMoney(_salary.text) != null &&
      _paydayValue != null &&
      _hoursValue != null &&
      _optional(_spendable) != null &&
      _optional(_essentials) != null &&
      _optional(_cushion) != null;

  Future<void> _save() async {
    if (!_valid || _busy) return;
    setState(() => _busy = true);
    final essentials = _optional(_essentials)!;
    try {
      await ref
          .read(keseControllerProvider)
          .completeSetup(
            netSalaryKurus: parseMoney(_salary.text)!,
            payday: _paydayValue!,
            monthlyHours: _hoursValue!,
            spendableKurus: _optional(_spendable)!,
            essentialsEstimateKurus: essentials == 0 ? null : essentials,
            cushionKurus: _optional(_cushion),
          );
    } on Object {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Kaydedilemedi, tekrar dene.')),
      );
    }
    // On success the settings arrive and Kese shows its main view.
  }

  void _changed(String _) => setState(() {});

  Widget _money(String key, TextEditingController c, String label, String? h) =>
      MoneyAmountField(
        key: ValueKey(key),
        controller: c,
        label: label,
        helper: h,
        onChanged: _changed,
      );

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      bottom: false,
      // Not a lazy list: a field scrolled out of view keeps its text.
      child: CalmErrors(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Kese', style: MeskType.screenTitle),
              const SizedBox(height: 8),
              const Text(
                'Geleni, gideni ve biriktirdiğini maaştan maaşa izle. '
                "Önce birkaç bilgi; sonra Ayarlar'dan değiştirebilirsin.",
                style: MeskType.caption,
              ),
              const SizedBox(height: 24),
              const MeskLabel('Maaş'),
              const SizedBox(height: 4),
              _money('kese-setup-salary', _salary, 'Net maaşın', null),
              const SizedBox(height: 12),
              paydayField(
                key: const ValueKey('kese-setup-payday'),
                controller: _payday,
                onChanged: _changed,
              ),
              const SizedBox(height: 12),
              monthlyHoursField(
                key: const ValueKey('kese-setup-hours'),
                controller: _hours,
                onChanged: _changed,
              ),
              const SizedBox(height: 24),
              const MeskLabel('Başlangıç'),
              const SizedBox(height: 4),
              _money(
                'kese-setup-spendable',
                _spendable,
                'Şu an harcanabilir paran',
                'İlk dönem bununla açılır.',
              ),
              const SizedBox(height: 12),
              _money(
                'kese-setup-essentials',
                _essentials,
                'Aylık zorunlu giderin (tahmini, isteğe bağlı)',
                'Kira, fatura, market. Yastık gerçek kayıtlar birikene kadar '
                    'bunu kullanır.',
              ),
              const SizedBox(height: 12),
              _money(
                'kese-setup-cushion',
                _cushion,
                'Kenarda duran birikimin (isteğe bağlı)',
                'Yastık bununla açılır.',
              ),
              const SizedBox(height: 28),
              MeskPrimaryButton(
                key: const ValueKey('kese-setup-save'),
                label: "Kese'yi kur",
                onPressed: _valid && !_busy ? _save : null,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
