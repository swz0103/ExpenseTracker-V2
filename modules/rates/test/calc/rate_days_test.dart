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

  group('with the rates of the moment', () {
    final at = DateTime.utc(2026, 12, 25, 6, 15);
    RatesOn moment(int on, Map<String, double> worth) =>
        RatesOn(day(on), worth, at: {for (final code in worth.keys) code: at});

    test('they are the latest, in place of the same day\'s, and the others '
        'stay', () {
      for (final on in [25, 26]) {
        final days = weekOfRates().withNow(
          moment(on, const {'JPY': 0.197, 'EUR': 35}),
        );
        expect(days.worthOf('JPY'), 0.197);
        expect(days.moveOf('JPY'), closeTo(-0.015, 1e-9));
        expect(days.whenOf('JPY'), (day: day(on), at: at));
        // One the days did not have; and one the moment has not.
        expect(days.worthOf('EUR'), 35);
        expect(days.worthOf('USD'), 32.32);
        expect(days.whenOf('USD'), (day: latest, at: null));
        expect(days.days, hasLength(on == 25 ? 2 : 3));
      }
      expect(weekOfRates().whenOf('EUR'), isNull);
    });

    test('a later day of the banks is the latest again', () {
      final days = weekOfRates().withNow(moment(24, const {'JPY': 0.197}));
      expect(days.worthOf('JPY'), 0.198);
      expect(days.whenOf('JPY'), (day: latest, at: null));
    });

    test('one far from what the days just said is a slip, and left out; one '
        'after a long while is not', () {
      final days = weekOfRates();
      for (final (rate, taken) in [
        (0.22, false),
        (0.177, false),
        (0.2177, true),
        (0.1783, true),
      ]) {
        final now = days.withNow(moment(26, {'JPY': rate}));
        expect(now.worthOf('JPY'), taken ? rate : 0.198, reason: '$rate');
      }
      expect(days.withNow(moment(26, const {'JPY': 2})), same(days));
      final later = days.withNow(
        RatesOn(DateTime.utc(2027, 1, 5), const {'JPY': 0.25}),
      );
      expect(later.worthOf('JPY'), 0.25);
    });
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
