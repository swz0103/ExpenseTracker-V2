import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_reports/model/words.dart';

void main() {
  test('the words take what they name', () {
    expect(ReportWords.monthTitle(2026, 9), '2026 年 9 月');
    expect(ReportWords.quarterTitle(2026, 3), '2026 年 第 3 季');
    expect(ReportWords.yearTitle(2026), '2026 年');
    expect(ReportWords.weekFrom(8), '8 日');
    expect(ReportWords.monthShort(7), '7月');
    expect(ReportWords.left, '結餘');
  });
}
