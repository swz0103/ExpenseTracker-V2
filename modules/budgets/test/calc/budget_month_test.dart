import 'package:core/foundation_values.dart' show YearMonth;
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_budgets/src/calc/budget_month.dart';
import 'package:ledger_budgets/src/calc/budget_service.dart' show BudgetLine;
import 'package:ledger_budgets/src/calc/budget_status.dart';
import 'package:ledger_entries/model/budget.dart';

import '../support/fake_book.dart';

BudgetMonth _month(FakeBook book, int month) =>
    BudgetMonth.of(YearMonth(2026, month), book: book, service: book.service);

void main() {
  test('a month sums its spending against the whole budget', () {
    final book = FakeBook(
      entries: [
        spend('a', 300),
        spend('b', 200, category: '交通'),
      ],
      budgets: const [Budget(allSpending, 1000)],
    );
    final month = _month(book, 10);
    expect((month.spent, month.total), (500, 1000));
    expect(month.whole.limit, 1000);
    expect(month.status, const BudgetWithin(500));
    expect(month.lines, isEmpty);
  });

  test('the categories the whole budget leaves out count in the month only '
      'where there is no whole budget', () {
    final entries = [spend('a', 300), spend('b', 200, category: '交通')];
    BudgetMonth month(List<Budget> budgets) => _month(
      FakeBook(entries: entries, budgets: budgets, outside: {'交通'}),
      10,
    );
    expect(month(const [Budget(allSpending, 1000)]).spent, 300);
    expect(month(const []).spent, 500);
  });

  test('a month tells its limits coming to more than the whole budget', () {
    final book = FakeBook(
      budgets: const [Budget(allSpending, 1000), Budget('飲食', 1300)],
    );
    expect(_month(book, 10).overAllotted, 300);
  });

  test('lines come the most used first; one that allows nothing is left '
      'out', () {
    final book = FakeBook(
      entries: [
        spend('a', 900),
        spend('b', 100, category: '交通', tags: ['旅行']),
      ],
      budgets: const [
        Budget('交通', 1000),
        Budget('飲食', 1000),
        Budget('居家', 0),
        Budget('#旅行', 50),
      ],
    );
    final lines = _month(book, 10).lines;
    expect(
      [for (final l in lines) (l.budget.category, l.spent, l.allowance)],
      [('#旅行', 100, 50), ('飲食', 900, 1000), ('交通', 100, 1000)],
    );
    expect(lines[1].share, 0.9);
    expect(lines.first.status, const BudgetOver(50));
    expect(const BudgetLine(Budget('a', 0), 10, 0).share, 0);
  });

  test("a month's lines take that month's limit, from its since on", () {
    final book = FakeBook(
      entries: [
        spend('s', 400, category: '交通', month: 9),
        spend('a', 400, category: '交通', month: 8),
      ],
      budgets: [
        Budget(
          '交通',
          0,
          since: DateTime.utc(2026, 9),
          earlier: [BudgetStep(DateTime.utc(2026, 10), 1000)],
        ),
      ],
    );
    expect(
      [for (final l in _month(book, 9).lines) (l.spent, l.allowance)],
      [(400, 1000)],
    );
    expect(_month(book, 8).lines, isEmpty);
    expect(_month(book, 10).lines, isEmpty);
  });

  test('what counts against a budget this month follows its scope', () {
    final book = FakeBook(
      entries: [
        spend('a', 300, tags: ['旅行']),
        spend('b', 200, category: '交通'),
      ],
    );
    final month = _month(book, 10);
    expect(month.spentOn(const Budget(allSpending, 1)), 500);
    expect(month.spentOn(const Budget('#旅行', 1)), 300);
    expect(month.spentOn(const Budget('交通', 1)), 200);
  });

  test('a budget covers all spending, a tag or a category', () {
    expect(BudgetScope.of(allSpending), BudgetScope.all);
    expect(BudgetScope.of('#旅行'), BudgetScope.tag);
    expect(BudgetScope.of('飲食'), BudgetScope.category);
  });

  test('months run from the first entry to this one', () {
    final months = BudgetMonths(FakeBook(entries: [spend('a', 1, month: 8)]));
    expect(
      (months.now, months.first),
      (YearMonth(2026, 10), YearMonth(2026, 8)),
    );
    expect(months.canGoBack(YearMonth(2026, 9)), isTrue);
    expect(months.canGoBack(YearMonth(2026, 8)), isFalse);
    expect(months.covers(YearMonth(2026, 11)), isFalse);
    expect(months.covers(YearMonth(2026, 7)), isFalse);
    expect(months.step(YearMonth(2026, 9), 1), YearMonth(2026, 10));
    expect(months.step(YearMonth(2026, 10), 1), isNull);
    expect(months.step(YearMonth(2026, 8), -1), isNull);
  });
}
