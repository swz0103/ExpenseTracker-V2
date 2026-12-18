import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_cards/src/model/words.dart';

void main() {
  test('the card page\'s words, filled in', () {
    expect(CardWords.statement('9/21', '10/20'), '本期帳單 · 9/21–10/20');
    expect(CardWords.dayOf(5, '31 天'), '第 5 / 31 天');
    expect(CardWords.limit('5萬'), '總額度 5萬');
    expect(CardWords.withPending('1,000'), '含分期未繳 1,000');
    expect(CardWords.used(8), '已用 8%');
    expect(CardWords.used(999), '已用 999%');
    expect(CardWords.used(355891), '已超過額度');
    expect(CardWords.sinceClose('0'), '本期 0');
    expect(CardWords.nextInstalment(r'NT$ 1,000'), r'下期 NT$ 1,000');
    expect(CardWords.planLine(2, '3 期', '1,000'), '第 2 / 3 期 · 剩 1,000');
    expect(CardWords.from('10/21'), '10/21 起');
    expect(CardWords.monthly(20), '每月 20 日');
    expect(CardWords.unbilled, '本期未出帳');
    expect(CardWords.payment, '繳款');
  });
}
