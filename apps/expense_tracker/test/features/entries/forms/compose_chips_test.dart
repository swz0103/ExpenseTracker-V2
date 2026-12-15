import 'package:design/theme.dart';
import 'package:design/words/words.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/entries/forms/compose_chips.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The sums a person owes, to tick in 記一筆: each says when it was lent;
/// what was owed from the start, whose day is not known, gives no day
/// rather than today's (R136-2), and says it was owed from the start
/// once, in its title (期初欠款), not again under it (R140-6).
void main() {
  testWidgets('a sum lent has its day; one owed from the start says so '
      'once', (tester) async {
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
            // As 記一筆 titles them (ComposeLending).
            titleOf: (e) =>
                TransferDrafts.isOpeningOwed(e) ? Words.owedFromStart : e.id,
            paying: const {},
            color: AppColors.accent,
            onToggle: (_) {},
            currency: 'TWD',
            shown: (amount) => amount,
          ),
        ),
      ),
    );
    final semantics = tester.ensureSemantics();
    expect(find.text('12/7'), findsOneWidget);
    expect(find.text('12/10'), findsNothing);
    expect(find.text(Words.owedFromStart), findsOneWidget);
    expect(find.textContaining('期初'), findsOneWidget);
    expect(find.bySemanticsLabel('期初欠款，500'), findsOneWidget);
    semantics.dispose();
  });
}
