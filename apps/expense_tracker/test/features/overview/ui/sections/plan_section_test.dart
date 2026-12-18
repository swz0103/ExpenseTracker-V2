import 'package:core/percent/percent.dart';
import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/messages/amount_messages.dart';
import 'package:expense_tracker/src/core/widgets/shown_amounts.dart';
import 'package:ledger_budgets/ledger_budgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/large_book.dart';

import '../../../../support/places.dart';

/// 總覽's budget card (review 16: 本月超支 with the amount over), and
/// how it stands beside 即將扣款 (review 140, R140-7).
void main() {
  setUpAll(loadFonts);

  testWidgets('a whole budget spent past reads 本月超支 and how much over', (
    tester,
  ) async {
    final ledger = demoLedger();
    // 2026-10-04: what October has spent so far, against a budget of 1.
    final spent = ledger.reportService.expense(2026, 10);
    expect(spent, greaterThan(1));
    ledger.budgetCommands.setBudget(allSpending, 1);
    await show(tester, 360, 1, book: ledger);
    expect(find.text('本月超支'), findsOneWidget);
    expect(find.text('本月剩'), findsNothing);
  });

  testWidgets('a whole budget not reached reads 本月剩, with the share '
      'used said as used', (tester) async {
    final ledger = demoLedger();
    final spent = ledger.reportService.expense(2026, 10);
    ledger.budgetCommands.setBudget(allSpending, spent * 2);
    await show(tester, 360, 1, book: ledger);
    expect(find.text('本月剩'), findsOneWidget);
    expect(find.text('本月超支'), findsNothing);
    expect(find.text('已用 50%'), findsOneWidget);
  });

  testWidgets('a budget spent far past says so in words, not in seven '
      'figures of a percent', (tester) async {
    final ledger = demoLedger();
    ledger.budgetCommands.setBudget(allSpending, 1);
    await show(tester, 360, 1, book: ledger);
    expect(find.text('已用 超過 999%'), findsOneWidget);
    expect(find.textContaining(RegExp(r'\d{4,}%')), findsNothing);
  });

  // Asked at every text size, as every row of figure cards is: at 100%
  // a large book's nine digits on a small phone would else be shrunk
  // towards six tenths beside 即將扣款, where they go one under the other
  // from 101% (review 140, R140-7). The demo's figures stay side by side.
  for (final (name, book, side) in [
    ('a large book', largeLedger, false),
    ('the demo', demoLedger, true),
  ]) {
    testWidgets('at 100% on 320 dp, $name: 預算 and 即將扣款 side by side: '
        '$side', (tester) async {
      await show(tester, 320, 1, book: book());
      final budget = tester.getTopLeft(find.text('本月剩'));
      final due = tester.getTopLeft(find.text('即將扣款'));
      expect((budget.dy - due.dy).abs() < 1, side);
      expect(due.dx > budget.dx, side);
    });
  }

  // 總覽's budget card reads the whole budget as the service gives it
  // (wholeBudget): what is spent, what it allows and the share used, the
  // numbers 更多, the home widget and 預算管理 read (review 159, R159-9).
  for (final quarters in [1, 3, 5]) {
    testWidgets('spent at $quarters quarters of the whole budget: the card '
        "shows the service's share and what is left or over", (tester) async {
      final ledger = demoLedger();
      final today = ledger.today;
      final spent = ledger.reportService.expense(today.year, today.month);
      expect(spent, greaterThan(0));
      ledger.budgetCommands.setBudget(allSpending, spent * 4 ~/ quarters);
      final whole = ledger.budgetSpending.budgetService.wholeBudget(
        today.year,
        today.month,
      )!;
      await show(tester, 360, 1, book: ledger);
      expect(
        find.text(usedShare(percent(whole.spent, whole.allowed))),
        findsOneWidget,
      );
      final left = whole.allowed - whole.spent;
      expect(find.text(quarters > 4 ? '本月超支' : '本月剩'), findsOneWidget);
      expect(find.text(ledger.money(left.abs())), findsWidgets);
    });
  }
}
