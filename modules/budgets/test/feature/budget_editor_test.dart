import 'package:core/foundation_values.dart' show YearMonth;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_accounts/model.dart' show Category;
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

  testWidgets("投資買進's form: what was bought this month, and a bin", (
    tester,
  ) async {
    final book = FakeBook(
      entries: [trade('buy', 9000, fee: 12), spend('a', 100)],
      budgets: const [Budget(allInvesting, 20000)],
    );
    await _open(tester, book, book.budgetFor(allInvesting));
    expect(find.text('投資買進'), findsOneWidget);
    expect(find.text('買進的錢，含手續費'), findsOneWidget);
    expect(find.textContaining('9,012'), findsOneWidget);
    expect(find.text('不算進去的分類'), findsNothing);
    await tester.tap(find.byTooltip('刪除額度'));
    await tester.pumpAndSettle();
    expect(book.budgets, isEmpty);
    expect(find.text('已刪除「投資買進」的額度'), findsOneWidget);
  });

  testWidgets('投資買進也算進來: in the bar at once, in the book once saved', (
    tester,
  ) async {
    final book = FakeBook(
      entries: [trade('buy', 9000, fee: 12), spend('a', 100)],
      budgets: const [
        Budget(allSpending, 20000),
        Budget(allInvesting, 15000),
        Budget('飲食', 8000),
      ],
    );
    await _open(tester, book, book.budgetFor(allSpending));
    expect(find.textContaining('這個月已用 100'), findsOneWidget);
    expect(find.textContaining('合計'), findsNothing);
    await tester.tap(find.text('投資買進也算進來'));
    await tester.pumpAndSettle();
    expect(find.text('這個月所有支出和投資買進'), findsOneWidget);
    expect(find.textContaining('這個月已用 9,112'), findsOneWidget);
    // 15,000 and 8,000 are in it now.
    expect(find.text('各項額度合計比總預算多 3,000'), findsOneWidget);
    expect(book.budgetFor(allSpending).investing, isFalse);
    await tester.tap(find.text('儲存'));
    await tester.pumpAndSettle();
    expect(book.budgetFor(allSpending).investing, isTrue);
  });

  testWidgets('a limit that takes the others past the whole budget says by '
      'how much as it is typed; one that adds nothing says nothing', (
    tester,
  ) async {
    calculated = 2500;
    final book = FakeBook(
      budgets: const [
        Budget(allSpending, 3000),
        Budget('交通', 1000),
        Budget('飲食', 1000),
        Budget('#旅行', 9000),
      ],
    );
    await _open(tester, book, book.budgetFor('飲食'));
    expect(find.textContaining('合計'), findsNothing);
    await tester.tap(find.bySemanticsLabel(RegExp(r'每月額度 ')));
    await tester.pumpAndSettle();
    expect(find.text('各項額度合計比總預算多 500'), findsOneWidget);
    // It is said, not refused.
    await tester.tap(find.text('儲存'));
    await tester.pumpAndSettle();
    expect(book.budgetFor('飲食').limit, 2500);
    await _open(tester, book, book.budgetFor('#旅行'));
    expect(find.text('標籤額度'), findsOneWidget);
    expect(find.textContaining('合計'), findsNothing);
  });

  testWidgets('the categories picked are left out of the whole budget: in '
      'the bar at once, in the book once saved', (tester) async {
    final book = FakeBook(
      today: DateTime.utc(2026, 10, 10),
      entries: [
        spend('a', 1200),
        spend('b', 300, category: '交通'),
      ],
      budgets: const [Budget(allSpending, 3000)],
    );
    await _open(tester, book, book.budgetFor(allSpending));
    expect(find.text('全部都算'), findsOneWidget);
    await tester.tap(find.text('不算進去的分類'));
    await tester.pumpAndSettle();
    expect(find.text('哪些不算進總預算'), findsOneWidget);
    void expectPicked(String name, {required bool picked}) => expect(
      tester.getSemantics(find.bySemanticsLabel(name)),
      isSemantics(isSelected: picked),
    );
    // 早餐 is under 飲食: it goes along, and comes back with it.
    await tester.tap(find.bySemanticsLabel('飲食'));
    await tester.pump();
    expectPicked('早餐', picked: true);
    await tester.tap(find.bySemanticsLabel('飲食'));
    await tester.pump();
    expectPicked('早餐', picked: false);
    await tester.tap(find.bySemanticsLabel('交通'));
    await tester.pump();
    expectPicked('交通', picked: true);
    await tester.tap(find.text('完成'));
    await tester.pumpAndSettle();
    expect(find.text('交通'), findsOneWidget);
    expect(find.text('這個月的支出，不含交通'), findsOneWidget);
    expect(find.textContaining('1,200'), findsOneWidget);
    expect(book.outside, isEmpty, reason: 'not saved yet');
    await tester.tap(find.text('儲存'));
    await tester.pumpAndSettle();
    expect(book.outside, {'交通'});
  });

  testWidgets('a category left out and then archived can still be counted '
      'again', (tester) async {
    final book = FakeBook(
      entries: [
        spend('a', 1000),
        spend('b', 200, category: '旅遊'),
      ],
      budgets: const [Budget(allSpending, 50000)],
      categories: [
        Category('飲食', 'food', 0xFF5C9A83),
        Category('旅遊', 'travel', 0xFF4A7FB5, archived: true),
        // Archived and counted: nothing to take back.
        Category('舊的', 'other', 0xFF888888, archived: true),
      ],
      outside: {'旅遊'},
    );
    await _open(tester, book, book.budgetFor(allSpending));
    Future<void> openPicker() async {
      await tester.tap(find.text('不算進去的分類'));
      await tester.pumpAndSettle();
    }

    await openPicker();
    expect(find.text('已封存'), findsOneWidget);
    expect(find.bySemanticsLabel('舊的'), findsNothing);
    expect(
      tester.getSemantics(find.bySemanticsLabel('旅遊')),
      isSemantics(isSelected: true),
    );
    await tester.tap(find.bySemanticsLabel('旅遊'));
    await tester.pump();
    await tester.tap(find.text('完成'));
    await tester.pumpAndSettle();
    expect(find.text('全部都算'), findsOneWidget);
    // Not saved yet: opened again, it is there to be left out after all.
    await openPicker();
    expect(
      tester.getSemantics(find.bySemanticsLabel('旅遊')),
      isSemantics(isSelected: false),
    );
    await tester.tap(find.text('完成'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('儲存'));
    await tester.pumpAndSettle();
    expect(book.outside, isEmpty);
  });

  testWidgets('with none of them archived the picker has no such part', (
    tester,
  ) async {
    final book = FakeBook(
      budgets: const [Budget(allSpending, 50000)],
      outside: {'交通'},
    );
    await _open(tester, book, book.budgetFor(allSpending));
    await tester.tap(find.text('不算進去的分類'));
    await tester.pumpAndSettle();
    expect(find.text('已封存'), findsNothing);
  });

  testWidgets("a category's limit has nothing to leave out", (tester) async {
    final book = FakeBook(budgets: const [Budget('飲食', 1000)], outside: {'飲食'});
    await _open(tester, book, book.budgetFor('飲食'));
    expect(find.text('不算進去的分類'), findsNothing);
    await tester.tap(find.text('儲存'));
    await tester.pumpAndSettle();
    expect(book.outside, {'飲食'});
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
      'allowed', (tester) async {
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
