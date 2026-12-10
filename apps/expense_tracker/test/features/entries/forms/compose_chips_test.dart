import 'package:design/theme.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/entries/forms/compose_chips.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The sums a person owes, to tick in 記一筆: each says when it was lent,
/// and what was owed from the start, whose day is not known, says so
/// rather than today's date (R136-2).
void main() {
  testWidgets('a sum lent has its day; one owed from the start 期初就欠', (
    tester,
  ) async {
    final lunch = TransferDrafts.between(
      id: 'lunch',
      date: DateTime.utc(2026, 12, 7),
      from: 'bank',
      to: 'amy',
      amount: 300,
    );
    final opening = TransferDrafts.openingOwed(
      'amy',
      date: DateTime.utc(2026, 12, 10),
      amount: 500,
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: Scaffold(
          body: OwedCardRow(
            sums: [(lunch, 300), (opening, 500)],
            titleOf: (e) => e.id,
            paying: const {},
            color: AppColors.accent,
            onToggle: (_) {},
            currency: 'TWD',
            shown: (amount) => amount,
          ),
        ),
      ),
    );
    expect(find.text('12/7'), findsOneWidget);
    expect(find.text('期初就欠'), findsOneWidget);
    expect(find.text('12/10'), findsNothing);
  });
}
