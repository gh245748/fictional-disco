import 'package:intl/intl.dart';

import 'day.dart';

/// Turkish-aware uppercase (i -> İ, ı -> I).
String trUpper(String s) =>
    s.replaceAll('i', 'İ').replaceAll('ı', 'I').toUpperCase();

/// Turkish-aware lowercase (İ -> i, I -> ı).
String trLower(String s) =>
    s.replaceAll('İ', 'i').replaceAll('I', 'ı').toLowerCase();

const String _alphabet = 'abcçdefgğhıijklmnoöpqrsştuüvwxyz';

/// Compares two strings using the Turkish alphabet, case-insensitively.
/// Characters outside the alphabet fall back to code-unit order.
int trCompare(String a, String b) {
  final x = trLower(a).runes.toList();
  final y = trLower(b).runes.toList();
  final n = x.length < y.length ? x.length : y.length;
  for (var i = 0; i < n; i++) {
    if (x[i] == y[i]) continue;
    final ix = _alphabet.indexOf(String.fromCharCode(x[i]));
    final iy = _alphabet.indexOf(String.fromCharCode(y[i]));
    if (ix >= 0 && iy >= 0) return ix.compareTo(iy);
    // Total order: non-alphabet characters sort before every letter and
    // among themselves by code unit.
    if (ix >= 0) return 1;
    if (iy >= 0) return -1;
    return x[i].compareTo(y[i]);
  }
  return x.length.compareTo(y.length);
}

/// "0 dk", "45 dk", "1 sa 15 dk", "2 sa". Seconds below a minute are dropped.
String formatDuration(int seconds) {
  final totalMinutes = seconds ~/ 60;
  final h = totalMinutes ~/ 60;
  final m = totalMinutes % 60;
  if (h == 0) return '$m dk';
  if (m == 0) return '$h sa';
  return '$h sa $m dk';
}

/// Below 100 h: one decimal with comma, trailing ",0" dropped.
/// From 100 h: integer, grouped with ".".
String formatHours(int seconds) {
  final hours = seconds / 3600;
  if (hours < 100) {
    final tenths = (hours * 10).round();
    if (tenths >= 1000) return '${_group(tenths ~/ 10)} sa';
    final whole = tenths ~/ 10;
    final frac = tenths % 10;
    return frac == 0 ? '$whole sa' : '$whole,$frac sa';
  }
  return '${_group(hours.round())} sa';
}

/// 1240 -> "1.240".
String formatCount(int n) => _group(n);

String _group(int n) {
  final s = n.toString();
  final buf = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) buf.write('.');
    buf.write(s[i]);
  }
  return buf.toString();
}

/// 0.271 -> "%27".
String formatPercent(double ratio) => '%${(ratio * 100).round()}';

/// "21 Kasım". Requires `initializeDateFormatting('tr')`.
String formatDayMonth(DateTime local) =>
    DateFormat('d MMMM', 'tr').format(local);

/// "21 Kasım 2026". Requires `initializeDateFormatting('tr')`.
String formatDate(DateTime local) => DateFormat('d MMMM y', 'tr').format(local);

/// The arrival date counted from [today]: "12 Mayıs" within 300 days,
/// "12 Mayıs 2027" up to 730 days, "Mayıs 2028" beyond. Requires
/// `initializeDateFormatting('tr')`.
String formatArrivalDate(LocalDay day, LocalDay today) {
  final away = today.daysUntil(day);
  final date = day.toDateTime();
  if (away > 730) return formatMonthYear(date);
  if (away > 300) return formatDate(date);
  return formatDayMonth(date);
}

/// Short weekday names, Monday first (index = `weekday - 1`).
const weekdayShortNames = ['Pzt', 'Sal', 'Çar', 'Per', 'Cum', 'Cmt', 'Paz'];

/// "Cumartesi". Requires `initializeDateFormatting('tr')`.
String formatWeekday(DateTime local) => DateFormat('EEEE', 'tr').format(local);

/// "Mart 2029". Requires `initializeDateFormatting('tr')`.
String formatMonthYear(DateTime local) =>
    DateFormat('MMMM y', 'tr').format(local);
