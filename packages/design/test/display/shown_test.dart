import 'package:design/display/amount.dart';
import 'package:design/display/shown.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('amounts shown, or dots while hidden', () {
    const shown = Shown(false);
    expect(shown.money(1234), '1,234');
    expect(shown.moneySigned(-50), '−50');
    expect(shown.moneyIn(12550, 'USD'), 'USD 125.50');
    expect(shown.spoken(1200), '正 1,200 元');
    expect(
      shown.readAloud('已實現 +1,200', 1200, sense: AmountSense.signed),
      '已實現 正 1,200 元',
    );
    const hidden = Shown(true);
    expect(hidden.money(1234), '••••');
    expect(hidden.orDots('x'), '••••');
    // The dots hide whether it is a gain; so do the words.
    expect(hidden.spoken(1200), '金額已隱藏');
    expect(hidden.spoken(-1200), '金額已隱藏');
    expect(hidden.spoken(1200, sense: AmountSense.spending), '支出 金額已隱藏');
    expect(hidden.spokenShares(21000), '金額已隱藏');
    expect(shown.spokenShares(21000), '21,000');
  });

  test('words someone else wrote lose their figures while hidden', () {
    const words = '刷卡 US\$12.99，末四碼1234，2026/10/02 22:10 在早餐店';
    expect(const Shown(false).othersWords(words), words);
    expect(const Shown(false).spokenOthersWords(words), words);
    const hidden = Shown(true);
    expect(hidden.othersWords(words), '刷卡 US\$••••，末四碼••••，•••• •••• 在早餐店');
    expect(
      hidden.spokenOthersWords(words),
      allOf(isNot(matches(RegExp(r'\d'))), contains('在早餐店'), endsWith('金額已隱藏')),
    );
    // In full width, and one figure alone.
    expect(hidden.othersWords('消費１，２００元 5 筆'), '消費••••元 •••• 筆');
    // With none to hide, nothing is said to be.
    expect(hidden.spokenOthersWords('請查看明細'), '請查看明細');
  });
}
