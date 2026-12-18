import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_budgets/src/model/words.dart';

void main() {
  test("the module's words", () {
    expect((BudgetWords.title, BudgetWords.notSet), ('預算管理', '還沒設定'));
    expect(BudgetWords.monthName(11), '11 月');
    expect(BudgetWords.monthOf(11, current: true), '本月');
    expect(BudgetWords.savedOrOver('300', saved: true), '省 300');
    expect(BudgetWords.savedOrOver('300', saved: false), '超 300');
  });
}
