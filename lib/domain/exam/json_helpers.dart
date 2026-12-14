import '../day.dart';

// Shared JSON readers: each throws FormatException on a bad value.

int jInt(Object? v, String what) {
  if (v is int) return v;
  throw FormatException('Invalid $what', v);
}

String jStr(Object? v, String what) {
  if (v is String) return v;
  throw FormatException('Invalid $what', v);
}

String? jStrN(Object? v, String what) => v == null ? null : jStr(v, what);

double? jNumN(Object? v, String what) {
  if (v == null) return null;
  if (v is num) return v.toDouble();
  throw FormatException('Invalid $what', v);
}

LocalDay jDay(Object? v, String what) {
  try {
    return LocalDay.parse(jStr(v, what));
  } on FormatException {
    rethrow;
  } on Object {
    throw FormatException('Invalid $what', v);
  }
}

LocalDay? jDayN(Object? v, String what) => v == null ? null : jDay(v, what);

DateTime jDt(Object? v) {
  try {
    return DateTime.parse(jStr(v, 'date')).toUtc();
  } on FormatException {
    rethrow;
  } on Object {
    throw FormatException('Invalid date', v);
  }
}

T jEnum<T extends Enum>(List<T> values, Object? name, String what) {
  for (final v in values) {
    if (v.name == name) return v;
  }
  throw FormatException('Invalid $what', name);
}

List<Object?> jList(Object? v) {
  if (v == null) return const [];
  if (v is List) return v.cast<Object?>();
  throw FormatException('Invalid list', v);
}

bool jBool(Object? v) {
  if (v == null) return false;
  if (v is bool) return v;
  throw FormatException('Invalid bool', v);
}

Map<String, Object?> jMap(Object? v, String what) {
  if (v is Map) return v.cast<String, Object?>();
  throw FormatException('Invalid $what', v);
}
