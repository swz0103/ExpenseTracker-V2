import 'dart:io';

import 'package:ledger_budgets/ledger_budgets.dart';
import 'package:core/foundation_values.dart' show YearMonth;
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:ledger_budgets/testing.dart';
import 'package:expense_tracker/src/app/ledger_budgets.dart';
import 'package:flutter_test/flutter_test.dart';

final _today = DateTime.utc(2026, 10, 4);

Entry _spend(String id, String category, int amount, {int month = 10}) => Entry(
  id: id,
  date: DateTime.utc(2026, month, 2),
  type: EntryType.expense,
  amount: amount,
  account: 'bank',
  category: category,
);

Ledger _book(List<Entry> entries, List<Budget> budgets) => Ledger(
  today: _today,
  accounts: const [Account('bank', '銀行', AccountKind.bank, 0)],
  categories: const [],
  entries: entries,
  holdings: const [],
  budgets: budgets,
  recurring: const [],
);

void main() {
  test('a month sums its spending against the whole budget', () {
    final ledger = _book(
      [_spend('a', '飲食', 300), _spend('b', '交通', 200)],
      [Budget(allSpending, 1000)],
    );
    final month = BudgetMonth.of(
      YearMonth(2026, 10),
      book: LedgerBudgets(ledger),
      service: BudgetService.of(ledger.budgetSpending),
    );
    expect((month.spent, month.total), (500, 1000));
    expect(month.lines, isEmpty);
  });

  test('a category left out and since archived is told as both, and counted '
      'again when it is no longer left out', () {
    final ledger = _book([_spend('a', '交通', 200)], [Budget(allSpending, 1000)])
      ..categoryCommands.addCategory(Category('交通', 'car', 2));
    final book = LedgerBudgets(ledger)..leaveOut({'交通'});
    ledger.categoryCommands.setArchived('交通', archived: true);
    expect(book.spendingCategories.map((c) => c.name), isNot(contains('交通')));
    expect(book.category('交通').archived, isTrue);
    expect(book.outside, {'交通'});
    book.leaveOut(const {});
    expect(book.outside, isEmpty);
    expect(book.category('交通').archived, isTrue);
  });

  test('money put into investments is left out of the whole budget once its '
      'category is, and a buy of shares counted only when asked to', () {
    final ledger = Ledger(
      today: _today,
      accounts: const [Account('bank', '銀行', AccountKind.bank, 90000)],
      categories: [Category('飲食', 'food', 1), Category('投資', 'chartCandle', 2)],
      entries: [
        _spend('a', '飲食', 300),
        _spend('fund', '投資', 5000),
        Entry(
          id: 'buy',
          date: DateTime.utc(2026, 10, 2),
          type: EntryType.buy,
          amount: 9000,
          account: 'bank',
          category: '',
          holding: '2330',
          shares: 10,
          fee: 20,
        ),
      ],
      holdings: const [],
      budgets: const [Budget(allSpending, 1000)],
      recurring: const [],
    );
    final book = LedgerBudgets(ledger);
    final service = book.service;
    expect(service.wholeBudget(2026, 10)?.spent, 5300);
    book.leaveOut({'投資'});
    expect(book.outside, {'投資'});
    expect(service.wholeBudget(2026, 10)?.spent, 300);
    expect(ledger.reportService.expense(2026, 10), 5300);
    // Asked to, the whole budget counts the shares and their fee.
    book.setBudget(allSpending, 20000, investing: true);
    expect(service.wholeBudget(2026, 10)?.spent, 9320);
    expect(ledger.reportService.expense(2026, 10), 5300);
  });

  test('budgets with a limit come the most used first', () {
    final ledger = _book(
      [_spend('a', '飲食', 900), _spend('b', '交通', 100)],
      [Budget('交通', 1000), Budget('飲食', 1000), Budget('居家', 0)],
    );
    final lines = BudgetMonth.of(
      YearMonth(2026, 10),
      book: LedgerBudgets(ledger),
      service: BudgetService.of(ledger.budgetSpending),
    ).lines;
    expect(
      [for (final l in lines) (l.budget.category, l.spent, l.allowance)],
      [('飲食', 900, 1000), ('交通', 100, 1000)],
    );
    expect(lines.first.share, 0.9);
  });

  test('a month with no limit has a share of nothing', () {
    expect(const BudgetLine(Budget('x', 0), 50, 0).share, 0);
  });

  test('投資買進 counts the purchases of the month, none of 過往投資, and '
      'outlasts a category of the same kind', () {
    Entry buy(String id, String account) => Entry(
      id: id,
      date: DateTime.utc(2026, 10, 2),
      type: EntryType.buy,
      amount: 9000,
      fee: 12,
      account: account,
      category: investmentCategory,
      holding: '2330',
      shares: 10,
    );
    final ledger = _book(
      [buy('now', 'bank'), buy('past', pastInvestmentsId)],
      const [Budget(allInvesting, 20000)],
    );
    final month = BudgetMonth.of(
      YearMonth(2026, 10),
      book: LedgerBudgets(ledger),
      service: BudgetService.of(ledger.budgetSpending),
    );
    expect(
      [for (final l in month.lines) (l.budget.category, l.spent, l.allowance)],
      [(allInvesting, 9012, 20000)],
    );
    expect(month.spent, 0);
    // No category may take its name.
    expect(ledger.categories.isNameFree(allInvesting), isFalse);
  });

  test('months run from the first entry to this one', () {
    final ledger = _book([_spend('old', '飲食', 1, month: 8)], const []);
    final months = BudgetMonths(LedgerBudgets(ledger));
    expect(
      (months.first, months.now),
      (YearMonth(2026, 8), YearMonth(2026, 10)),
    );
    expect(months.step(YearMonth(2026, 10), -1), YearMonth(2026, 9));
    expect(months.step(YearMonth(2026, 10), 1), isNull);
    expect(months.step(YearMonth(2026, 8), -1), isNull);
    expect(months.canGoBack(YearMonth(2026, 9)), isTrue);
    expect(months.canGoBack(YearMonth(2026, 8)), isFalse);
    expect(months.covers(YearMonth(2026, 9)), isTrue);
    expect(months.covers(YearMonth(2026, 11)), isFalse);
  });

  test('a budget covers all spending, a tag or a category', () {
    expect(BudgetScope.of(allSpending), BudgetScope.all);
    expect(BudgetScope.of(allInvesting), BudgetScope.investing);
    expect(BudgetScope.of('#旅行'), BudgetScope.tag);
    expect(BudgetScope.of('飲食'), BudgetScope.category);
  });

  test('what counts against a budget this month follows its scope', () {
    final ledger = _book([
      _spend('a', '飲食', 300),
      Entry(
        id: 't',
        date: DateTime.utc(2026, 10, 3),
        type: EntryType.expense,
        amount: 50,
        account: 'bank',
        category: '交通',
        tags: ['旅行'],
      ),
    ], const []);
    final month = BudgetMonth.of(
      YearMonth(2026, 10),
      book: LedgerBudgets(ledger),
      service: BudgetService.of(ledger.budgetSpending),
    );
    expect(month.spentOn(Budget(allSpending, 1)), 350);
    expect(month.spentOn(Budget('飲食', 1)), 300);
    expect(month.spentOn(Budget('#旅行', 1)), 50);
  });

  test('a month before a budget was set lists nothing', () {
    final october = DateTime.utc(2026, 10);
    final ledger = _book(
      [_spend('s', '交通', 4000, month: 9), _spend('o', '交通', 200)],
      [
        Budget('交通', 1000, since: october),
        Budget(allSpending, 3000, since: october),
      ],
    );
    BudgetMonth of(int month) => BudgetMonth.of(
      YearMonth(2026, month),
      book: LedgerBudgets(ledger),
      service: BudgetService.of(ledger.budgetSpending),
    );
    final september = of(9);
    expect((september.spent, september.total), (4000, 0));
    expect(september.status, isNull);
    expect(september.lines, isEmpty);
    final lines = of(10).lines;
    expect([for (final l in lines) (l.spent, l.allowance)], [(200, 1000)]);
  });

  test("a month's lines take that month's limit", () {
    // 交通 had 1,000 in September and has 0 from October.
    final ledger = _book(
      [_spend('s', '交通', 400, month: 9), _spend('o', '交通', 200)],
      [
        Budget(
          '交通',
          0,
          since: DateTime.utc(2026, 9),
          earlier: [BudgetStep(DateTime.utc(2026, 10), 1000)],
        ),
      ],
    );
    BudgetMonth of(int month) => BudgetMonth.of(
      YearMonth(2026, month),
      book: LedgerBudgets(ledger),
      service: BudgetService.of(ledger.budgetSpending),
    );
    expect(
      [for (final l in of(9).lines) (l.budget.category, l.spent, l.allowance)],
      [('交通', 400, 1000)],
    );
    expect(of(10).lines, isEmpty);
  });

  test('the app takes the one service of the ledger, and makes none of '
      'its own', () {
    final ledger = _book(const [], const []);
    expect(
      identical(
        LedgerBudgets(ledger).service,
        ledger.budgetSpending.budgetService,
      ),
      isTrue,
    );
    final made = RegExp(r'\bBudgetService(?:\.of)?\(');
    final found = <String>[];
    // The app's library and every module's, but the accessor's own file:
    // no module makes one of its own either.
    const owner = '../../modules/budgets/lib/src/calc/budget_service.dart';
    final libraries = [
      Directory('lib'),
      for (final module in Directory('../../modules').listSync())
        if (module is Directory && Directory('${module.path}/lib').existsSync())
          Directory('${module.path}/lib'),
    ];
    expect(File(owner).existsSync(), isTrue);
    for (final file in [
      for (final library in libraries) ...library.listSync(recursive: true),
    ]) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      if (file.path == owner) continue;
      for (final (i, line) in file.readAsLinesSync().indexed) {
        if (line.trimLeft().startsWith('//')) continue;
        if (made.hasMatch(line)) found.add('${file.path}:${i + 1}');
      }
    }
    expect(found, isEmpty);
  });

  test('the same book over the same ledger, made anew or not; another '
      'ledger is another book', () {
    final ledger = _book(const [], const []);
    expect(LedgerBudgets(ledger), LedgerBudgets(ledger));
    expect(LedgerBudgets(ledger).hashCode, LedgerBudgets(ledger).hashCode);
    expect(
      LedgerBudgets(ledger),
      isNot(LedgerBudgets(_book(const [], const []))),
    );
  });
}
