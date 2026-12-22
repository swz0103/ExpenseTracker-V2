import 'package:ledger_investments/src/calc/dividend_outlook.dart';
import 'package:ledger_investments/src/calc/returns.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  DividendGuess guess(String code, int month, int amount, {int year = 2027}) =>
      (
        code: code,
        name: '名$code',
        month: DateTime.utc(year, month),
        amount: amount,
      );

  test('this month and the twelve after it (D156), each holding summed in '
      'its month', () {
    final outlook = DividendOutlook.of([
      // This month's, not yet paid: in the first bar.
      guess('2330', 12, 100, year: 2026),
      guess('2330', 1, 500),
      guess('2330', 1, 300),
      guess('0056', 1, 200),
      guess('0056', 4, 1000),
      // Beyond the thirteen months: left out.
      guess('0056', 1, 999, year: 2028),
    ], DateTime.utc(2026, 12, 15));
    expect(outlook.months, hasLength(DividendOutlook.monthsShown));
    expect(outlook.months.first, DateTime.utc(2026, 12));
    expect(outlook.months.last, DateTime.utc(2027, 12));
    expect(outlook.byMonth[0], {'2330': 100});
    expect(outlook.byMonth[1], {'2330': 800, '0056': 200});
    expect(outlook.byMonth[4], {'0056': 1000});
    expect(outlook.sums[1], 1000);
    expect(outlook.total, 2100);
    expect(outlook.order, ['0056', '2330']);
    expect(outlook.yearOf, {'2330': 900, '0056': 1200});
    expect(outlook.paying, [0, 1, 4]);
    // A twelfth, though thirteen months are shown: a year's dividends.
    expect(outlook.monthly, 175);
  });

  test('none expected: no month, nothing in all', () {
    final outlook = DividendOutlook.of(const [], DateTime.utc(2026, 10, 4));
    expect(outlook.paying, isEmpty);
    expect(outlook.total, 0);
    expect(outlook.monthly, 0);
    expect(outlook.order, isEmpty);
  });
}
