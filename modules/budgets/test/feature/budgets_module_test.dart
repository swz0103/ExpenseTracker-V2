import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kernel/kernel.dart';
import 'package:ledger_budgets/feature/budgets_module.dart';
import 'package:ledger_budgets/feature/budgets_page.dart';
import 'package:ledger_entries/model/budget.dart';
import 'package:shell/points.dart';

import '../support/fake_book.dart';

void main() {
  Contributions installed(FakeBook book) {
    final contributions = Contributions();
    BudgetsModule.install(
      contributions,
      const ModuleHost(),
      reads: (_) => book,
      looks: looks,
    );
    return contributions;
  }

  test('the module adds 預算管理 and its button first among the plans', () {
    final contributions = installed(FakeBook());
    final page = contributions.of(ShellPoints.pages).single;
    expect(page.key, BudgetsPages.budgets);
    expect(page.parent, isNull);
    final more = contributions.of(ShellPoints.moreEntries).single;
    expect((more.group, more.key), (MoreGroup.plans, 'budgets'));
    expect(more.order, MoreOrder.budgets);
  });

  for (final (budgets, line) in [
    (const <Budget>[], '還沒設定'),
    (const [Budget(allSpending, 3000)], '剩 2,000'),
    (const [Budget(allSpending, 500)], '超支 500'),
  ]) {
    testWidgets('the button says $line and opens the page', (tester) async {
      final book = FakeBook(entries: [spend('a', 1000)], budgets: budgets);
      final contributions = installed(book);
      final opened = <PageKey>[];
      await tester.pumpWidget(
        onScreen(
          Builder(
            builder: (context) => ListView(
              children: [
                contributions
                    .of(ShellPoints.moreEntries)
                    .single
                    .build(
                      context,
                      MoreContext(book: FakeView(book), open: opened.add),
                    ),
                SizedBox(
                  height: 1600,
                  child: contributions
                      .of(ShellPoints.pages)
                      .single
                      .build(
                        context,
                        PageContext(
                          book: FakeView(book),
                          edits: _NoEdits(),
                          nav: FakeNav(),
                        ),
                      ),
                ),
              ],
            ),
          ),
        ),
      );
      expect(find.textContaining(line), findsWidgets);
      expect(find.byType(BudgetsPage), findsOneWidget);
      await tester.tap(find.text('預算管理').first);
      expect(opened, [BudgetsPages.budgets]);
    });
  }
}

class _NoEdits implements BookEdits {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
