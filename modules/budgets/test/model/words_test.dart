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
    for (final (without, investing, counts, apart) in [
      (<String>[], false, '這個月所有支出', ''),
      (<String>[], true, '這個月所有支出和投資買進', ' · 含投資買進'),
      (['投資', '保險'], false, '這個月的支出，不含投資、保險', ' · 不含投資、保險'),
      (['保險'], true, '這個月的支出和投資買進，不含保險', ' · 含投資買進 · 不含保險'),
    ]) {
      expect(
        BudgetWords.wholeCounts(without, withInvesting: investing),
        counts,
      );
      expect(BudgetWords.apart(without, withInvesting: investing), apart);
    }
    expect(BudgetWords.overAllotted('2,000'), '合計比總預算多 2,000');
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
