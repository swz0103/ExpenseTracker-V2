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
}
