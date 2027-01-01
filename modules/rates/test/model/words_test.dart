import 'package:design/display/amount.dart' show currencyName;
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_rates/ledger_rates.dart';

void main() {
  test('a rate says what it is of', () {
    expect(RateWords.worth('日圓', 0.20421), '1 日圓 = 0.2042');
    expect(RateWords.worth('美元', 32.051), '1 美元 = 32.05');
    expect(RateWords.worth('越南盾', 0.001217), '1,000 越南盾 = 1.217');
    expect(RateWords.brief('JPY', 0.20421), '日圓 0.2042');
    expect(RateWords.brief('VND', 0.001217), '1,000 越南盾 1.217');
  });

  test('a sum is no more exact than its rate', () {
    expect([4897.2, 236.24, 30.257, 0.00132].map(RateWords.amount), [
      '4,897',
      '236.2',
      '30.26',
      '0.0013',
    ]);
  });

  test('a sum typed leaves its zeros off', () {
    expect([100000, 1250, 1205].map(RateWords.typed), [
      '1,000',
      '12.5',
      '12.05',
    ]);
  });

  test('a move is said against last week', () {
    expect(RateWords.size(-0.008), '0.8%');
    expect(RateWords.size(0.0004), isNull);
    expect(RateWords.spokenMove(0.01), '比上週漲 1.0%');
    expect(RateWords.spokenMove(-0.012), '比上週跌 1.2%');
    expect(RateWords.spokenMove(0), '跟上週一樣');
    expect(
      RateWords.spokenCard('日圓', 0.2042, -0.008),
      '1 日圓 = 0.2042，比上週跌 0.8%',
    );
    expect(RateWords.spokenCard('日圓', null, null), '日圓，沒有匯率');
    expect(
      RateWords.foot(DateTime.utc(2026, 12, 25)),
      '漲跌比上週 · 12/25 各國央行公布的中間價',
    );
    // A rate of the moment says who gave it and when it was.
    expect(
      RateWords.foot(
        DateTime.utc(2026, 12, 26),
        at: DateTime(2026, 12, 25, 14, 5),
      ),
      '漲跌比上週 · 即匯站 12/25 14:05',
    );
  });

  test('every place has a country and a currency to its name', () {
    for (final code in RatePlaces.all) {
      expect(RateWords.country(code), isNot(currencyName(code)), reason: code);
      expect(currencyName(code), isNot(contains(code)), reason: code);
    }
    expect(RateWords.country('XAU'), currencyName('XAU'));
  });

  test('a day on the line is said against now', () {
    expect(RateLineWords.toNow(-0.021), '比現在便宜 2.1%');
    expect(RateLineWords.toNow(0.03), '比現在貴 3.0%');
    expect(RateLineWords.toNow(0), '跟現在一樣');
  });

  test('what the axis says has the decimals its steps need', () {
    final yen = RateScale.of(0.2042);
    expect(RateLineWords.written(204210, yen), '0.2042');
    expect(RateLineWords.written(205000, yen, step: 5000), '0.205');
  });

  test('every span has a name to pick and one over the line', () {
    expect(RateSpan.values.map(RateLineWords.span), ['1月', '3月', '6月', '1年']);
    expect(RateSpan.values.map(RateLineWords.past), [
      '近一個月',
      '近三個月',
      '近半年',
      '近一年',
    ]);
    expect(
      RateLineWords.spoken(
        span: RateSpan.month,
        from: '甲',
        to: '乙',
        move: '+1%',
        high: '0.21',
        low: '0.19',
      ),
      '走勢，近一個月，從 甲 到 乙，+1%，最高 0.21，最低 0.19',
    );
  });
}
