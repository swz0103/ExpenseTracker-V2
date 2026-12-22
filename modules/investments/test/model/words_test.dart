import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_investments/src/model/words.dart';

void main() {
  test('the words put their figures in place', () {
    expect(InvestWords.span(11, 10, nextYear: true), '11 月 – 明年 10 月');
    expect(InvestWords.span(1, 12, nextYear: false), '1 月 – 12 月');
    expect(InvestWords.payingMonths([1, 7]), '配息月份 1、7 月');
    expect(
      [
        ChartWords.month,
        ChartWords.quarter,
        ChartWords.halfYear,
        ChartWords.year,
        ChartWords.all,
      ],
      ['1月', '3月', '6月', '1年', '全部'],
    );
    expect(ChartWords.range('1,080', '890', rough: false), '最高 1,080 · 最低 890');
    expect(
      ChartWords.range('1,080', '890', rough: true),
      '最高 ≈1,080 · 最低 ≈890',
    );
    expect(HoldingWords.codeAndKind('0050', etf: true), '0050 · ETF');
    expect(HoldingWords.codeAndKind('2330', etf: false), '2330 · 個股');
    expect(HoldingWords.tradedAt('2025/10/1', '500'), '2025/10/1 · 成交價 500');
  });
}
