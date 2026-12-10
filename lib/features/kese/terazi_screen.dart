import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../domain/day.dart';
import '../../domain/finance/goals_money.dart';
import '../../domain/finance/money.dart';
import '../../domain/finance/terazi.dart';
import '../../domain/models.dart' show newId;
import '../../ui/theme.dart';
import '../../ui/widgets/buttons.dart';
import '../../ui/widgets/mesk_card.dart';
import 'kese_controller.dart';
import 'money_entry_sheet.dart';
import 'scale_painter.dart';
import '../../ui/pixel/pixel_glyphs.dart';
import '../../ui/pixel/pixel_icon.dart';

/// The goal Hedef etkisi speaks of: the active non-Yastık goal with the
/// earliest projected date at its monthly allocation; without one, Yastık
/// when it has an allocation. Null when neither exists.
({String name, int monthlyKurus})? teraziNearestGoal(
  List<MoneyGoal> goals,
  List<MoneyRecord> records,
  LocalDay today,
) {
  MoneyGoal? nearest;
  LocalDay? nearestDate;
  for (final g in goals) {
    final target = g.targetKurus;
    if (g.isYastik || target == null) continue;
    // Reached goals stay reached, even once spent (Y19).
    if (!isActiveGoal(g, records)) continue;
    final balance = goalBalanceKurus(g.id, records);
    final date = projectedGoalDate(target - balance, g.monthlyKurus, today);
    if (date == null) continue;
    if (nearestDate == null || date.compareTo(nearestDate) < 0) {
      nearest = g;
      nearestDate = date;
    }
  }
  nearest ??= goals.firstWhereOrNull(
    (g) => g.isYastik && !g.archived && g.monthlyKurus > 0,
  );
  return nearest == null
      ? null
      : (name: nearest.name, monthlyKurus: nearest.monthlyKurus);
}

/// "12" or "5,3": one decimal under 10 hours, whole hours above; ",0" is
/// dropped.
String formatLaborHours(double hours) {
  final tenths = (hours * 10).round();
  if (tenths >= 100) return '${hours.round()}';
  return tenths % 10 == 0
      ? '${tenths ~/ 10}'
      : '${tenths ~/ 10},${tenths % 10}';
}

/// Kullanım başı, rounded to whole lira from 10 ₺ up (no fake precision).
String formatPerUse(int kurus) =>
    formatMoney(kurus >= 1000 ? (kurus + 50) ~/ 100 * 100 : kurus);

const Map<TeraziNeed, String> _needLabels = {
  TeraziNeed.ihtiyac: 'İhtiyaç',
  TeraziNeed.isterim: 'İsterim',
  TeraziNeed.heves: 'Heves',
};

const Map<TeraziFrequency, String> _frequencyLabels = {
  TeraziFrequency.herGun: 'Her gün',
  TeraziFrequency.haftada: 'Haftada',
  TeraziFrequency.ayda: 'Ayda',
  TeraziFrequency.nadiren: 'Nadiren',
};

/// Terazi: "is it worth it?" The inputs of spec §3, the results weighed
/// live, and Al / Bekleme listesine koy / Vazgeç.
class TeraziScreen extends ConsumerStatefulWidget {
  const TeraziScreen({super.key});

  @override
  ConsumerState<TeraziScreen> createState() => _TeraziScreenState();
}

class _TeraziScreenState extends ConsumerState<TeraziScreen> {
  /// One id per weighing, so a double tap decides the item once.
  final String _id = newId();
  final _name = TextEditingController();
  final _price = TextEditingController();
  final List<TextEditingController> _seen = [];
  TeraziNeed _need = TeraziNeed.isterim;
  TeraziFrequency _frequency = TeraziFrequency.ayda;
  int _benefit = 3;
  bool _busy = false;

  /// The last price that read, kept while the field is mid-typing ("2.40"
  /// on the way to "2.400"), so the results do not flicker; cleared when
  /// the field is emptied (Y22).
  int? _shownPrice;

  @override
  void dispose() {
    for (final c in [_name, _price, ..._seen]) {
      c.dispose();
    }
    super.dispose();
  }

  List<int> get _seenPrices => [for (final c in _seen) ?parseMoney(c.text)];

  TeraziItem _draft(String name, int priceKurus) => TeraziItem(
    id: _id,
    name: name,
    priceKurus: priceKurus,
    need: _need,
    frequency: _frequency,
    benefit: _benefit,
    seenPricesKurus: _seenPrices,
    // The controller sets the status and the decision time.
    status: TeraziStatus.waiting,
    decidedAt: ref.read(clockProvider).nowUtc(),
  );

  /// Runs a decision, then goes back to Kese with a calm note.
  Future<void> _decide(
    String message,
    Future<void> Function(KeseController c) write,
  ) async {
    if (_busy) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await write(ref.read(keseControllerProvider));
    } on Object {
      if (!mounted) return;
      setState(() => _busy = false);
      messenger.showSnackBar(
        const SnackBar(content: Text('Kaydedilemedi, tekrar dene.')),
      );
      return;
    }
    if (!mounted) return;
    messenger.showSnackBar(SnackBar(content: Text(message)));
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/kese');
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(keseSettingsProvider).value;
    final items = ref.watch(teraziItemsProvider).value ?? const [];
    final goals = ref.watch(moneyGoalsProvider).value ?? const [];
    final records = ref.watch(moneyRecordsProvider).value ?? const [];
    final today = ref.watch(todayProvider).value;
    final name = _name.text.trim();
    final price = parseMoney(_price.text);
    final shown = _shownPrice;
    final nearest = today == null
        ? null
        : teraziNearestGoal(goals, records, today);
    final result = shown == null
        ? null
        : weigh(
            name: name,
            priceKurus: shown,
            need: _need,
            frequency: _frequency,
            benefit: _benefit,
            seenPricesKurus: _seenPrices,
            settings: settings,
            history: items,
            nearestGoal: nearest,
          );
    // Under half a week the ceil would still say "~1 hafta": not shown.
    final showDelay =
        shown != null &&
        nearest != null &&
        shown * 104 >= nearest.monthlyKurus * 12;
    final canDecide = name.isNotEmpty && price != null && !_busy;
    return Scaffold(
      appBar: AppBar(title: const Text('Terazi', style: MeskType.sectionTitle)),
      body: SafeArea(
        top: false,
        // Not lazy: every input keeps its text while scrolled away.
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            20,
            8,
            20,
            32 + MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Almadan önce tart: emeğini, kullanımını, gördüğün '
                'fiyatları.',
                style: MeskType.caption,
              ),
              const SizedBox(height: 12),
              TextField(
                key: const ValueKey('terazi-name'),
                controller: _name,
                maxLength: 60,
                textCapitalization: TextCapitalization.sentences,
                style: MeskType.body15,
                decoration: const InputDecoration(
                  labelText: 'Ne almak istiyorsun?',
                  counterText: '',
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 12),
              MoneyAmountField(
                key: const ValueKey('terazi-price'),
                controller: _price,
                label: 'Fiyat',
                onChanged: (text) => setState(() {
                  if (text.trim().isEmpty) {
                    _shownPrice = null;
                  } else {
                    _shownPrice = parseMoney(text) ?? _shownPrice;
                  }
                }),
              ),
              const SizedBox(height: 20),
              const MeskLabel('İhtiyaç mı?'),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final n in TeraziNeed.values)
                    _chip(_needLabels[n]!, _need == n, () => _need = n),
                ],
              ),
              const SizedBox(height: 16),
              const MeskLabel('Ne sıklıkla?'),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final f in TeraziFrequency.values)
                    _chip(
                      _frequencyLabels[f]!,
                      _frequency == f,
                      () => _frequency = f,
                    ),
                ],
              ),
              const SizedBox(height: 16),
              const MeskLabel('Fayda / zevk'),
              const SizedBox(height: 4),
              _BenefitDots(
                value: _benefit,
                onChanged: (v) => setState(() => _benefit = v),
              ),
              const SizedBox(height: 16),
              const MeskLabel('Başka yerde gördüğün fiyat'),
              for (final (i, c) in _seen.indexed)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: MoneyAmountField(
                          key: ValueKey('terazi-seen-$i'),
                          controller: c,
                          label: 'Gördüğün fiyat',
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Fiyatı kaldır',
                        icon: const PixelIcon(
                          PixelGlyph.close,
                          color: MeskColors.muted,
                        ),
                        onPressed: () => setState(() {
                          _seen.removeAt(i).dispose();
                        }),
                      ),
                    ],
                  ),
                ),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: MeskTextButton(
                  '+ fiyat ekle',
                  key: const ValueKey('terazi-add-price'),
                  onPressed: () =>
                      setState(() => _seen.add(TextEditingController())),
                ),
              ),
              if (result != null) ...[
                const SizedBox(height: 12),
                _Results(result, showDelay: showDelay),
              ],
              const SizedBox(height: 20),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  MeskPrimaryButton(
                    key: const ValueKey('terazi-buy'),
                    label: 'Al',
                    onPressed: canDecide
                        ? () => _decide(
                            'Gider olarak yazıldı.',
                            (c) => c.teraziBuy(_draft(name, price)),
                          )
                        : null,
                  ),
                  MeskSecondaryButton(
                    key: const ValueKey('terazi-wait'),
                    label: 'Bekleme listesine koy',
                    onPressed: canDecide
                        ? () => _decide(
                            'Bekleme listesinde; 48 saat sonra sorarım.',
                            (c) => c.teraziWait(_draft(name, price)),
                          )
                        : null,
                  ),
                  MeskSecondaryButton(
                    key: const ValueKey('terazi-give-up'),
                    label: 'Vazgeç',
                    onPressed: canDecide
                        ? () => _decide(
                            '${formatMoney(price)} kesede kaldı.',
                            (c) => c.teraziGiveUp(_draft(name, price)),
                          )
                        : null,
                  ),
                ],
              ),
            ],
          ),
        ),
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

/// Fayda / zevk, 1–5: five dots, each a 44 px target.
class _BenefitDots extends StatelessWidget {
  const _BenefitDots({required this.value, required this.onChanged});

  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (var i = 1; i <= 5; i++)
        Semantics(
          button: true,
          selected: i <= value,
          label: 'Fayda $i / 5',
          child: InkWell(
            key: ValueKey('terazi-benefit-$i'),
            customBorder: const CircleBorder(),
            onTap: () => onChanged(i),
            child: SizedBox.square(
              dimension: 44,
              child: Center(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  width: 16,
                  height: 16,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: i <= value ? MeskColors.accent : Colors.transparent,
                    border: Border.all(
                      color: i <= value
                          ? MeskColors.accent
                          : MeskColors.giltDeep,
                      width: 1.5,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
    ],
  );
}

/// The weighed results: the scale and its verdict, then one line per
/// finding.
class _Results extends StatelessWidget {
  const _Results(this.result, {required this.showDelay});

  final TeraziResult result;
  final bool showDelay;

  @override
  Widget build(BuildContext context) {
    final r = result;
    final hours = r.laborHours;
    final over = r.overPercent;
    final lastPaid = r.lastPaidKurus;
    final delay = r.goalDelayWeeks;
    final lines = <(PixelGlyph, String)>[
      if (hours != null)
        (PixelGlyph.schedule, '${formatLaborHours(hours)} saatlik emeğin'),
      (
        PixelGlyph.repeat,
        'kullanım başı ~${formatPerUse(r.perUseKurus)} (1 yıl)',
      ),
      if (over != null)
        (
          PixelGlyph.warningAmberRounded,
          'Gördüğün en ucuz fiyattan %$over pahalı',
        )
      else if (r.isCheapest)
        (PixelGlyph.check, 'Gördüğün en ucuz fiyat bu'),
      if (lastPaid != null)
        (PixelGlyph.history, 'Geçen sefer ${formatMoney(lastPaid)} ödemiştin'),
      if (showDelay && delay != null && r.goalName != null)
        (
          PixelGlyph.flagOutlined,
          'Bu, ${r.goalName} hedefini ~$delay hafta geciktirir',
        ),
    ];
    return MeskCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(child: TeraziScale(verdict: r.verdict)),
          const SizedBox(height: 8),
          Text(
            r.verdict.label,
            key: const ValueKey('terazi-verdict'),
            textAlign: TextAlign.center,
            style: MeskType.screenTitle.copyWith(color: MeskColors.accent),
          ),
          const SizedBox(height: 2),
          Text(r.reason, textAlign: TextAlign.center, style: MeskType.body14),
          const SizedBox(height: 14),
          const Divider(height: 1, color: MeskColors.divider),
          const SizedBox(height: 6),
          for (final (icon, text) in lines)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 10,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: PixelIcon(icon, size: 18, color: MeskColors.accent),
                  ),
                  Expanded(
                    child: Text(
                      text,
                      style: MeskType.body14.copyWith(
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
