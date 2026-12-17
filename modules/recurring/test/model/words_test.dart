import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_recurring/src/model/words.dart';

/// The words of 定期交易 as the person reads them, the same as before the
/// module moved them.
void main() {
  test('the month, its cells and its day', () {
    expect(RecurringWords.month(10), '10 月');
    expect(RecurringWords.takenIn(11), '11 月要扣');
    expect(RecurringWords.month(12, year: 2025), '2025 年 12 月');
    expect(RecurringWords.takenIn(12, year: 2025), '2025 年 12 月要扣');
    expect(RecurringWords.opens('已暫停'), '已暫停 ›');
    expect(RecurringWords.unrated(2), '2 項沒有匯率，未計入');
    expect(RecurringWords.dayLabel(10, 5), '10 月 5 日');
    expect(RecurringWords.dayLabel(10, 5, year: 2025), '2025 年 10 月 5 日');
    expect(RecurringWords.daysAhead(3), '3 天後');
    expect(RecurringWords.daysPast(2), '過了 2 天');
    expect(
      RecurringWords.dayFigures('今天', spent: '12,000', income: '50,000'),
      '今天 · 合計 12,000 · 收入 50,000',
    );
    expect(RecurringWords.dayFigures('今天', spent: '1,200'), '今天 · 合計 1,200');
    expect(RecurringWords.dayFigures('今天', income: '5'), '今天 · 收入 5');
    expect(RecurringWords.notAgain('已略過'), '已略過 · 不會再記');
    expect(
      RecurringWords.skipped('已略過', DateTime.utc(2026, 10, 5)),
      '已略過 10/5，可在月曆上恢復',
    );
  });

  test('the rows and the lists', () {
    expect(RecurringWords.next('11/5'), '下次 11/5');
    expect(RecurringWords.rowLabel('房租', '每月 5 日', ''), '房租，每月 5 日');
    expect(
      RecurringWords.rowLabel('房租', '每月 5 日', '11/5'),
      '房租，每月 5 日，下次 11/5',
    );
    expect(RecurringWords.sideCount(3, '12,800'), '3 項 · 本月合計 12,800');
    expect(RecurringWords.aYear('144,000'), '一年 144,000');
    expect(RecurringWords.aMonthAndShare('12,000', '90%'), '每月 12,000 · 佔 90%');
    expect(RecurringWords.monthAverage('13,300'), '平均每月 13,300');
    expect(RecurringWords.dueOnMore(2), '2 筆到期');
    expect(RecurringWords.nextOnMore('11/5'), '下一筆 11/5');
  });
}
