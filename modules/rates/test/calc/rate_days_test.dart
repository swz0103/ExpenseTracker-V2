import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_rates/ledger_rates.dart';

import '../support/fake_book.dart';

void main() {
  DateTime day(int day) => DateTime.utc(2026, 12, day);

  test('a currency is worth what the latest day says, and moved as far as '
      'from a week before', () {
    final days = weekOfRates();
    expect(days.asOf, latest);
    expect(days.worthOf('JPY'), 0.198);
    expect(days.moveOf('JPY'), closeTo(-0.01, 1e-9));
    expect(days.moveOf('USD'), closeTo(0.01, 1e-9));
    expect(days.moveOf('KRW'), 0);
  });

  test('one with no rate a week back has a worth and no move', () {
    expect(weekOfRates().worthOf('VND'), 0.00125);
    expect(weekOfRates().moveOf('VND'), isNull);
    expect(weekOfRates().worthOf('EUR'), isNull);
    expect(weekOfRates().moveOf('EUR'), isNull);
  });

  test('a day without a currency, or a weekend, leaves the day before', () {
    final days = RateDays([
      RatesOn(day(25), const {'USD': 32}),
      RatesOn(day(24), const {'USD': 31, 'MOP': 4.2}),
      // No rates on the 17th, a week before the 24th.
      RatesOn(day(16), const {'MOP': 4}),
      RatesOn(day(18), const {'MOP': 9, 'USD': 16}),
    ]);
    expect(days.days.map((d) => d.day.day), [16, 18, 24, 25]);
    expect(days.worthOf('MOP'), 4.2);
    expect(days.moveOf('MOP'), closeTo(0.05, 1e-9));
    expect(days.moveOf('USD'), 1);
  });

  test('with no days there is nothing to say', () {
    final none = RateDays(const []);
    expect(none.isEmpty, isTrue);
    expect(none.asOf, isNull);
    expect(none.worthOf('USD'), isNull);
    expect(none.moveOf('USD'), isNull);
    expect(weekOfRates().isEmpty, isFalse);
  });
}
