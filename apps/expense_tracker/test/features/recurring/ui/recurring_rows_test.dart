import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/recurring/ui/recurring_rows.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/seeded_book.dart' show emptyBook;

/// Review 47 2: a recurring row is read with its amount, spending or
/// income.
void main() {
  Future<void> show(WidgetTester tester, Recurring item) => tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: RecurringRow(
          ledger: emptyBook(recurring: [item]),
          item: item,
          grey: true,
          onTap: () {},
        ),
      ),
    ),
  );

  testWidgets('the row says its amount after its name and rhythm', (
    tester,
  ) async {
    await show(
      tester,
      const Recurring(
        id: 'rent',
        name: '房租',
        amount: 12000,
        day: 5,
        account: 'bank',
        category: '居家',
      ),
    );
    expect(
      find.bySemanticsLabel(RegExp(r'^房租，.*，支出 12,000 元$')),
      findsOneWidget,
    );
    await show(
      tester,
      const Recurring(
        id: 'pay',
        name: '薪水',
        amount: 50000,
        day: 5,
        income: true,
        account: 'bank',
        category: '薪水',
      ),
    );
    expect(
      find.bySemanticsLabel(RegExp(r'^薪水，.*，收入 50,000 元$')),
      findsOneWidget,
    );
  });
}
