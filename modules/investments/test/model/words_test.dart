import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_investments/src/model/words.dart';

void main() {
  test('the words put their figures in place', () {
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

  test('the list says a card in one breath and its parts in place', () {
    expect(ListWords.moveAndShares('▲8.00', '1,000'), '▲8.00 · 1,000 股');
    expect(ListWords.spokenPrice('1,050'), '股價 1,050');
    expect(ListWords.moved('8.00'), '漲跌 8.00');
    expect(
      ListWords.shares([
        ListWords.share('台積電', '60.0%'),
        ListWords.share(ListWords.others('8 檔'), '40.0%'),
      ]),
      '佔比：台積電 60.0%、其他 8 檔 40.0%',
    );
    expect(ListWords.renameWhy('元大高股息', 12), contains('「元大高股息」'));
  });

  test('no issuer of an ETF is the start of another, so a name drops one', () {
    for (final a in ListWords.issuers) {
      for (final b in ListWords.issuers) {
        if (a != b) expect(b.startsWith(a), isFalse, reason: '$a $b');
      }
    }
  });
}
