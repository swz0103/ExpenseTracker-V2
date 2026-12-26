import 'package:core/foundation_values.dart' show Currency;
import 'package:design/display/amount.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('amounts are written in their own currency', () {
    expect(amountIn(1234567, 'TWD'), '1,234,567');
    expect(amountIn(123450, 'USD'), 'USD 1,234.50');
    expect(amountIn(-5, 'USD'), 'USD −0.05');
    expect(amountIn(5000, 'JPY'), 'JPY 5,000');
    expect(plainIn(123450, 'USD'), '1234.50');
    expect(plainIn(-123450, 'USD'), '-1234.50');
    expect(plainIn(300, 'TWD'), '300');
  });

  test('every currency the app offers has a name of its own', () {
    for (final code in Currency.supported) {
      expect(currencyName(code), isNot(code), reason: code);
    }
    expect(currencyName(Currency.ntd), '新台幣');
    expect(currencyName('XYZ'), 'XYZ');
  });

  test('beside its currency, an amount shows its figures only', () {
    // A foreign amount once read 「USD USD 12.50」 on the forms.
    expect(currencyLabel('TWD'), r'NT$');
    expect(currencyLabel('USD'), 'USD');
    expect(figuresIn(123450, 'USD'), '1,234.50');
    expect(figuresIn(-5, 'USD'), '−0.05');
    expect(figuresIn(5000, 'JPY'), '5,000');
    expect(figuresIn(1234567, 'TWD'), '1,234,567');
  });

  test('every amount shown below zero carries the one true minus sign', () {
    // One minus for every screen: a balance (plain), a change (signed)
    // and spending side by side read alike.
    expect(minusSign, '\u2212');
    final shown = [
      groupDigits(-300),
      amountIn(-300, 'TWD'),
      figuresIn(-300, 'TWD'),
      shownAmount(-300),
      shownAmount(-300, sense: AmountSense.signed),
      shownAmount(300, sense: AmountSense.spending),
      signed(-300),
      spent(300),
    ];
    for (final text in shown) {
      expect(text, '−300', reason: text.codeUnits.toString());
    }
    expect(shortAmount(-125000), startsWith(minusSign));
    expect(tenThousands(-52000), '−5.2');
    expect(keyedResult(-1200, 0), '−1,200');
    expect(keyedResult(-1250, 2), '−12.50');
    expect(wholePercent(-1, 8), '−13%');
    expect(ratioWholePercent(-0.125), '−13%');
    expect(tenthsPercent(-9), '−0.9%');
    // A field still takes the hyphen it can parse.
    expect(plainIn(-300, 'TWD'), '-300');
    expect(keyedAmount(-1200, 0), '-1200');
    // A screen reader reads the sign in words, never the character.
    expect(spokenAmount(-300), '負 300 元');
    expect(
      readOut('餘額 ${shownAmount(-300)}', -300, sense: AmountSense.plain),
      '餘額 負 300 元',
    );
  });

  test('signed and spent amounts carry a true minus sign', () {
    expect(signed(1200), '+1,200');
    expect(signed(-80), '−80');
    expect(signed(0), '0');
    expect(spent(200), '−200');
  });

  test('short amounts in 萬, rounded half away from zero', () {
    // 52,000 / 10,000 = 5.2.
    expect(tenThousands(52000), '5.2');
    // 12,350 / 10,000 = 1.235 -> 1.2 (the hundredths do not count).
    expect(tenThousands(12350), '1.2');
    // 125,000 / 10,000 = 12.5; 1,250,000 / 10,000 = 125.
    expect(shortAmount(125000), '12.5萬');
    expect(shortAmount(1250000), '125萬');
    expect(shortAmount(8500), '8,500');
    expect(shortAmount(-125000), '−12.5萬');
  });

  test('F06: counts are grouped like amounts', () {
    expect(countOf(8177, CountUnit.entries), '8,177 筆');
    expect(countOf(21000, CountUnit.shares), '21,000 股');
    expect(countOf(1780, CountUnit.days), '1,780 天');
    expect(countOf(12, CountUnit.periods), '12 期');
  });

  test('INV-03: a share price keeps its real ticks', () {
    // 128.5 is a real tick for prices of 100 to 500; once shown as 129.
    expect(stockPrice(128.5), '128.5');
    expect(stockPrice(1045), '1,045');
    expect(stockPrice(23.45), '23.45');
    expect(stockPrice(600.0), '600');
    expect(plainPrice(1045.5), '1045.5');
    expect(priceMove(-0.5), '0.50');
    expect(priceMove(12), '12.00');
  });

  test('D118: an exchange rate as quoted, with no trailing .0', () {
    expect(exchangeRate(32.0), '32');
    expect(exchangeRate(32.155), '32.155');
    expect(exchangeRate(0.2105), '0.2105');
    // Kept to 1/1,000,000: 32.1234567 rounds to 32.123457.
    expect(exchangeRate(32.1234567), '32.123457');
    // Not grouped: 1,234.5 is written 1234.5.
    expect(exchangeRate(1234.5), '1234.5');
  });

  group('RPT-06: percentages, one rounding', () {
    test('signed with one decimal', () {
      // 9 / 1,000 = 0.9%, once shown as 0% by a truncation.
      expect(percentOf(9, 1000), '+0.9%');
      // 1 / 16 = 6.25% -> 6.3%; -1 / 8 = -12.5%.
      expect(percentOf(1, 16), '+6.3%');
      expect(percentOf(-1, 8), '−12.5%');
      expect(percentOf(0, 8), '0.0%');
      expect(percentOf(5, 0), '0%');
    });
    test('its size alone, for words that say the direction (R136-1)', () {
      expect(percentSize(-800, 100000), '0.8%');
      expect(percentSize(800, 100000), '0.8%');
      expect(percentSize(-1, 8), '12.5%');
      expect(percentSize(0, 8), '0.0%');
      // One decimal whatever the whole (R140-6): once 0% here.
      expect(percentSize(-5, 0), '0.0%');
    });
    test('a ratio held as a double', () {
      expect(ratioPercent(0.125), '+12.5%');
      // A holding's yearly rate (投資與股息).
      expect(ratioPercent(0.084), '+8.4%');
      expect(ratioPercent(-0.04), '−4.0%');
    });
    test('whole percent rounds half away from zero', () {
      // 1 / 8 = 12.5% -> 13%; truncated it was 12%.
      expect(wholePercent(1, 8), '13%');
      expect(wholePercent(1, 0), '0%');
      expect(tenthsPercent(125), '12.5%');
      expect(tenthsPercent(125, sign: true), '+12.5%');
    });

    test('a rate in millionths as a percent, trailing zeros dropped', () {
      // 1425 / 10,000 = 0.1425; 3000 / 10,000 = 0.3; 10,000 is 1.
      expect(perMillionPercent(1425), '0.1425%');
      expect(perMillionPercent(3000), '0.3%');
      expect(perMillionPercent(10000), '1%');
    });
  });

  group('F107: amounts read aloud with their direction in words', () {
    test('spending and income', () {
      expect(spokenAmount(1844, sense: AmountSense.spending), '支出 1,844 元');
      expect(spokenAmount(25000, sense: AmountSense.income), '收入 25,000 元');
      // D9: a refund gives spending back; it is not read as income.
      expect(spokenAmount(300, sense: AmountSense.refund), '退款 300 元');
      expect(shownAmount(300, sense: AmountSense.refund), '+300');
      // Only the size counts for a direction.
      expect(spokenAmount(-1844, sense: AmountSense.spending), '支出 1,844 元');
    });
    test('foreign currencies by their names', () {
      expect(spokenAmount(1250, currency: 'USD'), '美元 12.50');
      expect(
        spokenAmount(300, currency: 'JPY', sense: AmountSense.spending),
        '支出 日圓 300',
      );
      expect(spokenAmount(5, currency: 'XYZ'), 'XYZ 0.05');
    });
    test('rises and falls', () {
      expect(spokenAmount(1200, sense: AmountSense.signed), '正 1,200 元');
      expect(spokenAmount(-80, sense: AmountSense.signed), '負 80 元');
      expect(spokenAmount(0, sense: AmountSense.signed), '0 元');
      expect(spokenAmount(-300), '負 300 元');
      expect(spokenAmount(300), '300 元');
    });
    test('UX-06, UX-09: a market move is ▲ 漲 or ▼ 跌, a gain 賺 or 賠', () {
      expect(spokenAmount(800, sense: AmountSense.market), '漲 800 元');
      expect(spokenAmount(-130, sense: AmountSense.market), '跌 130 元');
      expect(spokenAmount(0, sense: AmountSense.market), '0 元');
      expect(shownAmount(800, sense: AmountSense.market), '▲ 漲 800');
      expect(shownAmount(-130, sense: AmountSense.market), '▼ 跌 130');
      expect(shownAmount(0, sense: AmountSense.market), '0');
      // Where there is no room for the word, the arrow and the figure
      // with a space that does not break (review 143 MED-2).
      expect(marketMove(22500), '▲\u00A022,500');
      expect(marketMove(-1235000), '▼\u00A01,235,000');
      expect(marketMove(0), '0');
      expect(spokenAmount(1200, sense: AmountSense.gain), '賺 1,200 元');
      expect(spokenAmount(-80, sense: AmountSense.gain), '賠 80 元');
      expect(shownAmount(-80, sense: AmountSense.gain), '−80');
      // The dots hide whether it rose: no arrow, no word.
      expect(shownAmount(800, sense: AmountSense.market, hidden: true), '••••');
      expect(
        spokenAmount(-800, sense: AmountSense.market, hidden: true),
        '金額已隱藏',
      );
      expect(spokenAmount(800, sense: AmountSense.gain, hidden: true), '金額已隱藏');
      expect(
        readOut('已實現 +1,200', 1200, sense: AmountSense.gain),
        '已實現 賺 1,200 元',
      );
    });
    test('hidden amounts are not read out', () {
      expect(
        spokenAmount(1844, sense: AmountSense.spending, hidden: true),
        '支出 金額已隱藏',
      );
    });
    test('what is shown beside it', () {
      expect(shownAmount(1844, sense: AmountSense.spending), '−1,844');
      expect(shownAmount(25000, sense: AmountSense.income), '+25,000');
      expect(shownAmount(300, currency: 'USD'), 'USD 3.00');
      expect(shownAmount(-300, sense: AmountSense.signed), '−300');
      expect(shownAmount(-300), '−300');
      expect(shownAmount(1, hidden: true), '••••');
    });
  });

  group('edges review 11 found untested', () {
    test('the amount keys write decimals only when there are some', () {
      // 1,200 US cents: 12; 1,250: 12.50; never grouped, to go on typing.
      expect(keyedAmount(1200, 2), '12');
      expect(keyedAmount(1250, 2), '12.50');
      expect(keyedAmount(123456, 2), '1234.56');
      expect(keyedAmount(1200, 0), '1200');
    });

    test('a sum on the keys: whole units grouped, decimals as typed', () {
      expect(keyedResult(123456, 0), '123,456');
      expect(keyedResult(1250, 2), '12.50');
    });

    test('萬 round half up at their one decimal, from 100,000 on', () {
      // 52,500 is 5.25萬: 5.3.
      expect(tenThousands(52500), '5.3');
      expect(shortAmount(99999), '99,999');
      expect(shortAmount(100000), '10萬');
    });
  });

  test('a file size in MiB to one decimal', () {
    // 1,572,864 = 1.5 × 1,048,576.
    expect(fileSize(1572864), '1.5 MB');
    // 100,000 / 1,048,576 = 0.095… → 0.1.
    expect(fileSize(110000), '0.1 MB');
    // Never 0.0 MB (A56, G26).
    expect(fileSize(100000), '98 KB');
    expect(fileSize(20), '1 KB');
  });

  test('an estimate is written after 約', () {
    expect(about(groupDigits(1200)), '約 1,200');
    expect(about(countOf(3, CountUnit.periods)), '約 3 期');
  });
}
