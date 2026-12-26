import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/services/name_uses.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/book.dart';

/// What a merge or a delete of a name reaches (A56, G27).
void main() {
  test('every entry on it counts, split, as a fee, or ahead, and its '
      'recurring items', () {
    final ledger = Ledger(
      today: DateTime.utc(2026, 10, 4),
      accounts: const [Account('bank', '銀行', AccountKind.bank, 100000)],
      categories: starterCategories(),
      entries: [
        entry('a', amount: 100, category: '飲食', merchant: '早餐店'),
        Entry(
          id: 'b',
          date: DateTime.utc(2026, 10, 2),
          type: EntryType.expense,
          amount: 300,
          account: 'bank',
          category: '交通',
          parts: const [('交通', 200), ('飲食', 100)],
          tags: const ['旅行'],
        ),
        entry(
          'c',
          amount: 50,
          category: '飲食',
          tags: ['旅行'],
          date: DateTime.utc(2026, 12, 1),
        ),
      ],
      holdings: const [],
      budgets: const [],
      recurring: const [
        Recurring(
          id: 'r',
          name: '便當',
          amount: 90,
          day: 5,
          account: 'bank',
          category: '飲食',
          merchant: '早餐店',
        ),
      ],
    );
    final all = ledger.entries.all;
    final items = ledger.recurring.all;
    expect(usesOf(all, items, category: '飲食'), (entries: 3, recurring: 1));
    expect(usesOf(all, items, category: '交通'), (entries: 1, recurring: 0));
    expect(usesOf(all, items, merchant: '早餐店'), (entries: 1, recurring: 1));
    expect(usesOf(all, items, tag: '旅行'), (entries: 2, recurring: 0));
    expect(usesOf(all, items, tag: '沒用過'), (entries: 0, recurring: 0));
  });
}
