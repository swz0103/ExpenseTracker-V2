import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_recurring/src/model/words.dart';

/// The words of 定期交易 as the person reads them.
void main() {
  test('the figures and the tabs', () {
    expect(RecurringWords.thisMonthFixed, '本月固定支出');
    expect(RecurringWords.countIn('11 月', '3 筆'), '11 月 · 3 筆');
    expect(RecurringWords.monthAverage('13,300'), '平均每月 13,300');
    expect(RecurringWords.unrated(2), '2 項沒有匯率，未計入');
    expect(RecurringWords.pausedTab('已暫停', 2), '已暫停 2');
    expect(RecurringWords.pausedTab('已暫停', 0), '已暫停');
  });

  test('the month and its days', () {
    expect(RecurringWords.comingUp(3), '接下來 3 筆');
    expect(RecurringWords.notBooked(2), '還沒入帳 2 筆');
    expect(RecurringWords.noneToBook, '這個月不用記');
    expect(RecurringWords.daysAhead(3), '3 天後');
    expect(RecurringWords.daysPast(2), '過了 2 天');
    expect(
      RecurringWords.dayFigures(spent: '12,000', income: '50,000'),
      '合計 12,000 · 收入 50,000',
    );
    expect(RecurringWords.dayFigures(spent: '1,200'), '合計 1,200');
    expect(RecurringWords.dayFigures(income: '5'), '收入 5');
    expect(RecurringWords.line('到期', '銀行'), '到期 · 銀行');
    expect(RecurringWords.actOn('入帳', '房租'), '入帳「房租」');
    expect(
      RecurringWords.skipped('已略過', '房租', DateTime.utc(2026, 10, 5)),
      '已略過「房租」10/5',
    );
    expect(RecurringWords.settledCount('已入帳', 3), '已入帳 3 筆');
    expect(RecurringWords.spendingOf('300'), '支出 300');
    expect(RecurringWords.notAsked, '開始記這筆之前，不用記');
  });

  test('the rows and the lists', () {
    expect(RecurringWords.next('11/5'), '下次 11/5');
    expect(RecurringWords.rowLabel('房租', '每月 5 日', ''), '房租，每月 5 日');
    expect(
      RecurringWords.rowLabel('房租', '每月 5 日', '11/5'),
      '房租，每月 5 日，下次 11/5',
    );
    expect(RecurringWords.sideCount(3, '本月', '12,800'), '3 項 · 本月合計 12,800');
    expect(RecurringWords.aYear('144,000'), '一年 144,000');
    expect(RecurringWords.aMonth('12,000'), '每月 12,000');
    expect(RecurringWords.shareOf('90%'), '佔 90%');
    expect(RecurringWords.dueOnMore(2), '2 筆到期');
    expect(RecurringWords.nextOnMore('11/5'), '下一筆 11/5');
  });
}
