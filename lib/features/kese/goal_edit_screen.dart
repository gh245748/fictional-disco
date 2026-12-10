import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../domain/day.dart';
import '../../domain/finance/goals_money.dart';
import '../../domain/finance/money.dart';
import '../../domain/format.dart';
import '../../domain/models.dart' show newId;
import '../../ui/theme.dart';
import '../../ui/widgets/buttons.dart';
import 'goals_screen.dart';
import 'kese_controller.dart';
import 'kese_providers.dart';
import 'money_entry_sheet.dart';
import '../../ui/pixel/pixel_glyphs.dart';

/// A savings goal: name, icon, target, an optional date and the monthly
/// allocation, pre-filled from what the date needs. [goalId] null makes a
/// new goal. Yastık, which is permanent, only edits its allocation.
class MoneyGoalEditScreen extends ConsumerStatefulWidget {
  const MoneyGoalEditScreen({super.key, this.goalId});

  final String? goalId;

  @override
  ConsumerState<MoneyGoalEditScreen> createState() =>
      _MoneyGoalEditScreenState();
}

class _MoneyGoalEditScreenState extends ConsumerState<MoneyGoalEditScreen> {
  final _name = TextEditingController();
  final _target = TextEditingController();
  final _monthly = TextEditingController();

  /// "Elde olan": a new goal's starting balance (Y18).
  final _opening = TextEditingController();
  String? _icon;
  LocalDay? _deadline;

  /// Once the user types a monthly figure, the need no longer fills it.
  bool _monthlyEdited = false;
  bool _loaded = false;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_name, _target, _monthly, _opening]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Fills the fields from [g], once, before they are built.
  void _load(MoneyGoal? g) {
    _loaded = true;
    if (g == null) return;
    _name.text = g.name;
    _icon = g.icon;
    _deadline = g.deadline;
    if (g.targetKurus case final t?) _target.text = moneyInputText(t);
    if (g.monthlyKurus > 0) {
      _monthly.text = moneyInputText(g.monthlyKurus);
      _monthlyEdited = true;
    }
  }

  /// The balance the need is figured from: the goal's, or what a new goal
  /// starts with.
  int _balance(MoneyGoal? existing, List<MoneyRecord> records) =>
      existing == null
      ? parseMoney(_opening.text) ?? 0
      : goalBalanceKurus(existing.id, records);

  /// "Ayda X gerekir" for the fields as typed; null without a date, or
  /// once the date has passed.
  int? _need(int balance, LocalDay today, LocalDay? nextPayday) {
    final target = parseMoney(_target.text);
    final deadline = _deadline;
    if (target == null || deadline == null || nextPayday == null) return null;
    if (deadline.compareTo(today) < 0) return null;
    final draft = MoneyGoal(
      id: '',
      name: '',
      targetKurus: target,
      deadline: deadline,
      createdDay: today,
    );
    return monthlyNeedKurus(draft, balance, today, nextPayday);
  }

  /// Refills the monthly figure from the need unless the user set one.
  void _prefill(int? need) {
    if (_monthlyEdited || need == null) return;
    _monthly.text = need > 0 ? moneyInputText(need) : '';
  }

  /// From today on; an overdue date stays pickable, so the picker never
  /// opens on a day before its first.
  Future<void> _pickDate(LocalDay today, VoidCallback after) async {
    final initial = _deadline ?? today.addDays(180);
    final first = initial.compareTo(today) < 0 ? initial : today;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial.toDateTime(),
      firstDate: first.toDateTime(),
      lastDate: today.addDays(365 * 50).toDateTime(),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _deadline = LocalDay(picked.year, picked.month, picked.day);
      after();
    });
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
    if (!mounted) return;
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/kese/hedefler');
    }
  }

  @override
  Widget build(BuildContext context) {
    final goals = ref.watch(moneyGoalsProvider).value;
    final records = ref.watch(moneyRecordsProvider).value;
    final periods = ref.watch(periodsProvider).value;
    final today = ref.watch(todayProvider).value;
    if (goals == null || records == null || periods == null || today == null) {
      return Scaffold(appBar: AppBar());
    }
    final id = widget.goalId;
    final existing = id == null
        ? null
        : goals.where((g) => g.id == id).firstOrNull;
    if (id != null && existing == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(
          child: Text('Hedef bulunamadı.', style: MeskType.caption),
        ),
      );
    }
    final firstBuild = !_loaded;
    if (firstBuild) _load(existing);
    final yastik = existing?.isYastik ?? false;
    final balance = _balance(existing, records);
    final hasRecords =
        existing != null && records.any((r) => r.goalId == existing.id);
    final nextPayday = periods.isEmpty
        ? null
        : periods.last.expectedEnd.addDays(1);
    final need = _need(balance, today, nextPayday);
    // A dated goal without an allocation opens with the need (Y22).
    if (firstBuild) _prefill(need);
    void refill() =>
        _prefill(_need(_balance(existing, records), today, nextPayday));

    final name = _name.text.trim();
    final target = parseMoney(_target.text);
    final monthlyText = _monthly.text.trim();
    final monthly = monthlyText.isEmpty ? 0 : parseMoney(monthlyText);
    final openingText = _opening.text.trim();
    final opening = openingText.isEmpty ? 0 : parseMoney(openingText);
    final valid =
        monthly != null &&
        opening != null &&
        (yastik || (name.isNotEmpty && target != null));

    void save() {
      final m = monthly!;
      final g = existing == null
          ? MoneyGoal(
              id: newId(),
              name: name,
              icon: _icon,
              targetKurus: target,
              deadline: _deadline,
              monthlyKurus: m,
              createdDay: today,
            )
          : yastik
          ? existing.copyWith(monthlyKurus: m)
          : existing.copyWith(
              name: name,
              icon: _icon,
              targetKurus: target,
              deadline: _deadline,
              monthlyKurus: m,
            );
      _run(
        (c) => existing == null
            ? c.createGoal(g, openingKurus: opening!)
            : c.putGoal(g),
      );
    }

    Future<void> remove(MoneyGoal g) async {
      final ok = hasRecords
          ? await confirmGoalArchive(context, balance)
          : await confirmKeseRemoval(
              context,
              title: 'Hedef silinsin mi?',
              body: 'Bu hedef silinir.',
              action: 'Sil',
            );
      if (!ok || !mounted) return;
      await _run((c) => hasRecords ? c.archiveGoal(g.id) : c.deleteGoal(g.id));
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(
          existing?.name ?? 'Yeni hedef',
          style: MeskType.sectionTitle,
        ),
      ),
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
              if (yastik)
                const Text(
                  'Yastık kalıcıdır, tarihi yoktur. Ayda ne kadar '
                  'koyacağını seç; "Bu ay hedeflere" bunu önerir.',
                  style: MeskType.caption,
                )
              else ...[
                TextField(
                  key: const ValueKey('goal-name'),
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
                const SizedBox(height: 16),
                const MeskLabel('Simge'),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (final (i, icon) in goalIcons.indexed)
                      ChoiceChip(
                        key: ValueKey('goal-icon-$i'),
                        label: Text(icon, style: const TextStyle(fontSize: 18)),
                        selected: _icon == icon,
                        side: _icon == icon ? meskSelectedChipSide : null,
                        onSelected: (_) =>
                            setState(() => _icon = _icon == icon ? null : icon),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                MoneyAmountField(
                  key: const ValueKey('goal-target'),
                  controller: _target,
                  label: 'Hedef tutar',
                  onChanged: (_) => setState(refill),
                ),
                if (existing == null) ...[
                  const SizedBox(height: 12),
                  MoneyAmountField(
                    key: const ValueKey('goal-opening'),
                    controller: _opening,
                    label: 'Elde olan (isteğe bağlı)',
                    helper:
                        'Bu hedef için zaten ayırdığın para; Kalan '
                        'değişmez.',
                    onChanged: (_) => setState(refill),
                  ),
                ],
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    MeskSecondaryButton(
                      key: const ValueKey('goal-date'),
                      label: _deadline == null
                          ? 'Tarih seç (isteğe bağlı)'
                          : formatDate(_deadline!.toDateTime()),
                      icon: PixelGlyph.event,
                      onPressed: _busy ? null : () => _pickDate(today, refill),
                    ),
                    if (_deadline != null)
                      MeskTextButton(
                        'Tarihi kaldır',
                        color: MeskColors.muted,
                        onPressed: () => setState(() => _deadline = null),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 16),
              MoneyAmountField(
                key: const ValueKey('goal-monthly'),
                controller: _monthly,
                label: 'Ayda ayırdığın',
                helper: need == null
                    ? null
                    : 'Tarihe yetişmek için ayda ${formatMoney(need)} '
                          'gerekir',
                onChanged: (_) => setState(() => _monthlyEdited = true),
              ),
              const SizedBox(height: 24),
              Row(
                spacing: 8,
                children: [
                  if (existing != null && !yastik)
                    MeskTextButton(
                      hasRecords ? 'Arşivle' : 'Sil',
                      color: MeskColors.muted,
                      onPressed: _busy ? null : () => remove(existing),
                    ),
                  const Spacer(),
                  MeskPrimaryButton(
                    key: const ValueKey('goal-save'),
                    label: 'Kaydet',
                    onPressed: valid && !_busy ? save : null,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
