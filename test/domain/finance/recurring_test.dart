import 'package:flutter_test/flutter_test.dart';
import 'package:mesk/domain/day.dart';
import 'package:mesk/domain/finance/money.dart';
import 'package:mesk/domain/finance/recurring.dart';

void main() {
  final now = DateTime.utc(2026, 12, 5, 9);

  RecurringPayment def({
    int dayOfMonth = 1,
    LocalDay created = const LocalDay(2026, 11, 20),
    Set<String> deleted = const {},
    bool archived = false,
  }) => RecurringPayment(
    id: 'rid',
    name: 'Kira',
    amountKurus: 1500000,
    category: ExpenseCategory.sabit,
    dayOfMonth: dayOfMonth,
    createdDay: created,
    deletedMonths: deleted,
    archived: archived,
  );

  test('recurringRecordId is recurringId:YYYY-MM', () {
    expect(recurringRecordId('rid', 2026, 12), 'rid:2026-12');
    expect(recurringRecordId('rid', 2027, 3), 'rid:2027-03');
  });

  test('created 20 Nov with day 1, today 5 Dec → exactly one record, '
      'dated 1 Dec, id rid:2026-12', () {
    final out = dueRecurringRecords(
      [def()],
      const {},
      const LocalDay(2026, 12, 5),
      now,
    );
    expect(out, hasLength(1));
    final r = out.single;
    expect(r.id, 'rid:2026-12');
    expect(r.day, const LocalDay(2026, 12, 1));
    expect(r.kind, MoneyKind.expense);
    expect(r.amountKurus, 1500000);
    expect(r.expenseCategory, ExpenseCategory.sabit);
    expect(r.recurringId, 'rid');
    expect(r.note, 'Kira');
    expect(r.createdAt, now);
  });

  test('a definition created on its due day starts that month', () {
    final out = dueRecurringRecords(
      [def(dayOfMonth: 20)],
      const {},
      const LocalDay(2026, 11, 20),
      now,
    );
    expect(out.single.id, 'rid:2026-11');
  });

  test('nothing is due before the first due day', () {
    expect(
      dueRecurringRecords(
        [def(dayOfMonth: 10)],
        const {},
        const LocalDay(2026, 12, 9),
        now,
      ),
      isEmpty,
    );
  });

  test('today 5 Feb → records for Dec, Jan and Feb (the backfill)', () {
    final out = dueRecurringRecords(
      [def()],
      const {},
      const LocalDay(2027, 2, 5),
      now,
    );
    expect(out.map((r) => r.id), ['rid:2026-12', 'rid:2027-01', 'rid:2027-02']);
    expect(out.map((r) => r.day), const [
      LocalDay(2026, 12, 1),
      LocalDay(2027, 1, 1),
      LocalDay(2027, 2, 1),
    ]);
  });

  test('run again with those ids existing → no records', () {
    const today = LocalDay(2027, 2, 5);
    final first = dueRecurringRecords([def()], const {}, today, now);
    final again = dueRecurringRecords(
      [def()],
      first.map((r) => r.id).toSet(),
      today,
      now,
    );
    expect(again, isEmpty);
  });

  test('a month in deletedMonths → skipped', () {
    final out = dueRecurringRecords(
      [
        def(deleted: {'2027-01'}),
      ],
      const {},
      const LocalDay(2027, 2, 5),
      now,
    );
    expect(out.map((r) => r.id), ['rid:2026-12', 'rid:2027-02']);
  });

  test('day 31 in February → dated 28 Feb', () {
    final out = dueRecurringRecords(
      [def(dayOfMonth: 31, created: const LocalDay(2027, 2, 1))],
      const {},
      const LocalDay(2027, 3, 1),
      now,
    );
    expect(out.single.id, 'rid:2027-02');
    expect(out.single.day, const LocalDay(2027, 2, 28));
  });

  test('an archived definition → none', () {
    expect(
      dueRecurringRecords(
        [def(archived: true)],
        const {},
        const LocalDay(2027, 2, 5),
        now,
      ),
      isEmpty,
    );
  });
}
