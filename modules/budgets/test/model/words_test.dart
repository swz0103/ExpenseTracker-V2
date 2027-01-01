import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_budgets/src/model/words.dart';
import 'package:ledger_entries/model/budget.dart';

void main() {
  test("the module's words", () {
    expect((BudgetWords.title, BudgetWords.notSet), ('預算管理', '還沒設定'));
    expect(BudgetWords.monthName(11), '11 月');
    expect(BudgetWords.monthOf(11, current: true), '本月');
    expect(BudgetWords.savedOrOver('300', saved: true), '省 300');
    expect(BudgetWords.savedOrOver('300', saved: false), '超 300');
    expect(BudgetWords.without(['投資']), ' · 不含投資');
    expect(BudgetWords.spendingBut(['投資', '保險']), '這個月的支出，不含投資、保險');
    expect(BudgetWords.leftOut(['投資', '保險', '稅']), '投資等 3 類');
    expect(
      [
        for (final key in [allSpending, allInvesting, '飲食', '#旅行'])
          BudgetWords.nameOf(key),
      ],
      ['總預算', '投資買進', '飲食', '#旅行'],
    );
  });
}
