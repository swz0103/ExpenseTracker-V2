import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_investments/src/model/words.dart';

void main() {
  test('the words put their figures in place', () {
    expect(InvestWords.span(11, 10, nextYear: true), '11 月 – 明年 10 月');
    expect(InvestWords.span(1, 12, nextYear: false), '1 月 – 12 月');
    expect(InvestWords.payingMonths([1, 7]), '配息月份 1、7 月');
    expect(InvestWords.sharesAt('1,000', '500'), '1,000 股 × 500');
    expect(
      [ChartWords.month, ChartWords.quarter, ChartWords.year, ChartWords.all],
      ['1月', '3月', '1年', '全部'],
    );
  });
}
