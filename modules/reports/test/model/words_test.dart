import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_reports/src/calc/report_period.dart';
import 'package:ledger_reports/src/model/words.dart';

void main() {
  test('the words take what they name', () {
    expect(ReportWords.quarterName(3), '第 3 季');
    expect(
      [for (final span in ReportSpan.values) ReportWords.backTo(span)],
      ['回本月', '回本季', '回今年', null],
    );
    expect(ReportWords.weekFrom(8), '8 日');
    expect(ReportWords.monthShort(7), '7月');
    expect(ReportWords.left, '結餘');
    expect(ReportWords.changeShort(12), '▲12%');
    expect(ReportWords.changeShort(-4), '▼4%');
    // Past a thousand percent how much more is not worth reading.
    expect(ReportWords.changeShort(414356), '▲999%+');
    expect(ReportWords.byMonth, '每個月的走勢');
    expect(ReportWords.byWeek, '每週的走勢');
    expect(ReportWords.refunded('飲食', '−1,000'), '飲食 退款 −1,000');
    expect(ReportWords.planned(2, '300'), '預定 2 筆 · 支出 300，到日期才計入');
    expect(ReportWords.changeOnLastYear(5), '較去年同期多 5%');
    expect(ReportWords.changeOnLastYear(-12), '較去年同期少 12%');
    expect(ReportWords.changeOnLastYear(0), '與去年同期持平');
  });
}
