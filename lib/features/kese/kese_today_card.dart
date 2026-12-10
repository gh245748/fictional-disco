import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../domain/finance/goals_money.dart';
import '../../domain/finance/money.dart';
import '../../domain/format.dart';
import '../../ui/theme.dart';
import '../../ui/widgets/buttons.dart';
import '../../ui/widgets/mesk_card.dart';
import '../certificates/certificate_view.dart';
import 'karne_screen.dart';
import 'kese_controller.dart';
import 'kese_providers.dart';
import 'money_entry_sheet.dart';
import 'periods_screen.dart';
import '../../ui/pixel/pixel_glyphs.dart';
import '../../ui/pixel/pixel_icon.dart';

/// One line of "Bu ay hedeflere: …".
typedef GoalAllocation = ({String goalId, String name, int kurus});

/// What "Bu ay hedeflere" offers: the monthly allocation of each active
/// goal (never more than it still needs), the goals in [goals] order with
/// Yastık last.
List<GoalAllocation> monthAllocations(
  List<MoneyGoal> goals,
  List<MoneyRecord> records,
) {
  final out = <GoalAllocation>[];
  for (final g in [
    ...goals.where((g) => !g.isYastik),
    ...goals.where((g) => g.isYastik),
  ]) {
    if (g.monthlyKurus <= 0 || !isActiveGoal(g, records)) continue;
    final target = g.targetKurus;
    var kurus = g.monthlyKurus;
    if (!g.isYastik && target != null) {
      final left = target - goalBalanceKurus(g.id, records);
      if (left > 0 && kurus > left) kurus = left;
    }
    out.add((goalId: g.id, name: g.name, kurus: kurus));
  }
  return out;
}

/// The "önce kendine öde" step after "Yattı": the allocations on offer, or
/// null. Kept apart from the due card, which the new Maaş answers.
class SalaryAllocationStep extends Notifier<List<GoalAllocation>?> {
  @override
  List<GoalAllocation>? build() => null;

  void offer(List<GoalAllocation> allocations) => state = allocations;

  void close() => state = null;
}

final salaryAllocationProvider =
    NotifierProvider<SalaryAllocationStep, List<GoalAllocation>?>(
      SalaryAllocationStep.new,
    );

/// Whether Bugün has a finance card to show.
final keseTodayVisibleProvider = Provider<bool>(
  (ref) =>
      ref.watch(salaryAllocationProvider) != null ||
      ref.watch(keseTodayCardProvider) != null,
);

void _snack(BuildContext context, String text) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(text)));

/// Bugün's one finance card: the allocation step after "Yattı", else the
/// due card of [keseTodayCardProvider].
class KeseTodayCardSlot extends ConsumerWidget {
  const KeseTodayCardSlot({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final allocations = ref.watch(salaryAllocationProvider);
    if (allocations != null) return AllocationCardView(allocations);
    final card = ref.watch(keseTodayCardProvider);
    return card == null ? const SizedBox.shrink() : KeseCardView(card);
  }
}

/// The card for [card].
class KeseCardView extends StatelessWidget {
  const KeseCardView(this.card, {super.key});

  final KeseTodayCard card;

  @override
  Widget build(BuildContext context) => switch (card) {
    SalaryCard c => _SalaryCardView(
      c,
      key: ValueKey('salary-${c.expectedPayday.toIso()}'),
    ),
    KarneCard c => _KarneCardView(c),
    WaitingCard c => _WaitingCardView(c),
    RegretCard c => _RegretCardView(c),
  };
}

/// A title line with a leading glyph and an optional close button.
class _Title extends StatelessWidget {
  const _Title(this.text, {required this.icon, this.onClose, this.closeKey});

  final String text;
  final PixelGlyph icon;
  final VoidCallback? onClose;
  final Key? closeKey;

  @override
  Widget build(BuildContext context) => Row(
    spacing: 10,
    children: [
      PixelIcon(icon, size: 20, color: MeskColors.accent),
      Expanded(
        child: Text(
          text,
          style: MeskType.body15.copyWith(fontWeight: FontWeight.w600),
        ),
      ),
      if (onClose != null)
        IconButton(
          key: closeKey,
          tooltip: 'Kapat',
          constraints: const BoxConstraints.tightFor(width: 44, height: 44),
          padding: EdgeInsets.zero,
          icon: const PixelIcon(
            PixelGlyph.close,
            size: 18,
            color: MeskColors.muted,
          ),
          onPressed: onClose,
        ),
    ],
  );
}

/// The buttons of a card, in a row that wraps at large text.
class _Actions extends StatelessWidget {
  const _Actions(this.children);

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Wrap(
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: 8,
    runSpacing: 6,
    children: children,
  );
}

/// "Maaş yattı mı?": the salary, editable; "Yattı" records it today and
/// offers the month's allocations, "Henüz değil" asks again tomorrow.
class _SalaryCardView extends ConsumerStatefulWidget {
  const _SalaryCardView(this.card, {super.key});

  final SalaryCard card;

  @override
  ConsumerState<_SalaryCardView> createState() => _SalaryCardViewState();
}

class _SalaryCardViewState extends ConsumerState<_SalaryCardView> {
  final _amount = TextEditingController();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    // The salary from the settings, once they are read; the user's edits
    // are kept after that.
    ref.listenManual(keseSettingsProvider, (_, next) {
      final salary = next.value?.netSalaryKurus;
      if (salary != null && _amount.text.isEmpty) {
        _amount.text = moneyInputText(salary);
      }
    }, fireImmediately: true);
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _paid() async {
    final amount = parseMoney(_amount.text);
    if (amount == null || _busy) return;
    setState(() => _busy = true);
    final offer = monthAllocations(
      ref.read(moneyGoalsProvider).value ?? const [],
      ref.read(moneyRecordsProvider).value ?? const [],
    );
    final step = ref.read(salaryAllocationProvider.notifier);
    // Offered first, so the new period's karne card does not flash by.
    if (offer.isNotEmpty) step.offer(offer);
    try {
      await ref.read(keseControllerProvider).confirmSalary(amount);
    } on Object {
      step.close();
      if (!mounted) return;
      setState(() => _busy = false);
      _snack(context, 'Kaydedilemedi, tekrar dene.');
    }
  }

  Future<void> _later() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await ref.read(keseControllerProvider).snoozeSalaryCard();
    } on Object {
      if (!mounted) return;
      setState(() => _busy = false);
      _snack(context, 'Kaydedilemedi, tekrar dene.');
    }
  }

  @override
  Widget build(BuildContext context) {
    // Kept live for the allocations "Yattı" offers.
    ref
      ..watch(moneyGoalsProvider)
      ..watch(moneyRecordsProvider);
    final valid = parseMoney(_amount.text) != null;
    return MeskCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          const _Title('Maaş yattı mı?', icon: PixelGlyph.paymentsOutlined),
          Text(
            '${formatDayMonth(widget.card.expectedPayday.toDateTime())} '
            'bekleniyor',
            style: MeskType.caption,
          ),
          MoneyAmountField(
            key: const ValueKey('kese-salary-amount'),
            controller: _amount,
            label: 'Yatan tutar',
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 4),
          _Actions([
            MeskPrimaryButton(
              key: const ValueKey('kese-salary-paid'),
              label: 'Yattı',
              onPressed: valid && !_busy ? _paid : null,
            ),
            MeskTextButton(
              'Henüz değil',
              key: const ValueKey('kese-salary-later'),
              color: MeskColors.muted,
              onPressed: _busy ? null : _later,
            ),
          ]),
        ],
      ),
    );
  }
}

/// "Bu ay hedeflere: Bilgisayar 3.000 ₺ · Yastık 2.000 ₺", with "Kenara
/// koy" and "Bu ay değil".
class AllocationCardView extends ConsumerStatefulWidget {
  const AllocationCardView(this.allocations, {super.key});

  final List<GoalAllocation> allocations;

  @override
  ConsumerState<AllocationCardView> createState() => _AllocationCardViewState();
}

class _AllocationCardViewState extends ConsumerState<AllocationCardView> {
  bool _busy = false;

  Future<void> _put() async {
    if (_busy) return;
    setState(() => _busy = true);
    // Read before the save, so the step closes even if this card is gone
    // by the time the transfers are written.
    final step = ref.read(salaryAllocationProvider.notifier);
    try {
      await ref.read(keseControllerProvider).allocate({
        for (final a in widget.allocations) a.goalId: a.kurus,
      });
      step.close();
    } on Object {
      if (!mounted) return;
      setState(() => _busy = false);
      _snack(context, 'Kaydedilemedi, tekrar dene.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = [
      for (final a in widget.allocations) '${a.name} ${formatMoney(a.kurus)}',
    ].join(' · ');
    return MeskCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          const _Title('Önce kendine öde', icon: PixelGlyph.savingsOutlined),
          Text('Bu ay hedeflere: $list', style: MeskType.body15),
          const SizedBox(height: 4),
          _Actions([
            MeskPrimaryButton(
              key: const ValueKey('kese-allocate'),
              label: 'Kenara koy',
              onPressed: _busy ? null : _put,
            ),
            MeskTextButton(
              'Bu ay değil',
              key: const ValueKey('kese-allocate-skip'),
              color: MeskColors.muted,
              onPressed: _busy
                  ? null
                  : () => ref.read(salaryAllocationProvider.notifier).close(),
            ),
          ]),
        ],
      ),
    );
  }
}

/// "Kasım karnen hazır": opens the karne (which marks it seen); closing it
/// marks it seen too.
class _KarneCardView extends ConsumerWidget {
  const _KarneCardView(this.card);

  final KarneCard card;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final month = monthName(card.period.start);
    return MeskCard(
      padding: const EdgeInsets.fromLTRB(14, 6, 4, 6),
      onTap: () => context.push(karneRoute(card.period)),
      child: Row(
        spacing: 12,
        children: [
          CertificateSeal(mark: month.characters.first, size: 32),
          Expanded(child: Text('$month karnen hazır', style: MeskType.body15)),
          IconButton(
            key: const ValueKey('kese-karne-close'),
            tooltip: 'Kapat',
            constraints: const BoxConstraints.tightFor(width: 44, height: 44),
            padding: EdgeInsets.zero,
            icon: const PixelIcon(
              PixelGlyph.close,
              size: 18,
              color: MeskColors.muted,
            ),
            onPressed: () => ref
                .read(keseControllerProvider)
                .markKarneSeen(card.period.start)
                .ignore(),
          ),
        ],
      ),
    );
  }
}

/// "{ad} hâlâ istiyor musun?" once a Terazi wait is over: Al, Vazgeç or
/// another 48 hours.
class _WaitingCardView extends ConsumerWidget {
  const _WaitingCardView(this.card);

  final WaitingCard card;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final item = card.item;
    final c = ref.read(keseControllerProvider);
    return MeskCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          _Title('${item.name} hâlâ istiyor musun?', icon: PixelGlyph.balance),
          Text(formatMoney(item.priceKurus), style: MeskType.caption),
          const SizedBox(height: 4),
          _Actions([
            MeskPrimaryButton(
              label: 'Al',
              onPressed: () => c.teraziBuy(item).ignore(),
            ),
            MeskSecondaryButton(
              label: 'Vazgeç',
              onPressed: () => c.teraziGiveUp(item).ignore(),
            ),
            MeskTextButton(
              'Biraz daha bekle',
              color: MeskColors.muted,
              onPressed: () => c.waitMore(item.id).ignore(),
            ),
          ]),
        ],
      ),
    );
  }
}

/// "{not}: fayda verdi mi?" a month after a purchase: Evet, Kısmen, Hayır,
/// or closed for good.
class _RegretCardView extends ConsumerWidget {
  const _RegretCardView(this.card);

  final RegretCard card;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = card.record;
    final itemName = [
      for (final i in ref.watch(teraziItemsProvider).value ?? const [])
        if (i.id == r.teraziItemId) i.name,
    ].firstOrNull;
    final note = r.note?.trim();
    final name = (note != null && note.isNotEmpty)
        ? note
        : itemName ?? r.expenseCategory?.label ?? 'Harcama';
    final c = ref.read(keseControllerProvider);
    return MeskCard(
      padding: const EdgeInsets.fromLTRB(16, 6, 4, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 4,
        children: [
          _Title(
            '$name: fayda verdi mi?',
            icon: PixelGlyph.questionMarkRounded,
            closeKey: const ValueKey('kese-regret-close'),
            onClose: () => c.dismissRegret(r.id).ignore(),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [
                Text(
                  '${formatMoney(r.amountKurus)} · '
                  '${formatDayMonth(r.day.toDateTime())}',
                  style: MeskType.caption,
                ),
                const SizedBox(height: 4),
                _Actions([
                  for (final (label, answer) in [
                    ('Evet', RegretAnswer.evet),
                    ('Kısmen', RegretAnswer.kismen),
                    ('Hayır', RegretAnswer.hayir),
                  ])
                    MeskSecondaryButton(
                      label: label,
                      onPressed: () => c.answerRegret(r.id, answer).ignore(),
                    ),
                ]),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
