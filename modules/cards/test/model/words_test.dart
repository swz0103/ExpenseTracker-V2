import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_cards/src/model/words.dart';

void main() {
  test('the card page\'s words, filled in', () {
    expect(CardWords.statement('9/21', '10/20'), '本期應繳 · 9/21–10/20');
    expect(CardWords.underWay('10/21', '11/20'), '未出帳 · 10/21–11/20');
    expect(CardWords.closes('11/20', '26 天'), '11/20 結帳 · 還有 26 天');
    expect(CardWords.closes('11/20', null), '今天結帳');
    expect(CardWords.todayOf(5, '31 天'), '這一期的第 5 天，共 31 天');
    expect(CardWords.pending('1,000'), '還沒入帳 1,000');
    expect(CardWords.used(8), '已用 8%');
    expect(CardWords.used(999), '已用 999%');
    expect(CardWords.used(355891), '已超過額度');
    expect(CardWords.fee('600'), '年費 600');
    expect(CardWords.nextInstalment(r'NT$ 1,000'), r'下期 NT$ 1,000');
    expect(CardWords.planLine(2, '3 期', '1,000'), '第 2 / 3 期 · 剩 1,000');
    expect(CardWords.from('10/21'), '10/21 起');
    expect(CardWords.monthly(20), '每月 20 日');
    expect(CardWords.unbilled, '未出帳');
    expect(CardWords.payment, '繳款');
  });
}
