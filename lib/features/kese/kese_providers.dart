import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../domain/day.dart';
import '../../domain/finance/karne.dart';
import '../../domain/finance/money.dart';
import '../../domain/finance/periods.dart';
import '../../domain/finance/terazi.dart';

/// The shareable "Muradına erdin" card of a goal.
String muratRoute(String goalId) => '/kese/murat/$goalId';

/// The first error among [inputs], else loading until all have a value,
/// else [compute]'s result.
AsyncValue<T> _derive<T>(
  List<AsyncValue<Object?>> inputs,
  T Function() compute,
) {
  for (final i in inputs) {
    if (i case AsyncError(:final error, :final stackTrace)) {
      return AsyncError(error, stackTrace);
    }
  }
  if (inputs.any((i) => !i.hasValue)) return const AsyncLoading();
  try {
    return AsyncData(compute());
  } on Object catch (e, st) {
    return AsyncError(e, st);
  }
}

/// The salary periods, oldest first; the last one is open. Empty before the
/// Kese setup. Today is [todayProvider]: the clock and `dayStartHour`.
final periodsProvider = Provider<AsyncValue<List<Period>>>((ref) {
  final records = ref.watch(moneyRecordsProvider);
  final settings = ref.watch(keseSettingsProvider);
  final today = ref.watch(todayProvider);
  return _derive([records, settings, today], () {
    final s = settings.requireValue;
    return s == null
        ? const <Period>[]
        : derivePeriods(records.requireValue, s, today.requireValue);
  });
});

/// The clock's instant, re-read every minute, so a Terazi wait that ends
/// while the app is open brings its card.
final _nowProvider = StreamProvider<DateTime>((ref) async* {
  final clock = ref.watch(clockProvider);
  yield clock.nowUtc();
  yield* Stream.periodic(const Duration(minutes: 1), (_) => clock.nowUtc());
});

/// The one finance card Bugün shows.
sealed class KeseTodayCard {
  const KeseTodayCard();
}

/// "Maaş yattı mı?" for the salary expected on [expectedPayday].
class SalaryCard extends KeseTodayCard {
  const SalaryCard(this.expectedPayday);

  final LocalDay expectedPayday;
}

/// "{Ay} karnen hazır" for a closed [period].
class KarneCard extends KeseTodayCard {
  const KarneCard(this.period);

  final Period period;
}

/// "{ad} hâlâ istiyor musun?" for a Terazi [item] whose wait has ended.
class WaitingCard extends KeseTodayCard {
  const WaitingCard(this.item);

  final TeraziItem item;
}

/// "… fayda verdi mi?" for a purchase [record].
class RegretCard extends KeseTodayCard {
  const RegretCard(this.record);

  final MoneyRecord record;
}

/// A Maaş record dated on or after this many days before the expected
/// payday answers the salary card.
const int salaryAnsweredDays = 10;

/// Bugün's finance card, or null (none due, setup not done, or still
/// loading). Priority: salary > karne > waiting > regret.
final keseTodayCardProvider = Provider<KeseTodayCard?>((ref) {
  final settings = ref.watch(keseSettingsProvider).value;
  final periods = ref.watch(periodsProvider).value;
  final records = ref.watch(moneyRecordsProvider).value;
  final meta = ref.watch(keseMetaProvider).value;
  final items = ref.watch(teraziItemsProvider).value;
  final today = ref.watch(todayProvider).value;
  final now = ref.watch(_nowProvider).value;
  if (settings == null ||
      periods == null ||
      periods.isEmpty ||
      records == null ||
      meta == null ||
      items == null ||
      today == null ||
      now == null) {
    return null;
  }

  final open = periods.last;
  if (salaryCardDue(open, settings, today)) {
    // The open period's expectedEnd is the day before the expected payday.
    final expected = open.expectedEnd.addDays(1);
    final snoozedUntil = meta.salarySnoozedUntil;
    final snoozed = snoozedUntil != null && today.compareTo(snoozedUntil) < 0;
    // A Maaş that has not started a period yet (dated ahead) still answers.
    final answeredFrom = expected.addDays(-salaryAnsweredDays);
    final answered = records.any(
      (r) =>
          r.kind == MoneyKind.income &&
          r.incomeCategory == IncomeCategory.maas &&
          r.day.compareTo(answeredFrom) >= 0,
    );
    if (!snoozed && !answered) return SalaryCard(expected);
  }

  if (karneDue(periods, meta) case final period?) return KarneCard(period);
  if (nextWaitingDue(items, now) case final item?) return WaitingCard(item);
  if (nextRegretDue(records, settings, today) case final record?) {
    return RegretCard(record);
  }
  return null;
});
