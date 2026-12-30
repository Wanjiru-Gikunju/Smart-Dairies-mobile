import 'package:flutter_test/flutter_test.dart';
import 'package:smart_dairies/core/utils/format.dart';

void main() {
  test('reads what Margaret types', () {
    expect(parseTyped(' 12.5 '), 12.5);
    expect(parseTyped('12,5'), 12.5);
    expect(parseTyped(''), isNull);
    expect(parseTyped('abc'), isNull);
  });

  test('reads server numbers sent as strings', () {
    expect(numOf('8359.20'), 8359.2);
    expect(numOf(70), 70);
    expect(numOf(null), 0);
  });

  test('shows money and litres simply', () {
    expect(ksh('6240.00'), 'KSh 6,240');
    expect(ksh(8359.2), 'KSh 8,359.20');
    expect(litres('12.50'), '12.5 L');
    expect(litres(12), '12 L');
  });

  test('days', () {
    expect(isoDay(DateTime(2026, 6, 3, 18)), '2026-06-03');
    expect(monthName(2026, 9), 'September 2026');
  });
}
