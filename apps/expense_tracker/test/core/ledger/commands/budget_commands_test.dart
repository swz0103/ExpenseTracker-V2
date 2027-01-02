import 'package:ledger_budgets/ledger_budgets.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../baseline/baseline_ledger.dart';

/// A budget taken away is told with 復原, which puts it back as it
/// was, where it stood.
void main() {
  Ledger book() => ledgerOf(
    today: day(2026, 10, 4),
    budgets: [
      const Budget('飲食', 5000),
      Budget('交通', 2000, warning: 90, carry: true, since: day(2026, 3, 1)),
      const Budget('#家用', 800),
    ],
  );

  test('the undo puts the budget back as it was, in its place', () {
    final l = book();
    final undo = l.budgetCommands.removeBudget('交通')!;
    expect([for (final b in l.budgets.all) b.category], ['飲食', '#家用']);
    undo();
    expect([for (final b in l.budgets.all) b.category], ['飲食', '交通', '#家用']);
    final back = l.budgets.forCategory('交通');
    expect(
      (back.limit, back.warning, back.carry, back.since),
      (2000, 90, true, day(2026, 3, 1)),
    );
  });

  test('the undo puts it on the category as it is called now, or the one it '
      'was merged into, unless that has a budget', () {
    for (final (change, budgets) in <(void Function(Ledger), List<String>)>[
      (
        (l) => l.categoryCommands.updateCategory(
          '交通',
          l.category('交通').copyWith(name: '通勤'),
        ),
        ['飲食 5000', '通勤 2000', '#家用 800'],
      ),
      (
        (l) {
          l.categoryCommands.mergeCategory('交通', '旅行');
          l.categoryCommands.updateCategory(
            '旅行',
            l.category('旅行').copyWith(name: '出門'),
          );
        },
        ['飲食 5000', '出門 2000', '#家用 800'],
      ),
      (
        (l) => l.categoryCommands.mergeCategory('交通', '飲食'),
        ['飲食 5000', '#家用 800'],
      ),
      (
        (l) => (l.categoryCommands.mergeCategory('交通', '旅行') as Merged).undo(),
        ['飲食 5000', '交通 2000', '#家用 800'],
      ),
    ]) {
      final l = ledgerOf(
        today: day(2026, 10, 4),
        categories: [
          for (final name in ['飲食', '交通', '旅行']) Category(name, 'other', 1),
        ],
        budgets: const [
          Budget('飲食', 5000),
          Budget('交通', 2000),
          Budget('#家用', 800),
        ],
      );
      final undo = l.budgetCommands.removeBudget('交通')!;
      change(l);
      undo();
      expect([
        for (final b in l.budgets.all) '${b.category} ${b.limit}',
      ], budgets);
    }
  });

  test('whether the whole budget counts 投資買進 stays until set again', () {
    final l = book();
    bool counted() => l.budgets.forCategory(allSpending).investing;
    l.budgetCommands.setBudget(allSpending, 30000);
    expect(counted(), isFalse);
    l.budgetCommands.setBudget(allSpending, 30000, investing: true);
    expect(counted(), isTrue);
    l.budgetCommands.setBudget(allSpending, 20000, warning: 90);
    expect(counted(), isTrue);
    l.budgetCommands.setBudget(allSpending, 20000, investing: false);
    expect(counted(), isFalse);
  });

  test('the undo leaves a budget set on it since as it is', () {
    final l = book();
    final undo = l.budgetCommands.removeBudget('交通')!;
    l.budgetCommands.setBudget('交通', 5000);
    undo();
    expect(
      [for (final b in l.budgets.all) (b.category, b.limit)],
      [('飲食', 5000), ('#家用', 800), ('交通', 5000)],
    );
  });

  group('a new limit counts from the month it is set', () {
    test('the months before keep theirs; changed again the same month, '
        'no second step', () {
      var now = day(2026, 10, 4);
      final l = ledgerOf(today: now, clock: () => now);
      l.budgetCommands.setBudget('飲食', 5000);
      expect(l.budgets.forCategory('飲食').earlier, isEmpty);
      now = day(2026, 12, 10);
      l.checkDay();
      l.budgetCommands.setBudget('飲食', 8000);
      l.budgetCommands.setBudget('飲食', 9000);
      final b = l.budgets.forCategory('飲食');
      expect(b.earlier, [BudgetStep(day(2026, 12, 1), 5000)]);
      // October and November 5,000; December on 9,000.
      expect(
        [
          for (final m in [10, 11, 12]) b.limitIn(2026, m),
        ],
        [5000, 5000, 9000],
      );
      expect(b.limitIn(2027, 3), 9000);
      // March 2027: a third limit; the steps before stay.
      now = day(2027, 3, 2);
      l.checkDay();
      l.budgetCommands.setBudget('飲食', 7000);
      expect(l.budgets.forCategory('飲食').earlier, [
        BudgetStep(day(2026, 12, 1), 5000),
        BudgetStep(day(2027, 3, 1), 9000),
      ]);
    });

    test('a budget set this month, the same limit or only the warning '
        'changed, leaves no step', () {
      var now = day(2026, 10, 4);
      final l = ledgerOf(today: now, clock: () => now);
      l.budgetCommands.setBudget('飲食', 5000);
      l.budgetCommands.setBudget('飲食', 6000);
      expect(l.budgets.forCategory('飲食').earlier, isEmpty);
      now = day(2026, 11, 4);
      l.checkDay();
      l.budgetCommands.setBudget('飲食', 6000, warning: 90);
      expect(l.budgets.forCategory('飲食').earlier, isEmpty);
    });
  });

  test('nothing to take away gives no undo', () {
    expect(book().budgetCommands.removeBudget('娛樂'), isNull);
  });

  test('a limit of 0 is a step like any other', () {
    var now = day(2026, 10, 4);
    final l = ledgerOf(today: now, clock: () => now);
    l.budgetCommands.setBudget('飲食', 5000);
    now = day(2026, 11, 4);
    l.checkDay();
    l.budgetCommands.setBudget('飲食', 0);
    now = day(2026, 12, 4);
    l.checkDay();
    l.budgetCommands.setBudget('飲食', 3000);
    final b = l.budgets.forCategory('飲食');
    expect(b.earlier, [
      BudgetStep(day(2026, 11, 1), 5000),
      BudgetStep(day(2026, 12, 1), 0),
    ]);
    // October 5,000, November nothing, December on 3,000.
    expect(
      [
        for (final m in [10, 11, 12]) b.limitIn(2026, m),
      ],
      [5000, 0, 3000],
    );
  });

  test('a budget kept without a start keeps none when its share is '
      'changed', () {
    Entry food(String id, int month, int amount) => entryOf(
      id,
      day(2026, month, 5),
      EntryType.expense,
      amount,
      'bank',
      category: '飲食',
    );
    final l = ledgerOf(
      today: day(2026, 12, 2),
      entries: [food('o', 10, 1500), food('n', 11, 300)],
      budgets: const [Budget('飲食', 1000, carry: true)],
    );
    int allowance(int month) =>
        BudgetService.of(l.budgetSpending)
            .allowance(l.budgets.forCategory('飲食'), 2026, month);
    expect([allowance(10), allowance(11), allowance(12)], [2000, 1000, 1700]);
    l.budgetCommands.setBudget('飲食', 1000, warning: 90);
    final b = l.budgets.forCategory('飲食');
    expect((b.since, b.warning), (null, 90));
    // November's 700 still carried in; October and November still shown.
    expect([allowance(10), allowance(11), allowance(12)], [2000, 1000, 1700]);
    // A new budget starts this month.
    l.budgetCommands.setBudget('交通', 500);
    expect(l.budgets.forCategory('交通').since, day(2026, 12, 1));
  });

  test('a carry turned on or off counts from this month, and turned back in '
      'it leaves no turn', () {
    final l = ledgerOf(
      today: day(2026, 12, 2),
      budgets: const [Budget('飲食', 1000)],
    );
    Budget kept() => l.budgets.forCategory('飲食');
    l.budgetCommands.setBudget('飲食', 1000, carry: true);
    expect(kept().carryTurns, [day(2026, 12, 1)]);
    expect(
      [kept().carriesIn(2026, 11), kept().carriesIn(2026, 12)],
      [false, true],
    );
    // Another change keeps it.
    l.budgetCommands.setBudget('飲食', 2000);
    expect(kept().carryTurns, [day(2026, 12, 1)]);
    l.budgetCommands.setBudget('飲食', 2000, carry: false);
    expect([kept().carry, kept().carryTurns], [false, isEmpty]);
    // One made this month never was without it.
    l.budgetCommands.setBudget('交通', 500);
    l.budgetCommands.setBudget('交通', 500, carry: true);
    expect(l.budgets.forCategory('交通').carryTurns, isEmpty);
  });
}
