import 'package:expense_tracker/src/core/design_system/theme.dart';
import 'package:expense_tracker/src/features/entries/forms/trade_cards.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The signs between a trade's figures carry meaning, so they are drawn in
/// hint, which reads at 4.5:1, not faint (review 41 #4).
void main() {
  testWidgets('the signs of a sale\'s settlement are in hint', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SettlementRow(
            sell: true,
            amount: 10000,
            fee: 20,
            suggestedFee: 20,
            tax: 30,
            suggestedTax: 30,
            onAmount: null,
            onFee: null,
            onTax: null,
          ),
        ),
      ),
    );
    for (final sign in tester.widgetList<Text>(find.text('−'))) {
      expect(sign.style!.color, AppColors.hint);
    }
    expect(find.text('−'), findsNWidgets(2));
  });
}
