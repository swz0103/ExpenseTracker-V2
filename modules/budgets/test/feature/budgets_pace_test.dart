import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_budgets/src/feature/budgets_pace.dart';

import '../support/fake_book.dart';

Future<void> _show(
  WidgetTester tester, {
  required int month,
  required int spent,
  required int total,
  int day = 10,
}) => tester.pumpWidget(
  onScreen(
    BudgetPaceCard(
      book: pageBook(FakeBook(today: DateTime.utc(2026, 10, day))),
      year: 2026,
      month: month,
      spent: spent,
      total: total,
    ),
  ),
);

void main() {
  testWidgets('this month: what can be spent a day over the days left, '
      'today included, and where the month is heading', (tester) async {
    // 10/10: 22 days left; 3,000 - 800 = 2,200, 100 a day. 800 in ten
    // days heads for 800 x 31 / 10 = 2,480, about 520 left.
    await _show(tester, month: 10, spent: 800, total: 3000);
    expect(find.text('每天可以花'), findsOneWidget);
    expect(find.text('100'), findsOneWidget);
    expect(find.text('剩 22 天'), findsOneWidget);
    expect(find.text('月底預估'), findsOneWidget);
    expect(find.text('2,480'), findsOneWidget);
    expect(find.text('約剩 520'), findsOneWidget);
  });

  testWidgets('this month heading over the budget says by how much', (
    tester,
  ) async {
    // 2,000 in ten days heads for 6,200: 3,200 over.
    await _show(tester, month: 10, spent: 2000, total: 3000);
    expect(find.text('6,200'), findsOneWidget);
    expect(find.text('會超 3,200'), findsOneWidget);
  });

  testWidgets('before the forecast day there is no forecast yet', (
    tester,
  ) async {
    await _show(tester, month: 10, spent: 300, total: 3000, day: 3);
    expect(find.text('—'), findsOneWidget);
    expect(find.text('第 7 天起估算'), findsOneWidget);
  });

  testWidgets('a month gone by: spent a day over its days, and against '
      'the budget', (tester) async {
    // September: 2,999 over 30 days is 100 a day; 1,001 saved of 4,000.
    await _show(tester, month: 9, spent: 2999, total: 4000);
    expect(find.text('平均每天花'), findsOneWidget);
    expect(find.text('100'), findsOneWidget);
    expect(find.text('9 月 30 天'), findsOneWidget);
    expect(find.text('省 1,001'), findsOneWidget);
    expect(find.text('用了 75%'), findsOneWidget);
  });

  testWidgets('a month gone by over its budget says 超', (tester) async {
    await _show(tester, month: 9, spent: 4600, total: 4000);
    expect(find.text('超 600'), findsOneWidget);
  });
}
