import 'package:domain/investments.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_investments/src/feature/holding_bento.dart';

import '../support/fake_investments.dart';

void main() {
  const held = Holding(
    '2330',
    '台積電',
    shares: 100,
    price: 400,
    cost: 50000,
    change: -500,
  );

  testWidgets('a losing holding: 賠了, and today only once quoted', (
    tester,
  ) async {
    final book = FakeInvestments(holdings: const [held]);
    for (final quoted in [true, false]) {
      await onScreen(
        tester,
        Builder(
          builder: (context) =>
              holdingBento(pageBook(book), '2330', held, quoted),
        ),
      );
      expect(find.text('賠了'), findsOneWidget);
      expect(find.text('現在值'), findsOneWidget);
      expect(find.textContaining('今天'), quoted ? findsOneWidget : findsNothing);
    }
  });
}
