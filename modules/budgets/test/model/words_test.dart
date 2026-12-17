import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model/budget.dart';
import 'package:ledger_budgets/src/model/budget_book.dart';
import 'package:ledger_entries/model/budget_reads.dart';
import 'package:ledger_budgets/src/model/words.dart';

import '../support/fake_book.dart';

void main() {
  test('a book the page reads is one the figures read', () {
    final BudgetBook book = FakeBook(
      entries: [spend('a', 10, month: 9)],
      budgets: const [Budget('飲食', 100)],
    );
    final BudgetSpending spending = book;
    expect(spending.firstDay, DateTime.utc(2026, 9, 2));
    expect(spending.budgetFor('飲食').limit, 100);
    expect(spending.budgetFor('交通').limit, 0);
    expect(spending.parentOf('早餐'), '飲食');
    expect(spending.byId('a')?.amount, 10);
    expect(book.category('無').name, '無');
    expect(book.spendingCategories.map((c) => c.name), ['飲食', '早餐', '交通']);
  });

  test('a budget set and taken away, then put back', () {
    final book = FakeBook();
    book.setBudget('飲食', 100, warning: 90);
    expect((book.budgets.single.limit, book.budgets.single.warning), (100, 90));
    final undo = book.removeBudget('飲食')!;
    expect(book.budgets, isEmpty);
    expect(book.removeBudget('飲食'), isNull);
    undo();
    expect(book.budgets.single.limit, 100);
  });

  test("the module's words", () {
    expect((BudgetWords.title, BudgetWords.notSet), ('預算管理', '還沒設定'));
  });
}
