// Merging categories: the budget goes along, the subcategories
// follow, and the command itself refuses a merge no form should offer.
import 'package:ledger_budgets/ledger_budgets.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../baseline/baseline_ledger.dart';

void main() {
  Ledger book({List<Budget> budgets = const []}) => ledgerOf(
    today: day(2026, 10, 4),
    categories: [
      Category('飲食', 'food', 0xFF111111),
      Category('交通', 'car', 0xFF222222),
      Category('早餐', 'food', 0xFF555555, parent: '飲食'),
      Category('薪水', 'salary', 0xFF333333, income: true),
      Category('舊分類', 'other', 0xFF444444, archived: true),
    ],
    budgets: budgets,
    entries: [
      entryOf(
        'x',
        day(2026, 10, 1),
        EntryType.expense,
        300,
        'bank',
        category: '飲食',
      ),
    ],
  );

  test('the categories left out of the whole budget are those named, and '
      'stay so renamed, archived or dragged', () {
    final l = book();
    l.categoryCommands.leaveOutOfBudget({'交通', '薪水'});
    Set<String> outside() => l.budgetSpending.outside;
    expect(outside(), {'交通'}, reason: 'an income is in no budget');
    final revision = l.revision;
    l.categoryCommands.leaveOutOfBudget({'交通'});
    expect(l.revision, revision, reason: 'nothing changed');
    l.categoryCommands
      ..updateCategory('交通', l.category('交通').copyWith(name: '投資'))
      ..placeCategories(['投資', '飲食'])
      ..setArchived('投資', archived: true);
    expect(outside(), {'投資'});
    l.categoryCommands.leaveOutOfBudget(const {});
    expect(outside(), isEmpty);
  });

  group('a merge', () {
    test('moves the budget when the target has none', () {
      final l = book(budgets: const [Budget('飲食', 5000)]);
      expect(l.categoryCommands.mergeCategory('飲食', '交通'), isA<Merged>());
      expect(l.budgets.forCategory('交通').limit, 5000);
      expect(l.budgets.all.any((b) => b.category == '飲食'), isFalse);
      expect(l.entries.byId('x')!.category, '交通');
    });

    test('adds the limits when both have one, the target\'s settings kept', () {
      final l = book(
        budgets: const [
          Budget('飲食', 5000),
          Budget('交通', 2000, warning: 90, carry: true),
        ],
      );
      l.categoryCommands.mergeCategory('飲食', '交通');
      final b = l.budgets.forCategory('交通');
      // 5000 + 2000 = 7000.
      expect((b.limit, b.warning, b.carry), (7000, 90, true));
    });

    test('a subcategory merged into its own parent adds no limit', () {
      final l = book(budgets: const [Budget('飲食', 5000), Budget('早餐', 1500)]);
      expect(l.categoryCommands.mergeCategory('早餐', '飲食'), isA<Merged>());
      // 飲食's 5000 already counted 早餐's spending: still 5000.
      expect(l.budgets.forCategory('飲食').limit, 5000);
      expect(l.budgets.all.any((b) => b.category == '早餐'), isFalse);
    });

    test('the merged budget starts with the earlier of the two', () {
      final l = book(
        budgets: [
          Budget('飲食', 5000, since: day(2026, 3, 1)),
          Budget('交通', 2000, since: day(2026, 7, 1)),
        ],
      );
      l.categoryCommands.mergeCategory('飲食', '交通');
      expect(l.budgets.forCategory('交通').since, day(2026, 3, 1));
      // One with no start counts from the first month: none is earlier.
      final open = book(
        budgets: [
          const Budget('飲食', 5000),
          Budget('交通', 2000, since: day(2026, 7, 1)),
        ],
      );
      open.categoryCommands.mergeCategory('飲食', '交通');
      expect(open.budgets.forCategory('交通').since, isNull);
    });

    test('each month keeps the sum of the two limits of then', () {
      final l = book(
        budgets: [
          // 交通: 1,000 until 11/2026, 2,000 since.
          Budget(
            '交通',
            2000,
            since: day(2026, 1, 1),
            earlier: [BudgetStep(day(2026, 11, 1), 1000)],
          ),
          // 飲食: 300 until 9/2026, 500 since; counted from 3/2026.
          Budget(
            '飲食',
            500,
            since: day(2026, 3, 1),
            earlier: [BudgetStep(day(2026, 9, 1), 300)],
          ),
        ],
      );
      l.categoryCommands.mergeCategory('飲食', '交通');
      final b = l.budgets.forCategory('交通');
      expect(
        [
          for (final m in [1, 2, 3, 8, 9, 10, 11, 12]) b.limitIn(2026, m),
        ],
        [1000, 1000, 1300, 1300, 1500, 1500, 2500, 2500],
      );
      expect(b.limit, 2500);
      expect(b.since, day(2026, 1, 1));
    });

    test('puts the subcategories under the target', () {
      final l = book();
      l.categoryCommands.mergeCategory('飲食', '交通');
      expect(l.category('早餐').parent, '交通');
    });
  });

  group('the command refuses, changing nothing', () {
    for (final (into, reason) in [
      ('薪水', MergeRefusal.otherSide),
      ('不存在', MergeRefusal.missing),
      ('舊分類', MergeRefusal.archived),
      ('飲食', MergeRefusal.same),
      ('早餐', MergeRefusal.intoOwnSubcategory),
    ]) {
      test('飲食 into $into: ${reason.name}', () {
        final l = book(budgets: const [Budget('飲食', 5000)]);
        final result = l.categoryCommands.mergeCategory('飲食', into);
        expect((result as MergeRefused).reason, reason);
        expect(l.entries.byId('x')!.category, '飲食');
        expect(l.budgets.forCategory('飲食').limit, 5000);
        expect(l.categories.all.any((c) => c.name == '飲食'), isTrue);
      });
    }
  });

  group('an undo', () {
    test('puts a merge back: category, place, budgets, subcategories, '
        'entries', () {
      final l = book(budgets: const [Budget('飲食', 5000), Budget('交通', 2000)]);
      final names = [for (final c in l.categories.all) c.name];
      final merged = l.categoryCommands.mergeCategory('飲食', '交通');
      expect(l.budgets.forCategory('交通').limit, 7000);
      (merged as Merged).undo();
      expect([for (final c in l.categories.all) c.name], names);
      expect(l.category('早餐').parent, '飲食');
      expect(l.entries.byId('x')!.category, '飲食');
      expect(
        [for (final b in l.budgets.all) (b.category, b.limit)],
        [('飲食', 5000), ('交通', 2000)],
      );
    });

    test('leaves a budget set again since as it is', () {
      final l = book(budgets: const [Budget('飲食', 5000), Budget('交通', 2000)]);
      final merged = l.categoryCommands.mergeCategory('飲食', '交通');
      l.budgetCommands.setBudget('交通', 9000);
      (merged as Merged).undo();
      // 飲食 is as the merge left it (none), so it comes back; 交通 was
      // set since, so it keeps 9000 instead of going back to 2000.
      expect(
        [for (final b in l.budgets.all) (b.category, b.limit)],
        [('飲食', 5000), ('交通', 9000)],
      );
    });

    test('leaves a budget taken away since as it is', () {
      final l = book(budgets: const [Budget('飲食', 5000)]);
      final merged = l.categoryCommands.mergeCategory('飲食', '交通');
      l.budgetCommands.removeBudget('交通');
      (merged as Merged).undo();
      // The 交通 budget the merge made is gone already; 飲食's came back.
      expect(
        [for (final b in l.budgets.all) (b.category, b.limit)],
        [('飲食', 5000)],
      );
    });

    test('leaves an entry changed again since as it is', () {
      final l = book();
      final merged = l.categoryCommands.mergeCategory('飲食', '交通');
      final moved = l.entries.byId('x')!;
      l.entryCommands.replace(moved.withLabels(merchant: '全聯'));
      (merged as Merged).undo();
      expect(l.entries.byId('x')!.category, '交通');
      expect(l.categories.all.any((c) => c.name == '飲食'), isTrue);
    });

    test('puts back a name merged into the same one in other capitals, which '
        'an older book can have', () {
      final l = ledgerOf(
        today: day(2026, 10, 4),
        categories: [
          Category('CoffeeT', 'food', 0xFF111111),
          Category('coffeet', 'food', 0xFF222222),
        ],
        entries: [
          entryOf(
            'x',
            day(2026, 10, 1),
            EntryType.expense,
            300,
            'bank',
            category: 'coffeet',
          ),
        ],
      );
      final merged =
          l.categoryCommands.mergeCategory('coffeet', 'CoffeeT') as Merged;
      expect(l.entries.byId('x')!.category, 'CoffeeT');
      merged.undo();
      expect(l.entries.byId('x')!.category, 'coffeet');
      expect([for (final c in l.categories.all) c.name], contains('coffeet'));
    });

    test('does nothing once the name is a category again', () {
      final l = book();
      final merged = l.categoryCommands.mergeCategory('飲食', '交通');
      l.categoryCommands.addCategory(Category('飲食', 'food', 0xFF999999));
      (merged as Merged).undo();
      expect(l.entries.byId('x')!.category, '交通');
      expect(l.categories.all.where((c) => c.name == '飲食'), hasLength(1));
    });

    test('puts it under its parent as that is called now, and keeps what '
        'was changed since of those under it', () {
      final l = book();
      l.categoryCommands.updateCategory(
        '飲食',
        l.category('飲食').copyWith(parent: '交通'),
      );
      l.categoryCommands.addCategory(Category('居家', 'home', 0xFF666666));
      final undo = l.categoryCommands.mergeCategory('飲食', '居家') as Merged;
      l.categoryCommands
        ..updateCategory('交通', l.category('交通').copyWith(name: '通勤'))
        ..updateCategory('居家', l.category('居家').copyWith(name: '家裡'))
        ..updateCategory('早餐', l.category('早餐').copyWith(name: '早點'));
      undo.undo();
      expect(l.category('飲食').parent, '通勤');
      expect(l.category('早點').parent, '飲食');
      expect(l.category('早餐').id, '', reason: 'its new name kept');
    });

    test('leaves one put elsewhere since, and a parent that is now under '
        'it stays where it is', () {
      final l = book();
      l.categoryCommands.updateCategory(
        '飲食',
        l.category('飲食').copyWith(parent: '交通'),
      );
      l.categoryCommands
        ..addCategory(Category('居家', 'home', 0xFF666666))
        ..addCategory(Category('宵夜', 'food', 0xFF777777, parent: '飲食'));
      final undo = l.categoryCommands.mergeCategory('飲食', '居家') as Merged;
      l.categoryCommands
        ..updateCategory('宵夜', l.category('宵夜').copyWith(clearParent: true))
        ..updateCategory('交通', l.category('交通').copyWith(parent: '早餐'));
      undo.undo();
      expect(l.category('宵夜').parent, isNull);
      expect(l.category('早餐').parent, '飲食');
      expect(l.category('交通').parent, '早餐');
      // Under 交通 again, the three would be each other's parents.
      expect(l.category('飲食').parent, isNull);
    });

    test('keeps what was changed since of a recurring item', () {
      final l = book();
      l.recurringCommands.saveRecurring(
        Recurring(
          id: 'r',
          name: '便當',
          amount: 90,
          day: 1,
          account: 'bank',
          category: '飲食',
        ),
      );
      final undo = l.categoryCommands.mergeCategory('飲食', '交通') as Merged;
      l.recurringCommands.saveRecurring(
        l.recurring.byId('r')!.copyWith(amount: 95),
      );
      undo.undo();
      final item = l.recurring.byId('r')!;
      expect((item.category, item.amount), ('飲食', 95));
    });

    test('brings an archived category back, and archives it again', () {
      final l = book();
      final undo = l.categoryCommands.setArchived('交通', archived: true)!;
      expect(l.category('交通').archived, isTrue);
      expect(l.categoryCommands.setArchived('交通', archived: true), isNull);
      expect(l.categoryCommands.setArchived('沒有', archived: true), isNull);
      undo();
      expect(l.category('交通').archived, isFalse);
    });
  });

  test("a child merged into its parent keeps the parent's start and "
      'allowance', () {
    Entry breakfast(String id, int month, int amount) => entryOf(
      id,
      day(2026, month, 5),
      EntryType.expense,
      amount,
      'bank',
      category: '早餐',
    );
    final l = ledgerOf(
      today: day(2026, 12, 2),
      categories: [
        Category('飲食', 'food', 0xFF111111),
        Category('早餐', 'food', 0xFF555555, parent: '飲食'),
      ],
      entries: [breakfast('a', 8, 900), breakfast('n', 11, 200)],
      budgets: [
        Budget('飲食', 5000, carry: true, since: day(2026, 12, 1)),
        Budget('早餐', 1000, since: day(2026, 6, 1)),
      ],
    );
    final s = BudgetService.of(l.budgetSpending);
    expect(s.allowance(l.budgets.forCategory('飲食'), 2026, 12), 5000);
    expect(l.categoryCommands.mergeCategory('早餐', '飲食'), isA<Merged>());
    final b = l.budgets.forCategory('飲食');
    expect((b.since, b.limit), (day(2026, 12, 1), 5000));
    expect(s.allowance(b, 2026, 12), 5000);
    // August is before 飲食 began: nothing allowed, no line.
    expect(s.allowance(b, 2026, 8), 0);
  });

  group('an adjustment a book kept before its mark counts as neither '
      'spending nor income', () {
    Ledger old() => ledgerOf(
      today: day(2026, 10, 4),
      categories: [
        Category(feeCategory, 'other', 0xFF111111),
        Category(otherIncomeCategory, 'income', 0xFF222222, income: true),
        Category('飲食', 'food', 0xFF333333),
      ],
      entries: [
        entryOf(
          'out',
          day(2026, 10, 1),
          EntryType.expense,
          5000,
          'bank',
          category: feeCategory,
          note: reconcileNote,
        ),
        entryOf(
          'in',
          day(2026, 10, 2),
          EntryType.income,
          7000,
          'bank',
          category: otherIncomeCategory,
          note: reconcileNote,
        ),
      ],
    );
    (int, int) sums(Ledger l) =>
        (l.reportService.expense(2026, 10), l.reportService.income(2026, 10));

    test('after its category is renamed, as the store then keeps it', () {
      final l = old();
      expect(sums(l), (0, 0));
      for (final (from, to) in [
        (feeCategory, '雜項'),
        (otherIncomeCategory, '雜收'),
      ]) {
        l.categoryCommands.updateCategory(
          from,
          l.category(from).copyWith(name: to),
        );
      }
      expect(sums(l), (0, 0));
      expect(
        [for (final e in l.entries.all) (e.category, e.mark)],
        [('雜項', EntryMark.reconciliation), ('雜收', EntryMark.reconciliation)],
      );
    });

    test('after its category is merged into another, and the merge undone', () {
      final l = old();
      final merged =
          l.categoryCommands.mergeCategory(feeCategory, '飲食') as Merged;
      expect(l.entries.byId('out')!.category, '飲食');
      expect(sums(l), (0, 0));
      merged.undo();
      expect(l.entries.byId('out')!.category, feeCategory);
      expect(sums(l), (0, 0));
    });

    test('after many are put under another category', () {
      final l = old();
      l.entryCommands.recategorize([l.entries.byId('out')!], '飲食');
      expect(sums(l), (0, 0));
    });
  });
}
