import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../domain/finance/money.dart';
import '../../ui/theme.dart';
import '../../ui/widgets/buttons.dart';
import '../../ui/widgets/mesk_card.dart';
import '../kese/kese_controller.dart';
import '../kese/money_entry_sheet.dart';

/// Ayarlar → Kese: the salary, payday, monthly hours, essentials estimate
/// and regret threshold, edited in a sheet. Hidden until Kese is set up.
class KeseSettingsSection extends ConsumerWidget {
  const KeseSettingsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(keseSettingsProvider).value;
    if (s == null) return const SizedBox.shrink();
    final essentials = s.essentialsEstimateKurus;
    final lines = [
      'Net maaş: ${formatMoney(s.netSalaryKurus)}',
      'Maaş günü: her ayın ${s.payday}. günü',
      'Aylık çalışma: ${s.monthlyHours} saat',
      'Zorunlu gider tahmini: '
          '${essentials == null ? 'yok' : formatMoney(essentials)}',
      '"Fayda verdi mi?" sorusu: ${formatMoney(s.regretThresholdKurus)} '
          've üstü',
    ];
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          const MeskLabel('Kese'),
          MeskCard(
            key: const ValueKey('settings-kese'),
            onTap: () => showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              useSafeArea: true,
              backgroundColor: MeskColors.surface,
              builder: (_) => KeseSettingsSheet(settings: s),
            ),
            child: Row(
              spacing: 12,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 4,
                    children: [
                      for (final l in lines)
                        Text(
                          l,
                          style: MeskType.body14.copyWith(
                            fontWeight: FontWeight.w400,
                          ),
                        ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right, color: MeskColors.faint),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Edits [settings]; "Kaydet" waits until every field reads. The
/// essentials estimate may be left empty.
class KeseSettingsSheet extends ConsumerStatefulWidget {
  const KeseSettingsSheet({super.key, required this.settings});

  final KeseSettings settings;

  @override
  ConsumerState<KeseSettingsSheet> createState() => _KeseSettingsSheetState();
}

class _KeseSettingsSheetState extends ConsumerState<KeseSettingsSheet> {
  late final _salary = TextEditingController(
    text: moneyInputText(widget.settings.netSalaryKurus),
  );
  late final _payday = TextEditingController(text: '${widget.settings.payday}');
  late final _hours = TextEditingController(
    text: '${widget.settings.monthlyHours}',
  );
  late final _essentials = TextEditingController(
    text: switch (widget.settings.essentialsEstimateKurus) {
      final k? => moneyInputText(k),
      null => '',
    },
  );
  late final _regret = TextEditingController(
    text: moneyInputText(widget.settings.regretThresholdKurus),
  );
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_salary, _payday, _hours, _essentials, _regret]) {
      c.dispose();
    }
    super.dispose();
  }

  static int? _intIn(TextEditingController c, int min, int max) {
    final v = int.tryParse(c.text.trim());
    return v != null && v >= min && v <= max ? v : null;
  }

  int? get _paydayValue => _intIn(_payday, 1, 31);

  /// At most every hour of a 31-day month, as in the setup.
  int? get _hoursValue => _intIn(_hours, 1, 744);

  /// Empty is fine (no estimate); otherwise it must read.
  bool get _essentialsValid =>
      _essentials.text.trim().isEmpty || parseMoney(_essentials.text) != null;

  bool get _valid =>
      parseMoney(_salary.text) != null &&
      _paydayValue != null &&
      _hoursValue != null &&
      _essentialsValid &&
      parseMoney(_regret.text) != null;

  Future<void> _save() async {
    if (!_valid || _busy) return;
    setState(() => _busy = true);
    final essentials = _essentials.text.trim().isEmpty
        ? null
        : parseMoney(_essentials.text);
    try {
      await ref
          .read(keseControllerProvider)
          .updateSettings(
            widget.settings.copyWith(
              netSalaryKurus: parseMoney(_salary.text),
              payday: _paydayValue,
              monthlyHours: _hoursValue,
              essentialsEstimateKurus: essentials,
              regretThresholdKurus: parseMoney(_regret.text),
            ),
          );
      if (mounted) Navigator.of(context).pop();
    } on Object {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Kaydedilemedi, tekrar dene.')),
      );
    }
  }

  void _changed(String _) => setState(() {});

  Widget _money(String key, TextEditingController c, String label, String? h) =>
      MoneyAmountField(
        key: ValueKey('kese-settings-$key'),
        controller: c,
        label: label,
        helper: h,
        onChanged: _changed,
      );

  Widget _number(
    String key,
    TextEditingController c,
    String label,
    String helper, {
    required bool valid,
    required int maxLength,
  }) => TextField(
    key: ValueKey('kese-settings-$key'),
    controller: c,
    keyboardType: TextInputType.number,
    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
    maxLength: maxLength,
    style: MeskType.body15,
    decoration: InputDecoration(
      labelText: label,
      helperText: helper,
      helperMaxLines: 3,
      errorText: !valid ? helper : null,
      errorStyle: MeskType.caption,
      errorMaxLines: 3,
      counterText: '',
    ),
    onChanged: _changed,
  );

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          const Text('Kese', style: MeskType.sectionTitle),
          _money('salary', _salary, 'Net maaşın', null),
          _number(
            'payday',
            _payday,
            'Maaş günü',
            'Ayın kaçında yatar (1–31). Kısa aylarda ayın son günü sayılır.',
            valid: _paydayValue != null,
            maxLength: 2,
          ),
          _number(
            'hours',
            _hours,
            'Aylık çalışma saatin',
            'Terazi bir fiyatı kaç saatlik emeğin olarak da gösterir.',
            valid: _hoursValue != null,
            maxLength: 3,
          ),
          _money(
            'essentials',
            _essentials,
            'Aylık zorunlu giderin (tahmini, isteğe bağlı)',
            'Yastık, kapanmış dönemler birikene kadar bunu kullanır.',
          ),
          _money(
            'regret',
            _regret,
            '"Fayda verdi mi?" sorusu için en az tutar',
            'Bu tutar ve üstündeki İhtiyaç ve Keyif harcamaları bir ay sonra '
                'sorulur. Terazi\'den alınanlar her zaman sorulur.',
          ),
          const SizedBox(height: 4),
          MeskPrimaryButton(
            key: const ValueKey('kese-settings-save'),
            label: 'Kaydet',
            onPressed: _valid && !_busy ? _save : null,
          ),
        ],
      ),
    ),
  );
}
