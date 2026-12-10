import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../domain/day.dart';
import '../../domain/finance/goals_money.dart';
import '../../domain/finance/money.dart';
import '../../domain/format.dart';
import '../../ui/theme.dart';
import '../../ui/widgets/buttons.dart';
import '../../ui/widgets/mesk_card.dart';
import '../../ui/widgets/progress_bar.dart';
import 'kese_controller.dart';
import 'kese_providers.dart';
import 'money_entry_sheet.dart';
import '../../ui/pixel/pixel_glyphs.dart';
import '../../ui/pixel/pixel_icon.dart';

/// The fixed icons a goal can carry.
const List<String> goalIcons = ['💻', '🏠', '🚗', '✈️', '🎓', '💍', '📱', '🎁'];

/// The editor of goal [id].
String goalEditRoute(String id) => '/kese/hedef/$id';

/// "Sandık'a": the mertebe with its dative suffix.
String _mertebeDative(YastikMertebe m) => switch (m) {
  YastikMertebe.bos => "Boş kese'ye",
  YastikMertebe.kese => "Kese'ye",
  YastikMertebe.sandik => "Sandık'a",
  YastikMertebe.hazine => "Hazine'ye",
};

/// "%45" of the target; 100 only once reached.
int _percent(int balance, int target) {
  if (target <= 0) return 100;
  final p = (balance * 100 / target).round();
  return balance < target ? p.clamp(0, 99) : p;
}

/// Asks before a goal holding money is archived, naming the balance (Y21).
/// True straight away when it holds none.
Future<bool> confirmGoalArchive(BuildContext context, int balanceKurus) =>
    balanceKurus <= 0
    ? Future.value(true)
    : confirmKeseRemoval(
        context,
        title: 'Hedef arşivlensin mi?',
        body:
            'Hedefte ${formatMoney(balanceKurus)} var.\n'
            "Hedefler'in altındaki Arşiv'den geri çıkarabilirsin.",
        action: 'Arşivle',
      );

/// Runs a goal write from a card; says so calmly when it fails.
Future<void> _runGoalWrite(
  BuildContext context,
  Future<void> Function() write,
) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await write();
  } on Object {
    messenger.showSnackBar(
      const SnackBar(content: Text('Kaydedilemedi, tekrar dene.')),
    );
  }
}

/// Hedefler: Yastık first, then the active goals, then the reached ones,
/// then the collapsed Arşiv.
class MoneyGoalsScreen extends ConsumerWidget {
  const MoneyGoalsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goals = ref.watch(moneyGoalsProvider).value;
    final records = ref.watch(moneyRecordsProvider).value;
    final settings = ref.watch(keseSettingsProvider).value;
    final periods = ref.watch(periodsProvider).value;
    final today = ref.watch(todayProvider).value;
    final appBar = AppBar(
      title: const Text('Hedefler', style: MeskType.sectionTitle),
    );
    if (goals == null ||
        records == null ||
        settings == null ||
        periods == null ||
        periods.isEmpty ||
        today == null) {
      return Scaffold(appBar: appBar);
    }
    // The open period's expected payday starts the months a dated goal has.
    final nextPayday = periods.last.expectedEnd.addDays(1);
    final yastik = goals.firstWhereOrNull((g) => g.isYastik && !g.archived);
    final active = <MoneyGoal>[];
    final reached = <MoneyGoal>[];
    final archived = <MoneyGoal>[];
    for (final g in goals) {
      if (g.isYastik) continue;
      if (g.archived) {
        archived.add(g);
      } else {
        (isReachedGoal(g, records) ? reached : active).add(g);
      }
    }
    int byAge(MoneyGoal a, MoneyGoal b) {
      final c = a.createdDay.compareTo(b.createdDay);
      return c != 0 ? c : trCompare(a.name, b.name);
    }

    active.sort(byAge);
    reached.sort(byAge);
    archived.sort(byAge);
    Widget card(MoneyGoal g) => _GoalCard(
      key: ValueKey('goal-card-${g.id}'),
      goal: g,
      reached: reached.contains(g),
      balanceKurus: goalBalanceKurus(g.id, records),
      today: today,
      nextPayday: nextPayday,
      salaryKurus: settings.netSalaryKurus,
    );
    return Scaffold(
      appBar: appBar,
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 16,
            children: [
              if (yastik != null)
                _YastikCard(
                  key: ValueKey('goal-card-${yastik.id}'),
                  goal: yastik,
                  balanceKurus: goalBalanceKurus(yastik.id, records),
                  essentialsKurus: averageEssentialsKurus(periods, settings),
                ),
              if (active.isEmpty && reached.isEmpty)
                const Text(
                  'Bilgisayar, tatil, bir hayal: bir hedef koy, ayda ne '
                  'kadar ayıracağını seç.',
                  style: MeskType.caption,
                ),
              ...active.map(card),
              if (reached.isNotEmpty) ...[
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: MeskLabel('Erişilenler'),
                ),
                ...reached.map(card),
              ],
              if (archived.isNotEmpty)
                _ArchiveSection(archived: archived, records: records),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: MeskPrimaryButton(
                  key: const ValueKey('goals-add'),
                  label: 'Yeni hedef',
                  icon: PixelGlyph.add,
                  onPressed: () => context.push('/kese/hedef/yeni'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The goal's icon, or a plain flag when it has none.
class _GoalGlyph extends StatelessWidget {
  const _GoalGlyph(this.goal);

  final MoneyGoal goal;

  @override
  Widget build(BuildContext context) {
    final icon = goal.icon;
    return SizedBox.square(
      dimension: 28,
      child: Center(
        child: icon != null
            ? Text(icon, style: const TextStyle(fontSize: 20))
            : PixelIcon(
                goal.isYastik
                    ? PixelGlyph.bedOutlined
                    : PixelGlyph.flagOutlined,
                size: 22,
                color: MeskColors.accent,
              ),
      ),
    );
  }
}

/// The card heading: icon, name and an optional trailing text.
class _Heading extends StatelessWidget {
  const _Heading(this.goal, {this.trailing});

  final MoneyGoal goal;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Row(
    spacing: 10,
    children: [
      _GoalGlyph(goal),
      Expanded(child: Text(goal.name, style: MeskType.sectionTitle)),
      ?trailing,
    ],
  );
}

/// Kenara koy · Hedeften çek · Hedeften öde: the card's footer, three
/// equal 44 px cells (a label wraps rather than pushing a row down).
class _MoneyActions extends StatelessWidget {
  const _MoneyActions(this.goal, this.balanceKurus);

  final MoneyGoal goal;
  final int balanceKurus;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      border: Border(top: BorderSide(color: MeskColors.divider)),
    ),
    child: Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        children: [
          for (final m in _Move.values)
            Expanded(
              child: Semantics(
                button: true,
                child: InkWell(
                  key: ValueKey('goal-${m.name}-${goal.id}'),
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => _showMoveSheet(context, m, goal, balanceKurus),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 44),
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 6,
                        ),
                        child: Text(
                          m.label,
                          textAlign: TextAlign.center,
                          style: MeskPrimaryButton.textStyle.copyWith(
                            color: MeskColors.accent,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

/// Yastık: months of essentials, the mertebe and the way to the next one.
class _YastikCard extends StatelessWidget {
  const _YastikCard({
    super.key,
    required this.goal,
    required this.balanceKurus,
    required this.essentialsKurus,
  });

  final MoneyGoal goal;
  final int balanceKurus;
  final int essentialsKurus;

  @override
  Widget build(BuildContext context) {
    final months = yastikMonths(balanceKurus, essentialsKurus);
    final mertebe = yastikMertebe(months);
    final next = nextMertebe(balanceKurus, essentialsKurus);
    final from = mertebe.minMonths * essentialsKurus;
    final progress = next == null
        ? 1.0
        : (balanceKurus - from) /
              (next.next.minMonths * essentialsKurus - from);
    return MeskCard(
      onTap: () => context.push(goalEditRoute(goal.id)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          _Heading(goal),
          Text(
            '${formatMonths(months)} ay · ${mertebe.label}',
            style: MeskType.titleItalic.copyWith(color: MeskColors.accent),
          ),
          Text(
            '${formatMoney(balanceKurus)} kenarda',
            key: ValueKey('goal-balance-${goal.id}'),
            style: MeskType.body15,
          ),
          MeskProgressBar(value: progress, color: MeskColors.accent),
          Text(
            next == null
                ? 'En yüksek mertebe: Hazine'
                : '${_mertebeDative(next.next)} '
                      '${formatMoney(next.leftKurus)} kaldı',
            style: MeskType.caption,
          ),
          if (goal.monthlyKurus > 0)
            Text(
              'Ayda ${formatMoney(goal.monthlyKurus)} ayırıyorsun',
              style: MeskType.caption,
            ),
          _MoneyActions(goal, balanceKurus),
        ],
      ),
    );
  }
}

/// A goal: balance / target and %, the monthly line (or the slider of an
/// undated goal) and the money actions; a reached goal adds its card and
/// "Arşivle".
class _GoalCard extends ConsumerStatefulWidget {
  const _GoalCard({
    super.key,
    required this.goal,
    required this.reached,
    required this.balanceKurus,
    required this.today,
    required this.nextPayday,
    required this.salaryKurus,
  });

  final MoneyGoal goal;

  /// Reached once, so it stays reached until archived (Y19).
  final bool reached;
  final int balanceKurus;
  final LocalDay today;
  final LocalDay nextPayday;
  final int salaryKurus;

  @override
  ConsumerState<_GoalCard> createState() => _GoalCardState();
}

class _GoalCardState extends ConsumerState<_GoalCard> {
  /// The slider step: 100 ₺.
  static const int _step = 10000;

  late int _monthly = widget.goal.monthlyKurus;
  bool _dragging = false;

  @override
  void didUpdateWidget(_GoalCard old) {
    super.didUpdateWidget(old);
    if (!_dragging) _monthly = widget.goal.monthlyKurus;
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.goal;
    final target = g.targetKurus ?? 0;
    final balance = widget.balanceKurus;
    final reached = widget.reached;
    final deadline = g.deadline;
    return MeskCard(
      onTap: () => context.push(goalEditRoute(g.id)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          _Heading(
            g,
            trailing: reached
                ? Text(
                    'Muradına erdin',
                    style: MeskType.titleItalic.copyWith(
                      color: MeskColors.accent,
                    ),
                  )
                : null,
          ),
          Text(
            '${formatMoney(balance)} / ${formatMoney(target)} · '
            '%${_percent(balance, target)}',
            key: ValueKey('goal-balance-${g.id}'),
            style: MeskType.body15,
          ),
          MeskProgressBar(
            value: target <= 0 ? 1 : balance / target,
            color: MeskColors.accent,
          ),
          if (!reached && deadline != null) ..._dated(g, balance, deadline),
          if (!reached && deadline == null)
            ..._undated((target - balance).clamp(0, target)),
          if (reached)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                MeskTextButton(
                  'Muradına erdin kartı',
                  key: ValueKey('goal-murat-${g.id}'),
                  onPressed: () => context.push(muratRoute(g.id)),
                ),
                MeskTextButton(
                  'Arşivle',
                  key: ValueKey('goal-archive-${g.id}'),
                  color: MeskColors.muted,
                  onPressed: () async {
                    final controller = ref.read(keseControllerProvider);
                    if (!await confirmGoalArchive(context, balance)) return;
                    if (!context.mounted) return;
                    await _runGoalWrite(
                      context,
                      () => controller.archiveGoal(g.id),
                    );
                  },
                ),
              ],
            ),
          _MoneyActions(g, balance),
        ],
      ),
    );
  }

  List<Widget> _dated(MoneyGoal g, int balance, LocalDay deadline) {
    final dateLine = Text(
      'Hedef tarihi: ${formatDate(deadline.toDateTime())}',
      style: MeskType.caption,
    );
    final style = MeskType.body14.copyWith(fontWeight: FontWeight.w400);
    // Past the date there is no month left to split by (Y22).
    if (deadline.compareTo(widget.today) < 0) {
      return [dateLine, Text('Tarih geçti', style: style)];
    }
    final need =
        monthlyNeedKurus(g, balance, widget.today, widget.nextPayday) ?? 0;
    final allocated = g.monthlyKurus;
    return [
      dateLine,
      Text(
        allocated == 0 || allocated == need
            ? 'Ayda ${formatMoney(need)} gerekir'
            : 'Ayda ${formatMoney(allocated)} ayırıyorsun · tarihe '
                  'yetişmek için ${formatMoney(need)} gerekir',
        style: style,
      ),
    ];
  }

  List<Widget> _undated(int remaining) {
    // Up to what is left (at most a salary), never below what is set.
    final cap = remaining < widget.salaryKurus ? remaining : widget.salaryKurus;
    var max = cap > widget.goal.monthlyKurus ? cap : widget.goal.monthlyKurus;
    max = (max + _step - 1) ~/ _step * _step;
    if (max < _step) max = _step;
    final value = _monthly.clamp(0, max);
    final date = projectedGoalDate(remaining, value, widget.today);
    final String line;
    if (value <= 0) {
      line = 'Ayda ne kadar ayıracağını seç';
    } else if (date == null) {
      line = 'Ayda ${formatMoney(value)} ile 100 yıldan uzun sürer';
    } else {
      line =
          'Ayda ${formatMoney(value)} ile → '
          '${formatMonthYear(date.toDateTime())}';
    }
    return [
      Text(line, style: MeskType.body14.copyWith(fontWeight: FontWeight.w400)),
      Slider(
        key: ValueKey('goal-slider-${widget.goal.id}'),
        value: value.toDouble(),
        max: max.toDouble(),
        divisions: max ~/ _step,
        label: formatMoney(value),
        activeColor: MeskColors.accent,
        inactiveColor: MeskColors.track,
        onChangeStart: (_) => _dragging = true,
        onChanged: (v) => setState(() => _monthly = v.round()),
        onChangeEnd: (v) {
          _dragging = false;
          final kurus = v.round();
          if (kurus == widget.goal.monthlyKurus) return;
          final controller = ref.read(keseControllerProvider);
          _runGoalWrite(
            context,
            () => controller.putGoal(widget.goal.copyWith(monthlyKurus: kurus)),
          );
        },
      ),
    ];
  }
}

/// Arşiv, collapsed: archived goals with their balance, read-only, each
/// with "Arşivden çıkar" (Y21).
class _ArchiveSection extends ConsumerStatefulWidget {
  const _ArchiveSection({required this.archived, required this.records});

  final List<MoneyGoal> archived;
  final List<MoneyRecord> records;

  @override
  ConsumerState<_ArchiveSection> createState() => _ArchiveSectionState();
}

class _ArchiveSectionState extends ConsumerState<_ArchiveSection> {
  bool _open = false;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 8,
    children: [
      Semantics(
        button: true,
        expanded: _open,
        child: InkWell(
          key: const ValueKey('goals-archive-toggle'),
          borderRadius: BorderRadius.circular(10),
          onTap: () => setState(() => _open = !_open),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Row(
              spacing: 8,
              children: [
                Expanded(child: MeskLabel('Arşiv (${widget.archived.length})')),
                PixelIcon(
                  _open ? PixelGlyph.expandLess : PixelGlyph.expandMore,
                  color: MeskColors.muted,
                ),
              ],
            ),
          ),
        ),
      ),
      if (_open)
        MeskCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (final (i, g) in widget.archived.indexed)
                DecoratedBox(
                  decoration: i == widget.archived.length - 1
                      ? const BoxDecoration()
                      : const BoxDecoration(
                          border: Border(
                            bottom: BorderSide(color: MeskColors.divider),
                          ),
                        ),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
                    child: Row(
                      spacing: 10,
                      children: [
                        _GoalGlyph(g),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            spacing: 2,
                            children: [
                              Text(g.name, style: MeskType.body15),
                              Text(
                                formatMoney(
                                  goalBalanceKurus(g.id, widget.records),
                                ),
                                style: MeskType.caption,
                              ),
                            ],
                          ),
                        ),
                        MeskTextButton(
                          'Arşivden çıkar',
                          key: ValueKey('goal-unarchive-${g.id}'),
                          onPressed: () {
                            final controller = ref.read(keseControllerProvider);
                            _runGoalWrite(
                              context,
                              () => controller.putGoal(
                                g.copyWith(archived: false),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
    ],
  );
}

enum _Move {
  put('Kenara koy'),
  withdraw('Hedeften çek'),
  pay('Hedeften öde');

  const _Move(this.label);
  final String label;
}

Future<void> _showMoveSheet(
  BuildContext context,
  _Move move,
  MoneyGoal goal,
  int balanceKurus,
) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: MeskColors.surface,
  builder: (_) =>
      _MoveSheet(move: move, goal: goal, balanceKurus: balanceKurus),
);

/// An amount to put into, take out of or pay from a goal. Taking or paying
/// is limited to the balance; paying also asks the category and a note.
class _MoveSheet extends ConsumerStatefulWidget {
  const _MoveSheet({
    required this.move,
    required this.goal,
    required this.balanceKurus,
  });

  final _Move move;
  final MoneyGoal goal;
  final int balanceKurus;

  @override
  ConsumerState<_MoveSheet> createState() => _MoveSheetState();
}

class _MoveSheetState extends ConsumerState<_MoveSheet> {
  late final _amount = TextEditingController(
    text: widget.move == _Move.put && widget.goal.monthlyKurus > 0
        ? moneyInputText(widget.goal.monthlyKurus)
        : null,
  );
  final _note = TextEditingController();
  ExpenseCategory _category = ExpenseCategory.ihtiyac;
  bool _busy = false;

  /// The controller refused: the balance changed since the sheet opened.
  bool _refused = false;

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save(int kurus) async {
    if (_busy) return;
    setState(() => _busy = true);
    final c = ref.read(keseControllerProvider);
    final g = widget.goal;
    final note = _note.text.trim();
    try {
      await switch (widget.move) {
        _Move.put => c.allocate({g.id: kurus}),
        _Move.withdraw => c.withdraw(g.id, kurus),
        _Move.pay => c.payFromGoal(
          g.id,
          kurus,
          _category,
          note.isEmpty ? g.name : note,
        ),
      };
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

  @override
  Widget build(BuildContext context) {
    final kurus = parseMoney(_amount.text);
    final limited = widget.move != _Move.put;
    final tooMuch = limited && kurus != null && kurus > widget.balanceKurus;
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
            child: Text(
              '${widget.move.label} · ${widget.goal.name}',
              style: MeskType.sectionTitle,
            ),
          ),
          const SizedBox(height: 16),
          MoneyAmountField(
            key: const ValueKey('goal-amount'),
            controller: _amount,
            label: 'Tutar',
            autofocus: true,
            onChanged: (_) => setState(() => _refused = false),
          ),
          if (_refused)
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text(goalShortMessage, style: MeskType.caption),
            ),
          if (tooMuch)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'Hedefte ${formatMoney(widget.balanceKurus)} var.',
                style: MeskType.caption,
              ),
            ),
          if (widget.move == _Move.pay) ...[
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
              key: const ValueKey('goal-note'),
              controller: _note,
              maxLength: 60,
              textCapitalization: TextCapitalization.sentences,
              style: MeskType.body15,
              decoration: const InputDecoration(
                labelText: 'Not (isteğe bağlı)',
                counterText: '',
              ),
            ),
          ],
          const SizedBox(height: 16),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: MeskPrimaryButton(
              key: const ValueKey('goal-amount-save'),
              label: 'Kaydet',
              onPressed: kurus == null || tooMuch || _busy
                  ? null
                  : () => _save(kurus),
            ),
          ),
        ],
      ),
    );
  }
}
