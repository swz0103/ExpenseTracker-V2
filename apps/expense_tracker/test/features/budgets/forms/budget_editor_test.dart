import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/core/ledger/models/budget.dart';
import 'package:design/keys.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/places.dart';

/// D82: a budget taken away from its editor is not asked about first; the
/// note says so, and its 復原 puts the budget back as it was.
void main() {
  testWidgets('刪除額度 takes the budget away at once, with 復原', (tester) async {
    final ledger = demoLedger();
    final before = ledger.budgets.forCategory('居家生活');
    expect(before.limit, greaterThan(0));
    await show(tester, 360, 1, book: ledger);
    await go(tester, ['更多', '預算管理', '居家生活', '~刪除額度']);
    expect(find.byKey(Keys.confirm), findsNothing);
    expect(ledger.budgets.all.any((b) => b.category == '居家生活'), isFalse);
    expect(find.text('已刪除「居家生活」的額度'), findsOneWidget);
    await tester.tap(find.byKey(Keys.snack('復原')));
    await tester.pumpAndSettle();
    final back = ledger.budgets.forCategory('居家生活');
    expect(
      (back.limit, back.warning, back.carry),
      (before.limit, before.warning, before.carry),
    );
  });

  testWidgets('a stored warning not among the choices is one of them, '
      'chosen (review 81 #5)', (tester) async {
    final ledger = demoLedger();
    ledger.budgetCommands.setBudget('居家生活', 5000, warning: 75);
    await show(tester, 360, 1, book: ledger);
    await go(tester, ['更多', '預算管理', '居家生活']);
    for (final share in ['70%', '75%', '80%', '90%', '100%']) {
      expect(find.text(share), findsOneWidget, reason: share);
    }
    // 75% is the one chosen: tapping 80% and back keeps 75.
    await tester.tap(find.text('80%'));
    await tester.tap(find.text('75%'));
    await tester.pumpAndSettle();
    final save = find.text('儲存');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(ledger.budgets.forCategory('居家生活').warning, 75);
  });

  test('the choices are one list; a stored share joins it in order', () {
    expect(Budget.warningChoices, [70, 80, 90, 100]);
    expect(const Budget('a', 1).warning, Budget.defaultWarning);
    expect(Budget.warningChoicesWith(80), [70, 80, 90, 100]);
    expect(Budget.warningChoicesWith(75), [70, 75, 80, 90, 100]);
    expect(Budget.warningChoicesWith(5), [5, 70, 80, 90, 100]);
  });
}
