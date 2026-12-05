import '../day.dart';
import 'money.dart';
import 'periods.dart';

String _monthKey(int year, int month) =>
    '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}';

/// The id of [recurringId]'s record for one month: `recurringId:YYYY-MM`,
/// so each month's record is created at most once.
String recurringRecordId(String recurringId, int year, int month) =>
    '$recurringId:${_monthKey(year, month)}';

/// The records [defs] owe up to [today] that do not exist yet.
///
/// Each is dated on its due day, clamped to the month's last day. A
/// definition starts with its first due day on or after its creation day,
/// so a payment already entered by hand is not doubled. Missed months are
/// backfilled; months in `deletedMonths`, ids in [existingRecordIds] and
/// archived definitions are skipped. Oldest first per definition.
List<MoneyRecord> dueRecurringRecords(
  List<RecurringPayment> defs,
  Set<String> existingRecordIds,
  LocalDay today,
  DateTime nowUtc,
) {
  final out = <MoneyRecord>[];
  for (final d in defs) {
    if (d.archived) continue;
    final created = d.createdDay;
    var year = created.year;
    var month = created.month;
    if (clampedDay(year, month, d.dayOfMonth).compareTo(created) < 0) {
      month++;
    }
    while (true) {
      final due = clampedDay(year, month, d.dayOfMonth);
      if (due.compareTo(today) > 0) break;
      final id = recurringRecordId(d.id, due.year, due.month);
      if (!existingRecordIds.contains(id) &&
          !d.deletedMonths.contains(_monthKey(due.year, due.month))) {
        out.add(
          MoneyRecord(
            id: id,
            kind: MoneyKind.expense,
            amountKurus: d.amountKurus,
            day: due,
            note: d.name,
            expenseCategory: d.category,
            recurringId: d.id,
            createdAt: nowUtc,
          ),
        );
      }
      year = due.year;
      month = due.month + 1;
    }
  }
  return out;
}
