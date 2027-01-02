import 'package:core/foundation_values.dart';
import 'package:expense_tracker/src/core/ledger/trading.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('bond ETFs are sold without the securities tax while exempt', () {
    final day = DateTime.utc(2026, 10, 27);
    expect(saleTax('2330', 100000, 100, day), 300);
    expect(saleTax('0050', 100000, 1000, day), 100);
    expect(saleTax('00679B', 100000, 3000, day), 0);
  });

  test('a depositary receipt and an ETN pay 0.1%, as an ETF does', () {
    // 1,000,000 x 0.1% = 1,000, sold the day it was bought or not.
    final day = DateTime.utc(2026, 12, 31);
    for (final code in ['9105', '910322', '020000', '02001L']) {
      expect(saleTax(code, 1000000, 1000, day), 1000, reason: code);
      expect(
        saleTax(code, 1000000, 1000, day, dayTrade: true),
        1000,
        reason: code,
      );
    }
  });

  test('a warrant pays 0.1%, a real estate trust nothing', () {
    // 1,000,000 x 0.1% = 1,000, sold the day it was bought or not.
    for (final day in [DateTime.utc(2017, 1, 3), DateTime.utc(2026, 12, 31)]) {
      for (final (code, tax) in [
        ('030001', 1000),
        ('08999P', 1000),
        ('712345', 1000),
        ('73001U', 1000),
        ('01001T', 0),
      ]) {
        expect(saleTax(code, 1000000, 1000, day), tax, reason: code);
        expect(
          saleTax(code, 1000000, 1000, day, dayTrade: true),
          tax,
          reason: code,
        );
      }
    }
  });

  test('a bond ETF quoted in a foreign currency is as exempt as any', () {
    final day = DateTime.utc(2026, 12, 31);
    expect(saleTax('00687C', 1000000, 1000, day), 0);
    expect(saleTax('00668K', 1000000, 1000, day), 1000);
  });

  test('a convertible bond is sold without the tax through 2036', () {
    // The first bond of 2330, and the twelfth; 1,000,000 x 0.1% after.
    for (final code in ['23301', '233012']) {
      for (final (day, tax) in [
        (DateTime.utc(2016, 1, 4), 0),
        (DateTime.utc(2027, 1, 4), 0),
        (DateTime.utc(2036, 12, 31), 0),
        (DateTime.utc(2037, 1, 2), 1000),
      ]) {
        expect(saleTax(code, 1000000, 1000, day), tax, reason: '$code $day');
      }
    }
    // Its interest is asked the premium as it was: 2.11% from NT\$20,000.
    expect(premiumFollowsAmount('23301'), isTrue);
    expect(dayTradeTaxed('23301'), isFalse);
  });

  test('a day-trade sale pays the reduced rate while it lasts', () {
    // 100,000 of a stock: 0.3% is 300; the day-trade rate 0.15% is 150.
    final lastDay = DateTime.utc(2027, 12, 31);
    expect(saleTax('2330', 100000, 1000, lastDay), 300);
    expect(saleTax('2330', 100000, 1000, lastDay, dayTrade: true), 150);
    // After the reduced rate ends (2027-12-31), a day trade pays 0.3%.
    final after = DateTime.utc(2028, 1, 3);
    expect(saleTax('2330', 100000, 1000, after, dayTrade: true), 300);
    // Before it began (2017-04-28), so did it.
    final before = DateTime.utc(2017, 4, 27);
    expect(saleTax('2330', 100000, 1000, before, dayTrade: true), 300);
  });

  test('a dividend of NT\$20,000 or more pays the 2.11% premium', () {
    final day = DateTime.utc(2026, 10, 2);
    expect(dividendPremium(19999, day), 0);
    expect(dividendPremium(20000, day), 422);
    expect(dividendPremium(30000, day), 633);
  });

  test('shares given beside the cash count at NT\$10 par towards the '
      'premium and its threshold, withheld from the cash', () {
    final day = DateTime.utc(2026, 10, 2);
    // 15,000 cash and 1,000 shares given (10,000 at par): 25,000 x 2.11%
    // = 527.5, rounded half up.
    expect(dividendPremium(15000, day), 0);
    expect(dividendPremium(15000, day, stockShares: 1000), 528);
    // Below the threshold together: none.
    expect(dividendPremium(15000, day, stockShares: 499), 0);
    // 19,990 at par is 19,990 + 10 = 20,000.
    expect(dividendPremium(10, day, stockShares: 1999), 10);
    // Never more than the cash it is withheld from.
    expect(dividendPremium(100, day, stockShares: 5000), 100);
  });

  test('settlement is T+2 on market days, holidays skipped', () {
    BusinessDate d(int y, int m, int day) => BusinessDate(y, m, day);
    // Wed 2026-10-07: Thu 10-08 is day 1, Fri 10-09 (補假) and the
    // weekend are skipped, Mon 10-12 is day 2.
    final october = settlementDay(DateTime.utc(2026, 10, 7));
    expect(october.value, d(2026, 10, 12));
    expect(october, isA<Verified<BusinessDate>>());
    // Tue 2025-04-29: Wed 04-30 is day 1, Thu 05-01 (勞動節) is a market
    // day off, Fri 05-02 day 2.
    expect(settlementDay(DateTime.utc(2025, 4, 29)).value, d(2025, 5, 2));
    // The time of day does not matter.
    expect(settlementDay(DateTime(2026, 10, 7, 23, 59)).value, d(2026, 10, 12));
  });

  test('past the years on record settlement skips weekends only', () {
    // Wed 2028-01-05 + 2 weekdays = Fri 01-07; 2028 is in no table.
    final later = settlementDay(DateTime.utc(2028, 1, 5));
    expect(later.value, BusinessDate(2028, 1, 7));
    expect(later, isA<WeekendsOnly<BusinessDate>>());
  });

  test('the broker\'s fee: 0.1425% after the discount, rounded down, at '
      'least NT\$20 on a board lot and NT\$1 on an odd lot', () {
    // 1,000,000 x 0.1425% = 1,425 at no discount; 855 at 6折.
    expect(brokerFee(1000000, 1000, discount: 10000), 1425);
    expect(brokerFee(1000000, 1000, discount: 6000), 855);
    // 50,000 x 0.1425% x 0.6 = 42.75: rounded down.
    expect(brokerFee(50000, 1000, discount: 6000), 42);
    // A board lot under the least fee pays NT$20; at it, NT$20 too.
    expect(brokerFee(10000, 1000, discount: 6000), 20);
    expect(brokerFee(14035, 1000, discount: 10000), 20);
    expect(brokerFee(14100, 1000, discount: 10000), 20);
    expect(brokerFee(14737, 1000, discount: 10000), 21);
    // An odd lot's least fee is NT$1.
    expect(brokerFee(300, 10, discount: 6000), 1);
    expect(brokerFee(10000, 999, discount: 6000), 8);
    // A broker's own least fees.
    expect(
      brokerFee(
        10000,
        1000,
        minimums: const BrokerMinimums(boardLot: 1, oddLot: 0),
      ),
      8,
    );
    expect(brokerFee(0, 1000), 0);
    expect(brokerFee(10000, 0), 0);
  });
}
