import 'package:core/foundation_values.dart';
import 'package:ledger_trade_costs/model/trade_values.dart';
import 'package:ledger_trade_costs/rules/taiwan_rates.dart';
import 'package:test/test.dart';

void main() {
  test('the rows are oldest first, from 2016', () {
    final froms = [for (final r in TaiwanRates.history) r.from];
    expect(froms, [
      BusinessDate(2016, 1, 1),
      BusinessDate(2017, 1, 1),
      BusinessDate(2017, 4, 28),
      BusinessDate(2021, 1, 1),
      BusinessDate(2027, 1, 1),
      BusinessDate(2028, 1, 1),
      BusinessDate(2037, 1, 1),
    ]);
  });

  test('every row, figure by figure, as the law had it from its day', () {
    expect(
      [
        for (final r in TaiwanRates.history)
          (
            r.from.year,
            r.stockTax,
            r.dayTradeTax,
            r.etfTax,
            r.bondEtfTax,
            r.activeBondEtfTax,
            r.bondTax,
            r.premiumBasisPoints,
          ),
      ],
      [
        // From, stock, day trade, ETF, bond ETF, active bond ETF, bond,
        // premium.
        (2016, 30, 30, 10, 10, 10, 0, 191),
        (2017, 30, 30, 10, 0, 10, 0, 191),
        (2017, 30, 15, 10, 0, 10, 0, 191),
        (2021, 30, 15, 10, 0, 10, 0, 211),
        (2027, 30, 15, 10, 0, 0, 0, 211),
        (2028, 30, 30, 10, 0, 0, 0, 211),
        (2037, 30, 30, 10, 10, 10, 10, 211),
      ],
    );
  });

  test('a day takes the row in force on it', () {
    final before = TaiwanRates.on(BusinessDate(2017, 4, 27));
    expect(before.dayTradeTax, 30);
    final halved = TaiwanRates.on(BusinessDate(2017, 4, 28));
    expect(halved.dayTradeTax, 15);
    expect(TaiwanRates.on(BusinessDate(2020, 12, 31)).premiumBasisPoints, 191);
    expect(TaiwanRates.on(BusinessDate(2021, 1, 1)).premiumBasisPoints, 211);
  });

  test('the end dates the law sets: day trades in 2028, bond ETFs in 2037', () {
    expect(TaiwanRates.on(BusinessDate(2027, 12, 31)).dayTradeTax, 15);
    expect(TaiwanRates.on(BusinessDate(2028, 1, 1)).dayTradeTax, 30);
    expect(TaiwanRates.on(BusinessDate(2036, 12, 31)).bondEtfTax, 0);
    expect(TaiwanRates.on(BusinessDate(2037, 1, 1)).bondEtfTax, 10);
  });

  test('bonds are exempt through 2036, from before the first row', () {
    expect(TaiwanRates.on(BusinessDate(2016, 1, 1)).bondTax, 0);
    expect(TaiwanRates.on(BusinessDate(2036, 12, 31)).bondTax, 0);
    expect(TaiwanRates.on(BusinessDate(2037, 1, 1)).bondTax, 10);
  });

  test('active bond ETFs are exempt from 2027, not before', () {
    expect(TaiwanRates.on(BusinessDate(2026, 12, 31)).activeBondEtfTax, 10);
    expect(TaiwanRates.on(BusinessDate(2027, 1, 1)).activeBondEtfTax, 0);
    expect(TaiwanRates.on(BusinessDate(2036, 12, 31)).activeBondEtfTax, 0);
    expect(TaiwanRates.on(BusinessDate(2037, 1, 1)).activeBondEtfTax, 10);
  });

  test('the premium is taken from NT\$20,000 on at most NT\$10 million, '
      'in every row', () {
    for (final rates in TaiwanRates.history) {
      expect(rates.premiumThreshold, 20000, reason: '${rates.from}');
      expect(rates.premiumCap, 10000000, reason: '${rates.from}');
    }
  });

  test('a day past the last row takes the last row', () {
    final far = TaiwanRates.on(BusinessDate(2040, 6, 1));
    expect(far, same(TaiwanRates.history.last));
  });

  test('before 2016 there is no rate', () {
    expect(
      () => TaiwanRates.on(BusinessDate(2015, 12, 31)),
      throwsA(
        isA<InvestmentException>().having(
          (e) => e.code,
          'code',
          InvestmentError.invalidInput,
        ),
      ),
    );
  });
}
