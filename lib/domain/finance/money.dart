import 'package:collection/collection.dart';

import '../day.dart';

/// Sentinel so `copyWith` can distinguish "keep" from "set to null".
const Object _keep = Object();

T? _pick<T>(Object? v, T? current) => identical(v, _keep) ? current : v as T?;

String _iso(DateTime d) => d.toUtc().toIso8601String();
String? _isoN(DateTime? d) => d == null ? null : _iso(d);
DateTime _dt(Object? v) => DateTime.parse(v! as String).toUtc();
DateTime? _dtN(Object? v) => v == null ? null : _dt(v);
LocalDay? _dayN(Object? v) => v == null ? null : LocalDay.parse(v as String);
T _enum<T extends Enum>(List<T> values, Object? name) =>
    values.byName(name! as String);
T? _enumN<T extends Enum>(List<T> values, Object? name) =>
    name == null ? null : values.byName(name as String);
Set<String> _strings(Object? v) =>
    v == null ? <String>{} : (v as List<Object?>).cast<String>().toSet();
List<String> _sorted(Set<String> s) => s.toList()..sort();

const _stringSet = SetEquality<String>();

/// Largest accepted amount: 100.000.000 ₺ in kuruş.
const int maxMoneyKurus = 10000000000;

/// Formats [kurus] as Turkish lira: `45.000 ₺`, `12,50 ₺`, `−1.200 ₺`.
/// Kuruş digits are shown only when non-zero.
String formatMoney(int kurus) {
  final abs = kurus.abs();
  final lira = (abs ~/ 100).toString();
  final cents = abs % 100;
  final grouped = StringBuffer();
  for (var i = 0; i < lira.length; i++) {
    if (i > 0 && (lira.length - i) % 3 == 0) grouped.write('.');
    grouped.write(lira[i]);
  }
  final frac = cents == 0 ? '' : ',${cents.toString().padLeft(2, '0')}';
  return '${kurus < 0 ? '−' : ''}$grouped$frac ₺';
}

/// Parses Turkish-style amount input into kuruş. `.` is accepted only as a
/// thousands separator (groups of three) and `,` starts one or two decimals. Returns null when invalid, `<= 0` or above
/// [maxMoneyKurus].
int? parseMoney(String input) {
  final s = input.trim();
  final parts = s.split(',');
  if (parts.length > 2) return null;
  if (!RegExp(r'^(\d+|\d{1,3}(\.\d{3})+)$').hasMatch(parts[0])) return null;
  final whole = parts[0].replaceAll('.', '');
  final frac = parts.length == 2 ? parts[1] : '';
  if (parts.length == 2 && frac.isEmpty) return null;
  if (!RegExp(r'^\d*$').hasMatch(frac)) return null;
  if (frac.length > 2 || whole.length > 12) return null;
  final kurus =
      int.parse(whole) * 100 +
      (frac.isEmpty ? 0 : int.parse(frac.padRight(2, '0')));
  if (kurus <= 0 || kurus > maxMoneyKurus) return null;
  return kurus;
}

enum MoneyKind { income, expense, toGoal, fromGoal, goalOpening }

enum IncomeCategory {
  maas('Maaş'),
  ekGelir('Ek gelir'),
  devir('Devir');

  const IncomeCategory(this.label);
  final String label;
}

enum ExpenseCategory {
  sabit('Sabit'),
  ihtiyac('İhtiyaç'),
  keyif('Keyif');

  const ExpenseCategory(this.label);
  final String label;
}

enum RegretAnswer { evet, kismen, hayir }

class MoneyRecord {
  const MoneyRecord({
    required this.id,
    required this.kind,
    required this.amountKurus,
    required this.day,
    this.note,
    this.incomeCategory,
    this.expenseCategory,
    this.goalId,
    this.recurringId,
    this.teraziItemId,
    this.regret,
    this.regretDismissed = false,
    required this.createdAt,
  });

  factory MoneyRecord.fromJson(Map<String, Object?> j) => MoneyRecord(
    id: j['id']! as String,
    kind: _enum(MoneyKind.values, j['kind']),
    amountKurus: j['amountKurus']! as int,
    day: LocalDay.parse(j['day']! as String),
    note: j['note'] as String?,
    incomeCategory: _enumN(IncomeCategory.values, j['incomeCategory']),
    expenseCategory: _enumN(ExpenseCategory.values, j['expenseCategory']),
    goalId: j['goalId'] as String?,
    recurringId: j['recurringId'] as String?,
    teraziItemId: j['teraziItemId'] as String?,
    regret: _enumN(RegretAnswer.values, j['regret']),
    regretDismissed: j['regretDismissed'] as bool? ?? false,
    createdAt: _dt(j['createdAt']),
  );

  final String id;
  final MoneyKind kind;
  final int amountKurus;
  final LocalDay day;
  final String? note;
  final IncomeCategory? incomeCategory;
  final ExpenseCategory? expenseCategory;

  /// Goal kinds: the goal. On an expense: paid from that goal.
  final String? goalId;

  /// Set on records generated from a [RecurringPayment].
  final String? recurringId;

  /// Set on an expense created by Terazi "Al".
  final String? teraziItemId;
  final RegretAnswer? regret;
  final bool regretDismissed;
  final DateTime createdAt;

  MoneyRecord copyWith({
    MoneyKind? kind,
    int? amountKurus,
    LocalDay? day,
    Object? note = _keep,
    Object? incomeCategory = _keep,
    Object? expenseCategory = _keep,
    Object? goalId = _keep,
    Object? recurringId = _keep,
    Object? teraziItemId = _keep,
    Object? regret = _keep,
    bool? regretDismissed,
  }) => MoneyRecord(
    id: id,
    kind: kind ?? this.kind,
    amountKurus: amountKurus ?? this.amountKurus,
    day: day ?? this.day,
    note: _pick<String>(note, this.note),
    incomeCategory: _pick<IncomeCategory>(incomeCategory, this.incomeCategory),
    expenseCategory: _pick<ExpenseCategory>(
      expenseCategory,
      this.expenseCategory,
    ),
    goalId: _pick<String>(goalId, this.goalId),
    recurringId: _pick<String>(recurringId, this.recurringId),
    teraziItemId: _pick<String>(teraziItemId, this.teraziItemId),
    regret: _pick<RegretAnswer>(regret, this.regret),
    regretDismissed: regretDismissed ?? this.regretDismissed,
    createdAt: createdAt,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'kind': kind.name,
    'amountKurus': amountKurus,
    'day': day.toIso(),
    'note': note,
    'incomeCategory': incomeCategory?.name,
    'expenseCategory': expenseCategory?.name,
    'goalId': goalId,
    'recurringId': recurringId,
    'teraziItemId': teraziItemId,
    'regret': regret?.name,
    'regretDismissed': regretDismissed,
    'createdAt': _iso(createdAt),
  };

  @override
  bool operator ==(Object other) =>
      other is MoneyRecord &&
      other.id == id &&
      other.kind == kind &&
      other.amountKurus == amountKurus &&
      other.day == day &&
      other.note == note &&
      other.incomeCategory == incomeCategory &&
      other.expenseCategory == expenseCategory &&
      other.goalId == goalId &&
      other.recurringId == recurringId &&
      other.teraziItemId == teraziItemId &&
      other.regret == regret &&
      other.regretDismissed == regretDismissed &&
      other.createdAt == createdAt;

  @override
  int get hashCode => Object.hash(
    id,
    kind,
    amountKurus,
    day,
    note,
    incomeCategory,
    expenseCategory,
    goalId,
    recurringId,
    teraziItemId,
    regret,
    regretDismissed,
    createdAt,
  );
}

class RecurringPayment {
  const RecurringPayment({
    required this.id,
    required this.name,
    required this.amountKurus,
    required this.category,
    required this.dayOfMonth,
    required this.createdDay,
    this.deletedMonths = const {},
    this.archived = false,
  });

  factory RecurringPayment.fromJson(Map<String, Object?> j) => RecurringPayment(
    id: j['id']! as String,
    name: j['name']! as String,
    amountKurus: j['amountKurus']! as int,
    category: _enum(ExpenseCategory.values, j['category']),
    dayOfMonth: j['dayOfMonth']! as int,
    createdDay: LocalDay.parse(j['createdDay']! as String),
    deletedMonths: _strings(j['deletedMonths']),
    archived: j['archived'] as bool? ?? false,
  );

  final String id;
  final String name;
  final int amountKurus;
  final ExpenseCategory category;

  /// 1..31; clamped to the month's length when materialized.
  final int dayOfMonth;
  final LocalDay createdDay;

  /// Months (`YYYY-MM`) whose generated record the user deleted.
  final Set<String> deletedMonths;
  final bool archived;

  RecurringPayment copyWith({
    String? name,
    int? amountKurus,
    ExpenseCategory? category,
    int? dayOfMonth,
    Set<String>? deletedMonths,
    bool? archived,
  }) => RecurringPayment(
    id: id,
    name: name ?? this.name,
    amountKurus: amountKurus ?? this.amountKurus,
    category: category ?? this.category,
    dayOfMonth: dayOfMonth ?? this.dayOfMonth,
    createdDay: createdDay,
    deletedMonths: deletedMonths ?? this.deletedMonths,
    archived: archived ?? this.archived,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'amountKurus': amountKurus,
    'category': category.name,
    'dayOfMonth': dayOfMonth,
    'createdDay': createdDay.toIso(),
    'deletedMonths': _sorted(deletedMonths),
    'archived': archived,
  };

  @override
  bool operator ==(Object other) =>
      other is RecurringPayment &&
      other.id == id &&
      other.name == name &&
      other.amountKurus == amountKurus &&
      other.category == category &&
      other.dayOfMonth == dayOfMonth &&
      other.createdDay == createdDay &&
      _stringSet.equals(other.deletedMonths, deletedMonths) &&
      other.archived == archived;

  @override
  int get hashCode => Object.hash(
    id,
    name,
    amountKurus,
    category,
    dayOfMonth,
    createdDay,
    _stringSet.hash(deletedMonths),
    archived,
  );
}

class MoneyGoal {
  const MoneyGoal({
    required this.id,
    required this.name,
    this.icon,
    this.targetKurus,
    this.deadline,
    this.monthlyKurus = 0,
    this.isYastik = false,
    this.archived = false,
    required this.createdDay,
  });

  factory MoneyGoal.fromJson(Map<String, Object?> j) => MoneyGoal(
    id: j['id']! as String,
    name: j['name']! as String,
    icon: j['icon'] as String?,
    targetKurus: j['targetKurus'] as int?,
    deadline: _dayN(j['deadline']),
    monthlyKurus: j['monthlyKurus'] as int? ?? 0,
    isYastik: j['isYastik'] as bool? ?? false,
    archived: j['archived'] as bool? ?? false,
    createdDay: LocalDay.parse(j['createdDay']! as String),
  );

  final String id;
  final String name;
  final String? icon;

  /// Null only for Yastık.
  final int? targetKurus;
  final LocalDay? deadline;
  final int monthlyKurus;
  final bool isYastik;
  final bool archived;
  final LocalDay createdDay;

  MoneyGoal copyWith({
    String? name,
    Object? icon = _keep,
    Object? targetKurus = _keep,
    Object? deadline = _keep,
    int? monthlyKurus,
    bool? archived,
  }) => MoneyGoal(
    id: id,
    name: name ?? this.name,
    icon: _pick<String>(icon, this.icon),
    targetKurus: _pick<int>(targetKurus, this.targetKurus),
    deadline: _pick<LocalDay>(deadline, this.deadline),
    monthlyKurus: monthlyKurus ?? this.monthlyKurus,
    isYastik: isYastik,
    archived: archived ?? this.archived,
    createdDay: createdDay,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'icon': icon,
    'targetKurus': targetKurus,
    'deadline': deadline?.toIso(),
    'monthlyKurus': monthlyKurus,
    'isYastik': isYastik,
    'archived': archived,
    'createdDay': createdDay.toIso(),
  };

  @override
  bool operator ==(Object other) =>
      other is MoneyGoal &&
      other.id == id &&
      other.name == name &&
      other.icon == icon &&
      other.targetKurus == targetKurus &&
      other.deadline == deadline &&
      other.monthlyKurus == monthlyKurus &&
      other.isYastik == isYastik &&
      other.archived == archived &&
      other.createdDay == createdDay;

  @override
  int get hashCode => Object.hash(
    id,
    name,
    icon,
    targetKurus,
    deadline,
    monthlyKurus,
    isYastik,
    archived,
    createdDay,
  );
}

enum TeraziNeed { ihtiyac, isterim, heves }

enum TeraziFrequency {
  herGun(365),
  haftada(52),
  ayda(12),
  nadiren(4);

  const TeraziFrequency(this.usesPerYear);
  final int usesPerYear;
}

enum TeraziStatus { bought, waiting, givenUp }

class TeraziItem {
  const TeraziItem({
    required this.id,
    required this.name,
    required this.priceKurus,
    required this.need,
    required this.frequency,
    required this.benefit,
    this.seenPricesKurus = const [],
    required this.status,
    required this.decidedAt,
    this.waitUntil,
    this.recordId,
  });

  factory TeraziItem.fromJson(Map<String, Object?> j) => TeraziItem(
    id: j['id']! as String,
    name: j['name']! as String,
    priceKurus: j['priceKurus']! as int,
    need: _enum(TeraziNeed.values, j['need']),
    frequency: _enum(TeraziFrequency.values, j['frequency']),
    benefit: j['benefit']! as int,
    seenPricesKurus: ((j['seenPricesKurus'] as List<Object?>?) ?? const [])
        .cast<int>()
        .toList(),
    status: _enum(TeraziStatus.values, j['status']),
    decidedAt: _dt(j['decidedAt']),
    waitUntil: _dtN(j['waitUntil']),
    recordId: j['recordId'] as String?,
  );

  final String id;
  final String name;
  final int priceKurus;
  final TeraziNeed need;
  final TeraziFrequency frequency;

  /// 1..5.
  final int benefit;
  final List<int> seenPricesKurus;
  final TeraziStatus status;
  final DateTime decidedAt;
  final DateTime? waitUntil;
  final String? recordId;

  TeraziItem copyWith({
    String? name,
    int? priceKurus,
    TeraziNeed? need,
    TeraziFrequency? frequency,
    int? benefit,
    List<int>? seenPricesKurus,
    TeraziStatus? status,
    DateTime? decidedAt,
    Object? waitUntil = _keep,
    Object? recordId = _keep,
  }) => TeraziItem(
    id: id,
    name: name ?? this.name,
    priceKurus: priceKurus ?? this.priceKurus,
    need: need ?? this.need,
    frequency: frequency ?? this.frequency,
    benefit: benefit ?? this.benefit,
    seenPricesKurus: seenPricesKurus ?? this.seenPricesKurus,
    status: status ?? this.status,
    decidedAt: decidedAt ?? this.decidedAt,
    waitUntil: _pick<DateTime>(waitUntil, this.waitUntil),
    recordId: _pick<String>(recordId, this.recordId),
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'priceKurus': priceKurus,
    'need': need.name,
    'frequency': frequency.name,
    'benefit': benefit,
    'seenPricesKurus': seenPricesKurus,
    'status': status.name,
    'decidedAt': _iso(decidedAt),
    'waitUntil': _isoN(waitUntil),
    'recordId': recordId,
  };

  @override
  bool operator ==(Object other) =>
      other is TeraziItem &&
      other.id == id &&
      other.name == name &&
      other.priceKurus == priceKurus &&
      other.need == need &&
      other.frequency == frequency &&
      other.benefit == benefit &&
      const ListEquality<int>().equals(
        other.seenPricesKurus,
        seenPricesKurus,
      ) &&
      other.status == status &&
      other.decidedAt == decidedAt &&
      other.waitUntil == waitUntil &&
      other.recordId == recordId;

  @override
  int get hashCode => Object.hash(
    id,
    name,
    priceKurus,
    need,
    frequency,
    benefit,
    const ListEquality<int>().hash(seenPricesKurus),
    status,
    decidedAt,
    waitUntil,
    recordId,
  );
}

class KeseSettings {
  const KeseSettings({
    required this.netSalaryKurus,
    required this.payday,
    this.monthlyHours = 225,
    this.essentialsEstimateKurus,
    this.regretThresholdKurus = 100000,
    required this.setupDay,
    this.setupSalaryReceived = false,
  });

  factory KeseSettings.fromJson(Map<String, Object?> j) => KeseSettings(
    netSalaryKurus: j['netSalaryKurus']! as int,
    payday: j['payday']! as int,
    monthlyHours: j['monthlyHours'] as int? ?? 225,
    essentialsEstimateKurus: j['essentialsEstimateKurus'] as int?,
    regretThresholdKurus: j['regretThresholdKurus'] as int? ?? 100000,
    setupDay: LocalDay.parse(j['setupDay']! as String),
    setupSalaryReceived: j['setupSalaryReceived'] as bool? ?? false,
  );

  final int netSalaryKurus;

  /// 1..31.
  final int payday;
  final int monthlyHours;
  final int? essentialsEstimateKurus;
  final int regretThresholdKurus;
  final LocalDay setupDay;

  /// The setup's "Bu ayın maaşı yattı mı?" answered Evet: set up in the
  /// days just before a payday with that salary already in hand. The setup
  /// period then runs to the following payday. False ("Hayır") when the
  /// question was not asked, and for settings saved before it existed.
  final bool setupSalaryReceived;

  KeseSettings copyWith({
    int? netSalaryKurus,
    int? payday,
    int? monthlyHours,
    Object? essentialsEstimateKurus = _keep,
    int? regretThresholdKurus,
  }) => KeseSettings(
    netSalaryKurus: netSalaryKurus ?? this.netSalaryKurus,
    payday: payday ?? this.payday,
    monthlyHours: monthlyHours ?? this.monthlyHours,
    essentialsEstimateKurus: _pick<int>(
      essentialsEstimateKurus,
      this.essentialsEstimateKurus,
    ),
    regretThresholdKurus: regretThresholdKurus ?? this.regretThresholdKurus,
    setupDay: setupDay,
    setupSalaryReceived: setupSalaryReceived,
  );

  Map<String, Object?> toJson() => {
    'netSalaryKurus': netSalaryKurus,
    'payday': payday,
    'monthlyHours': monthlyHours,
    'essentialsEstimateKurus': essentialsEstimateKurus,
    'regretThresholdKurus': regretThresholdKurus,
    'setupDay': setupDay.toIso(),
    'setupSalaryReceived': setupSalaryReceived,
  };

  @override
  bool operator ==(Object other) =>
      other is KeseSettings &&
      other.netSalaryKurus == netSalaryKurus &&
      other.payday == payday &&
      other.monthlyHours == monthlyHours &&
      other.essentialsEstimateKurus == essentialsEstimateKurus &&
      other.regretThresholdKurus == regretThresholdKurus &&
      other.setupDay == setupDay &&
      other.setupSalaryReceived == setupSalaryReceived;

  @override
  int get hashCode => Object.hash(
    netSalaryKurus,
    payday,
    monthlyHours,
    essentialsEstimateKurus,
    regretThresholdKurus,
    setupDay,
    setupSalaryReceived,
  );
}

class KeseMeta {
  const KeseMeta({
    this.seenKarnes = const {},
    this.celebrated = const {},
    this.salarySnoozedUntil,
  });

  factory KeseMeta.fromJson(Map<String, Object?> j) => KeseMeta(
    seenKarnes: _strings(j['seenKarnes']),
    celebrated: _strings(j['celebrated']),
    salarySnoozedUntil: _dayN(j['salarySnoozedUntil']),
  );

  /// Period start ISO dates whose Karne the user has seen.
  final Set<String> seenKarnes;

  /// Once-ever celebration markers.
  final Set<String> celebrated;

  /// "Henüz değil": the salary card stays hidden before this day.
  final LocalDay? salarySnoozedUntil;

  KeseMeta copyWith({
    Set<String>? seenKarnes,
    Set<String>? celebrated,
    Object? salarySnoozedUntil = _keep,
  }) => KeseMeta(
    seenKarnes: seenKarnes ?? this.seenKarnes,
    celebrated: celebrated ?? this.celebrated,
    salarySnoozedUntil: _pick<LocalDay>(
      salarySnoozedUntil,
      this.salarySnoozedUntil,
    ),
  );

  Map<String, Object?> toJson() => {
    'seenKarnes': _sorted(seenKarnes),
    'celebrated': _sorted(celebrated),
    'salarySnoozedUntil': salarySnoozedUntil?.toIso(),
  };

  @override
  bool operator ==(Object other) =>
      other is KeseMeta &&
      _stringSet.equals(other.seenKarnes, seenKarnes) &&
      _stringSet.equals(other.celebrated, celebrated) &&
      other.salarySnoozedUntil == salarySnoozedUntil;

  @override
  int get hashCode => Object.hash(
    _stringSet.hash(seenKarnes),
    _stringSet.hash(celebrated),
    salarySnoozedUntil,
  );
}
