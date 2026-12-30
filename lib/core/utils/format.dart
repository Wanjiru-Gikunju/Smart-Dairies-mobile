import 'package:intl/intl.dart';

/// Reads a number the server sent as a string or a number.
double numOf(Object? value) {
  if (value == null) return 0;
  if (value is num) return value.toDouble();
  return double.tryParse(value.toString()) ?? 0;
}

/// Reads what Margaret typed ("12.5", "12,5", " 12 ") as a number, or null.
double? parseTyped(String text) {
  final clean = text.trim().replaceAll(',', '.');
  if (clean.isEmpty) return null;
  return double.tryParse(clean);
}

final _ksh = NumberFormat('#,##0', 'en_US');
final _ksh2 = NumberFormat('#,##0.00', 'en_US');

/// "KSh 6,240", or "KSh 8,359.20" when there are cents.
String ksh(Object? value) {
  final n = numOf(value);
  final whole = n == n.roundToDouble();
  return 'KSh ${whole ? _ksh.format(n) : _ksh2.format(n)}';
}

/// "12.5 L", "12 L".
String litres(Object? value) => '${litresNumber(value)} L';

String litresNumber(Object? value) {
  final n = numOf(value);
  if (n == n.roundToDouble()) return n.toStringAsFixed(0);
  final text = n.toStringAsFixed(2);
  return text.endsWith('0') ? text.substring(0, text.length - 1) : text;
}

/// For filling a text box with a stored number ("" for none).
String typedText(Object? value) {
  if (value == null || value == '') return '';
  return litresNumber(value);
}

String isoDay(DateTime day) => DateFormat('yyyy-MM-dd').format(day);

DateTime dayOnly(DateTime d) => DateTime(d.year, d.month, d.day);

DateTime parseDay(String iso) => DateTime.parse(iso);

String longDay(DateTime day) => DateFormat('EEEE d MMMM').format(day);

String shortDay(DateTime day) => DateFormat('d MMM').format(day);

String monthName(int year, int month) => DateFormat('MMMM yyyy').format(DateTime(year, month));
