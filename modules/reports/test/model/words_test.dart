import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_reports/src/model/words.dart';

void main() {
  test('the words take what they name', () {
    expect(ReportWords.monthTitle(2026, 9), '2026 年 9 月');
    expect(ReportWords.quarterTitle(2026, 3), '2026 年 第 3 季');
    expect(ReportWords.yearTitle(2026), '2026 年');
    expect(ReportWords.weekFrom(8), '8 日');
    expect(ReportWords.monthShort(7), '7月');
    expect(ReportWords.left, '結餘');
    expect(ReportWords.biggest('交通', '75%'), '最大分類 交通 75%');
    expect(ReportWords.refunded('飲食', '−1,000'), '飲食 退款 −1,000');
    expect(ReportWords.planned(2, '300'), '預定 2 筆 · 支出 300，到日期才計入');
    expect(ReportWords.changeOnLastYear(5), '較去年同期多 5%');
    expect(ReportWords.changeOnLastYear(-12), '較去年同期少 12%');
    expect(ReportWords.changeOnLastYear(0), '與去年同期持平');
  });
}
