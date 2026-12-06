import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../domain/day.dart';
import '../../domain/finance/goals_money.dart';
import '../../domain/finance/karne.dart';
import '../../domain/finance/money.dart';
import '../../domain/format.dart';
import '../../ui/theme.dart';
import '../../ui/widgets/mesk_card.dart';
import '../../ui/widgets/progress_bar.dart';
import '../certificates/certificate_view.dart';
import 'kese_controller.dart';
import 'kese_providers.dart';
import 'kese_screen.dart';

/// "Kasım": the Turkish name of [day]'s month.
String monthName(LocalDay day) =>
    DateFormat('MMMM', 'tr').format(day.toDateTime());

/// "%19,8": Biriken as a share of Gelen with one decimal, null without
/// Gelen. Rounded so the figure never contradicts the seal: down (toward
/// −∞), except that a month that saved more than 1 % shows at least
/// "%1,1".
String? formatBirikenPercent(int birikenKurus, int gelenKurus) {
  if (gelenKurus <= 0) return null;
  final scaled = birikenKurus * 1000;
  // Floor division in integers (Dart's % is non-negative here).
  var tenths = (scaled - scaled % gelenKurus) ~/ gelenKurus;
  if (birikenKurus * 100 > gelenKurus && tenths <= 10) tenths = 11;
  final sign = tenths < 0 ? '−' : '';
  final abs = tenths.abs();
  return '%$sign${abs ~/ 10},${abs % 10}';
}

/// The karne of the closed period starting on [start] (ISO), with the Seri
/// as of its close; null when there is no such closed period, or when it is
/// the setup period (see [hasKarne]).
final karneProvider =
    Provider.family<AsyncValue<({Karne karne, int seri})?>, String>((
      ref,
      start,
    ) {
      final periods = ref.watch(periodsProvider);
      final records = ref.watch(moneyRecordsProvider);
      final items = ref.watch(teraziItemsProvider);
      final goals = ref.watch(moneyGoalsProvider);
      final settings = ref.watch(keseSettingsProvider);
      for (final a in [periods, records, items, goals, settings]) {
        if (a case AsyncError(:final error, :final stackTrace)) {
          return AsyncError(error, stackTrace);
        }
      }
      final ps = periods.value;
      final rs = records.value;
      final its = items.value;
      final gs = goals.value;
      if (ps == null || rs == null || its == null || gs == null) {
        return const AsyncLoading();
      }
      final s = settings.value;
      final index = ps.indexWhere((p) => !p.isOpen && p.start.toIso() == start);
      if (s == null || index < 0 || !hasKarne(ps[index])) {
        return const AsyncData(null);
      }
      final upToClose = ps.sublist(0, index + 1);
      final yastik = gs.firstWhereOrNull((g) => g.isYastik);
      return AsyncData((
        karne: karneFor(
          ps[index],
          allRecords: rs,
          items: its,
          yastikGoalId: yastik?.id ?? '',
          essentialsKurus: averageEssentialsKurus(upToClose, s),
        ),
        seri: seri(upToClose),
      ));
    });

/// Ay Karnesi: the seal, İsabet, Biriken, Yastık and Kurtarılan of a closed
/// period. Opening it marks the karne seen.
class KarneScreen extends ConsumerStatefulWidget {
  const KarneScreen({super.key, required this.start});

  /// The period's first day, ISO.
  final String start;

  @override
  ConsumerState<KarneScreen> createState() => _KarneScreenState();
}

class _KarneScreenState extends ConsumerState<KarneScreen> {
  bool _marked = false;

  void _markSeen(LocalDay start) {
    if (_marked) return;
    _marked = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(keseControllerProvider).markKarneSeen(start).ignore();
    });
  }

  @override
  Widget build(BuildContext context) {
    final value = ref.watch(karneProvider(widget.start));
    final data = value.value;
    if (data != null && !value.hasError) _markSeen(data.karne.period.start);
    final Widget body;
    if (value.hasError) {
      // A calm line, as on Kese, rather than "no karne".
      body = Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        child: Text(
          'Karne şu an açılamadı.',
          style: MeskType.body14.copyWith(fontWeight: FontWeight.w400),
        ),
      );
    } else if (data != null) {
      body = _KarneBody(data.karne, seri: data.seri);
    } else if (value.isLoading) {
      body = const SizedBox.shrink();
    } else {
      body = const Padding(
        padding: EdgeInsets.fromLTRB(20, 8, 20, 32),
        child: MeskCard(
          child: Text('Bu dönemin karnesi yok.', style: MeskType.caption),
        ),
      );
    }
    return Scaffold(appBar: AppBar(), body: body);
  }
}

class _KarneBody extends StatelessWidget {
  const _KarneBody(this.karne, {required this.seri});

  final Karne karne;
  final int seri;

  @override
  Widget build(BuildContext context) {
    final k = karne;
    final p = k.period;
    final percent = formatBirikenPercent(k.birikenKurus, p.gelenKurus);
    final isabet = k.isabetPercent;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              trUpper('${monthName(p.start)} karnesi'),
              textAlign: TextAlign.center,
              style: MeskType.screenTitle,
            ),
            const SizedBox(height: 4),
            Text(
              formatPeriodRange(p),
              textAlign: TextAlign.center,
              style: MeskType.caption,
            ),
            const SizedBox(height: 20),
            Center(
              child: CertificateSeal(
                letter: k.seal.label.characters.first,
                size: 72,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              k.seal.label,
              textAlign: TextAlign.center,
              style: MeskType.titleItalic.copyWith(
                fontSize: 22,
                color: MeskColors.accent,
              ),
            ),
            if (k.seal == KarneSeal.zor) ...[
              const SizedBox(height: 6),
              const Text(
                'Olur; yastık bunun için var.',
                textAlign: TextAlign.center,
                style: MeskType.body15,
              ),
            ],
            if (seri >= 1) ...[
              const SizedBox(height: 6),
              Text(
                '$seri aydır biriktiriyorsun',
                textAlign: TextAlign.center,
                style: MeskType.body14.copyWith(color: MeskColors.muted),
              ),
            ],
            const SizedBox(height: 24),
            MeskCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  _Row(
                    label: 'İsabet',
                    value: isabet == null ? '—' : '%$isabet',
                    valueKey: 'karne-isabet',
                    detail: 'Aldıkların fayda verdi mi?',
                  ),
                  _Row(
                    label: 'Biriken',
                    value: formatMoney(k.birikenKurus),
                    valueKey: 'karne-biriken',
                    valueColor: k.birikenKurus > 0
                        ? MeskColors.accent
                        : MeskColors.text,
                    trailing: percent == null
                        ? null
                        : Text(
                            percent,
                            key: const ValueKey('karne-biriken-percent'),
                            style: MeskType.caption,
                          ),
                    detail:
                        'hedeflere ${formatMoney(k.hedeflereKurus)} · '
                        'artan ${formatMoney(k.artanKurus)}',
                    detailKey: 'karne-split',
                  ),
                  _Row(
                    label: 'Yastık',
                    value:
                        '${formatMonths(k.yastikMonths)} ay · '
                        '${k.mertebe.label}',
                    valueKey: 'karne-yastik',
                    below: MeskProgressBar(
                      value: _toNextMertebe(k.yastikMonths, k.mertebe),
                      color: MeskColors.accent,
                    ),
                  ),
                  _Row(
                    label: 'Kurtarılan',
                    value: formatMoney(k.kurtarilanKurus),
                    valueKey: 'karne-kurtarilan',
                    detail: 'Vazgeçtiklerin',
                    last: true,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The way from [mertebe] to the next one; full at Hazine.
  static double _toNextMertebe(double months, YastikMertebe mertebe) {
    final next = YastikMertebe.values.elementAtOrNull(mertebe.index + 1);
    if (next == null) return 1;
    return (months - mertebe.minMonths) / (next.minMonths - mertebe.minMonths);
  }
}

/// A karne line: its label, value, an optional figure beside the value, a
/// caption and a widget below.
class _Row extends StatelessWidget {
  const _Row({
    required this.label,
    required this.value,
    required this.valueKey,
    this.valueColor = MeskColors.text,
    this.trailing,
    this.detail,
    this.detailKey,
    this.below,
    this.last = false,
  });

  final String label;
  final String value;
  final String valueKey;
  final Color valueColor;
  final Widget? trailing;
  final String? detail;
  final String? detailKey;
  final Widget? below;
  final bool last;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: last
        ? const BoxDecoration()
        : const BoxDecoration(
            border: Border(bottom: BorderSide(color: MeskColors.divider)),
          ),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 6,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            spacing: 12,
            children: [
              MeskLabel(label),
              Expanded(
                child: Wrap(
                  alignment: WrapAlignment.end,
                  crossAxisAlignment: WrapCrossAlignment.end,
                  spacing: 8,
                  children: [
                    Text(
                      value,
                      key: ValueKey(valueKey),
                      style: MeskType.levelNumber.copyWith(color: valueColor),
                    ),
                    ?trailing,
                  ],
                ),
              ),
            ],
          ),
          if (detail case final d?)
            Text(
              d,
              key: switch (detailKey) {
                final k? => ValueKey(k),
                null => null,
              },
              style: MeskType.caption,
            ),
          ?below,
        ],
      ),
    ),
  );
}
