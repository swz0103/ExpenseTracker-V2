import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:flutter/widgets.dart';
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

  testWidgets('a whole budget not reached reads 本月剩', (tester) async {
    final ledger = demoLedger();
    ledger.budgetCommands.setBudget(allSpending, 100000000);
    await show(tester, 360, 1, book: ledger);
    expect(find.text('本月剩'), findsOneWidget);
    expect(find.text('本月超支'), findsNothing);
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
}
