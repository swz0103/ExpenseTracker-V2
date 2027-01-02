import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/messages/review_messages.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../baseline/baseline_ledger.dart';

/// The names the book's records are under that no category has: each once,
/// with how much is under it, until a category has the name again.
void main() {
  final day1 = day(2026, 10, 1);
  Entry spend(
    String id,
    String category, {
    List<(String, int)> parts = const [],
    String note = '',
  }) => entryOf(
    id,
    day1,
    EntryType.expense,
    100,
    'bank',
    category: category,
    parts: parts,
    note: note,
  );
  Entry transfer(String id, {int fee = 15, String? feeAs}) => Entry(
    id: id,
    date: day1,
    type: EntryType.transfer,
    amount: 1000,
    account: 'bank',
    to: 'cash',
    category: transferCategory,
    fee: fee,
    feeAs: feeAs,
  );

  Ledger book({
    List<Entry> entries = const [],
    List<Budget> budgets = const [],
    List<Recurring> recurring = const [],
    List<Category> more = const [],
  }) => ledgerOf(
    today: day(2026, 10, 4),
    accounts: const [
      Account('bank', '銀行', AccountKind.bank, 0),
      Account('cash', '現金', AccountKind.cash, 0),
    ],
    categories: [
      Category('飲食', 'food', 1),
      Category('薪水', 'salary', 2, income: true),
      Category('舊的', 'other', 3, archived: true),
      ...more,
    ],
    entries: entries,
    budgets: budgets,
    recurring: recurring,
  );

  List<LooseCategory> loose(Ledger l) => looseCategoriesOf(
    used: l.review.namesUsed,
    categories: l.categories.all,
    recurring: l.recurring.all,
    budgets: l.budgets.all,
  );
  List<String> found(Ledger l) => [
    for (final c in loose(l))
      '${ReviewMessages.looseTitle(c)}${ReviewMessages.looseUses(c)}',
  ];

  test('a book whose every name is a category\'s has none', () {
    final l = book(
      entries: [
        spend('a', '飲食'),
        spend('b', '舊的'),
        spend('none', ''),
        transfer('free', fee: 0),
        transfer('fee', feeAs: '飲食'),
        entryOf('pay', day1, EntryType.income, 9, 'bank', category: '薪水'),
        entryOf(
          'buy',
          day1,
          EntryType.buy,
          9,
          'bank',
          category: investmentCategory,
          holding: '0050',
          shares: 1,
        ),
        // An adjustment is counted under no category.
        spend('adjust', feeCategory, note: reconcileNote),
      ],
      budgets: const [
        Budget('飲食', 1),
        Budget(allSpending, 1),
        Budget(allInvesting, 1),
        Budget('#旅行', 1),
      ],
    );
    expect(found(l), isEmpty);
  });

  test('each name is told once, with the entries, fees, recurring items, '
      'budget and subcategories under it', () {
    final l = book(
      entries: [
        spend('a', '寵物'),
        spend('split', '飲食', parts: const [('飲食', 40), ('寵物', 60)]),
        transfer('t1'),
        transfer('t2', feeAs: '寵物'),
        entryOf('in', day1, EntryType.income, 9, 'bank', category: '獎金'),
      ],
      budgets: const [Budget('寵物', 500)],
      recurring: const [
        Recurring(
          id: 'r',
          name: '飼料',
          amount: 1,
          day: 1,
          account: 'bank',
          category: '寵物',
        ),
      ],
      more: [Category('貓', 'pet', 4, parent: '寵物')],
    );
    expect(found(l), [
      '支出分類「其他支出」用在 1 筆手續費',
      '支出分類「寵物」用在 2 筆紀錄、1 筆手續費、1 筆定期交易、預算、1 個子分類',
      '收入分類「獎金」用在 1 筆紀錄',
    ]);
  });

  test('one with any spending under it is spending\'s', () {
    final l = book(
      entries: [
        entryOf('in', day1, EntryType.income, 9, 'bank', category: '雜'),
        spend('out', '雜'),
      ],
    );
    expect(loose(l).single.income, isFalse);
  });

  test('the id of a category set aside is no name to make', () {
    const id = '01a2d1f6-7054-7cf1-bdb5-2f2f44161c46';
    final l = book(entries: [spend('a', id)], budgets: const [Budget(id, 1)]);
    expect(found(l), isEmpty);
  });

  test('a category of the name takes all of it', () {
    final l = book(
      entries: [
        spend('a', '寵物'),
        transfer('t', feeAs: '寵物'),
      ],
      budgets: const [Budget('寵物', 500)],
    );
    expect(loose(l), hasLength(1));
    l.categoryCommands.addCategory(Category('寵物', 'pet', 5));
    expect(loose(l), isEmpty);
    l.entryCommands.add(spend('b', '鳥'));
    expect(found(l), ['支出分類「鳥」用在 1 筆紀錄']);
  });
}
