import 'package:expense_tracker/src/core/design_system/keys.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/reports/ui/report_blocks.dart'
    show CategoryBlock;
import 'package:flutter_test/flutter_test.dart';

import '../../../support/places.dart';
import '../../../support/seeded_book.dart' show emptyBook;

/// 財務報表's percents, each rounded to a whole percent (review 16:
/// percent call sites): the biggest category's share of spending, and
/// what was kept as a share of income in the year's summary.
void main() {
  // Today 2026-10-31, the report opens on the year 2026: 50,000 earned,
  // 3,000 on 飲食 and 1,000 on 交通 spent.
  Ledger book() {
    final ledger = emptyBook();
    for (final (id, type, amount, category) in [
      ('pay', EntryType.income, 50000, '薪水'),
      ('food', EntryType.expense, 3000, '飲食'),
      ('bus', EntryType.expense, 1000, '交通'),
    ]) {
      ledger.entryCommands.add(
        Entry(
          id: id,
          date: DateTime.utc(2026, 10, 3),
          type: type,
          amount: amount,
          account: 'bank',
          category: category,
        ),
      );
    }
    return ledger;
  }

  testWidgets('分類 heads with the biggest category and its share', (
    tester,
  ) async {
    await show(tester, 360, 1, height: 1200, book: book());
    await go(tester, ['更多', '財務報表', '分類']);
    // 3,000 of 4,000 spent = 75%.
    expect(find.text('最大分類 飲食 75%'), findsOneWidget);
  });

  testWidgets('the year\'s 存下 is said as a share of income', (tester) async {
    await show(tester, 360, 1, height: 1200, book: book());
    await go(tester, ['更多', '財務報表', '習慣']);
    // 50,000 − 4,000 = 46,000 kept; 46,000 / 50,000 = 92%.
    expect(find.textContaining('（收入的 92%）'), findsOneWidget);
  });

  testWidgets('the block gathering the smallest categories, 其他, does not '
      'open; a category\'s block does (review 16)', (tester) async {
    final ledger = emptyBook();
    for (final (id, amount, category) in [
      ('food', 900000, '飲食'),
      ('bus', 10, '交通'),
      ('shop', 10, '購物'),
      ('fun', 10, '娛樂'),
    ]) {
      ledger.entryCommands.add(
        Entry(
          id: id,
          date: DateTime.utc(2026, 10, 3),
          type: EntryType.expense,
          amount: amount,
          account: 'card',
          category: category,
        ),
      );
    }
    await show(tester, 360, 1, height: 1200, book: ledger);
    await go(tester, ['更多', '財務報表', '分類']);
    // 10 of 900,030 is too small a block to name: the three together.
    final rest = find.byWidgetPredicate(
      (w) => w is CategoryBlock && w.category.name == '其他',
    );
    expect(rest, findsOneWidget);
    expect(tester.widget<CategoryBlock>(rest).onTap, isNull);
    final food = find.byWidgetPredicate(
      (w) => w is CategoryBlock && w.category.name == '飲食',
    );
    expect(tester.widget<CategoryBlock>(food).onTap, isNotNull);
  });

  testWidgets('a category its refunds took below nothing gets no block; it '
      'is listed under the blocks, whose shares add up (review 48 #1)', (
    tester,
  ) async {
    final ledger = emptyBook();
    for (final entry in [
      Entry(
        id: 'old',
        date: DateTime.utc(2025, 12, 20),
        type: EntryType.expense,
        amount: 5000,
        account: 'bank',
        category: '飲食',
      ),
      Entry(
        id: 'back',
        date: DateTime.utc(2026, 10, 3),
        type: EntryType.income,
        amount: 1000,
        account: 'bank',
        category: '飲食',
        refundOf: 'old',
      ),
      Entry(
        id: 'bus',
        date: DateTime.utc(2026, 10, 4),
        type: EntryType.expense,
        amount: 3000,
        account: 'bank',
        category: '交通',
      ),
    ]) {
      ledger.entryCommands.add(entry);
    }
    await show(tester, 360, 1, height: 1200, book: ledger);
    await go(tester, ['更多', '財務報表', '分類']);
    // 2026: 交通 3,000, 飲食 −1,000 (a refund of a 2025 purchase). The
    // one block is 3,000 of the 3,000 the blocks spent: 100%, not
    // 3,000 / 2,000 = 150%.
    expect(find.text('最大分類 交通 100%'), findsOneWidget);
    expect(find.textContaining('150%'), findsNothing);
    expect(
      find.byWidgetPredicate(
        (w) => w is CategoryBlock && w.category.name == '飲食',
      ),
      findsNothing,
    );
    expect(find.byKey(Keys.reportRefunded('飲食')), findsOneWidget);
    expect(find.text('飲食 退款 −1,000'), findsOneWidget);
  });
}
