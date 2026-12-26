import 'package:design/charts/bubble_chart.dart';
import 'package:design/keys.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/places.dart';
import '../../support/seeded_book.dart' show emptyBook;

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

  Iterable<Bubble> bubbles(WidgetTester tester) =>
      tester.widget<BubbleChart>(find.byType(BubbleChart)).bubbles;

  testWidgets('分類 has the biggest category first, with its share', (
    tester,
  ) async {
    await show(tester, 360, 1, height: 1200, book: book());
    await go(tester, ['更多', '財務報表', '分類']);
    // 3,000 of 4,000 spent = 75%.
    expect(bubbles(tester).first.label, '飲食 75%');
  });

  testWidgets('the year\'s 存下 is said as a share of income', (tester) async {
    await show(tester, 360, 1, height: 1200, book: book());
    await go(tester, ['更多', '財務報表', '習慣']);
    // 50,000 − 4,000 = 46,000 kept; 46,000 / 50,000 = 92%.
    expect(find.textContaining('92%'), findsOneWidget);
  });

  testWidgets('the bubble gathering the smallest categories, 其他, does not '
      'open; a category\'s does (review 16)', (tester) async {
    final ledger = emptyBook();
    for (final (id, amount, category) in [
      ('food', 900000, '飲食'),
      for (final (i, name) in [
        '交通',
        '購物',
        '娛樂',
        '醫療',
        '房租',
        '水電',
        '日用品',
        '旅遊',
      ].indexed)
        ('small$i', 10, name),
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
    final rest = bubbles(tester).last;
    expect(rest.label, '其他 0%');
    expect(rest.onTap, isNull);
    final food = bubbles(tester).first;
    expect(food.label, '飲食 100%');
    expect(food.onTap, isNotNull);
  });

  testWidgets('a category its refunds took below nothing gets no bubble; it '
      'is listed under them, whose shares add up (review 48 #1)', (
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
    expect(bubbles(tester).single.label, '交通 100%');
    expect(find.textContaining('150%'), findsNothing);
    expect(find.byKey(Keys.reportRefunded('飲食')), findsOneWidget);
    expect(find.text('飲食 退款 −1,000'), findsOneWidget);
  });
}
