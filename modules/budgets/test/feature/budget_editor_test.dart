import 'package:core/foundation_values.dart' show YearMonth;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_budgets/src/feature/budget_editor.dart';
import 'package:ledger_entries/model/budget.dart';

import '../support/fake_book.dart';

Future<void> _open(
  WidgetTester tester,
  FakeBook book,
  Budget budget, {
  YearMonth? month,
}) async {
  tester.view.physicalSize = const Size(1080, 4000);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    onScreen(
      Builder(
        builder: (context) => TextButton(
          onPressed: () => editBudget(
            context,
            pageBook(book),
            budget,
            month ?? YearMonth.of(book.today),
          ),
          child: const Text('open'),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the whole budget: this month\'s use, a new limit, share and '
      'carry saved together, and no bin', (tester) async {
    calculated = 5000;
    final book = FakeBook(
      today: DateTime.utc(2026, 10, 10),
      entries: [
        spend('a', 1200),
        spend('b', 300, category: '交通'),
      ],
      budgets: const [Budget(allSpending, 3000)],
    );
    await _open(tester, book, book.budgetFor(allSpending));
    expect(find.text('總預算'), findsOneWidget);
    expect(find.text('這個月所有支出'), findsOneWidget);
    expect(find.byTooltip('刪除額度'), findsNothing);
    // Both spendings count against the whole budget.
    expect(find.textContaining('1,500'), findsOneWidget);
    expect(find.text('80% 時提醒'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel(RegExp(r'每月額度 ')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('90%'));
    await tester.pumpAndSettle();
    expect(find.text('90% 時提醒'), findsOneWidget);
    await tester.tap(find.text('沒用完的留到下個月'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('儲存'));
    await tester.pumpAndSettle();
    final saved = book.budgetFor(allSpending);
    expect((saved.limit, saved.warning, saved.carry), (5000, 90, true));
  });

  testWidgets("a tag's limit says so, and only its own spending is used", (
    tester,
  ) async {
    final book = FakeBook(
      today: DateTime.utc(2026, 10, 10),
      entries: [
        spend('a', 1200),
        spend('b', 300, category: '交通', tags: ['旅行']),
      ],
      budgets: const [Budget('#旅行', 1000)],
    );
    await _open(tester, book, book.budgetFor('#旅行'));
    expect(find.text('#旅行'), findsOneWidget);
    expect(find.text('標籤額度'), findsOneWidget);
    expect(find.textContaining('300'), findsOneWidget);
    expect(find.textContaining('1,200'), findsNothing);
    expect(find.byTooltip('刪除額度'), findsOneWidget);
  });

  testWidgets('from a month gone by, that month\'s use against what it '
      'allowed (A56, G14)', (tester) async {
    final book = FakeBook(
      today: DateTime.utc(2026, 10, 10),
      entries: [spend('a', 1200), spend('b', 300, month: 9)],
      budgets: const [Budget('飲食', 1000)],
    );
    await _open(tester, book, book.budgetFor('飲食'), month: YearMonth(2026, 9));
    expect(find.textContaining('9 月已用 300'), findsOneWidget);
    expect(find.textContaining('1,200'), findsNothing);
  });
}
