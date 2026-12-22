import 'package:design/theme.dart';
import 'package:domain/investments.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_investments/src/feature/holding_sold_out.dart';

import '../support/fake_investments.dart';

void main() {
  Future<void> open(
    WidgetTester tester,
    Holding? held, {
    bool hidden = false,
  }) => onScreen(
    tester,
    HoldingSoldOut(
      book: pageBook(FakeInvestments(hidden: hidden)),
      held: held,
    ),
  );

  Holding sold({required int realized, int dividends = 0}) => Holding(
    '2330',
    '台積電',
    shares: 0,
    price: 600,
    cost: 0,
    change: 0,
    dividends: dividends,
    realized: realized,
  );

  testWidgets('what it made in all, red for a gain and green for a loss, over '
      'the realised part and its dividends', (tester) async {
    final semantics = tester.ensureSemantics();
    await open(tester, sold(realized: 8000, dividends: 4000));
    expect(
      tester.widget<Text>(find.text('+12,000')).style!.color,
      AppColors.rise,
    );
    expect(find.text('已實現 +8,000 · 股息 4,000'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('賺 12,000 元')), findsOneWidget);
    await open(tester, sold(realized: -5000));
    expect(
      tester.widget<Text>(find.text('−5,000')).style!.color,
      AppColors.fall,
    );
    // No dividend, none named.
    expect(find.text('已實現 −5,000'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('已實現 賠 5,000 元')), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('hidden, a gain and a loss look and read the same', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final colors = <Color?>{};
    for (final realized in [8000, -8000]) {
      await open(tester, sold(realized: realized), hidden: true);
      colors.add(tester.widget<Text>(find.text('••••')).style!.color);
      expect(find.text('已實現 ••••'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('[賺賠•]')), findsNothing);
    }
    expect(colors, hasLength(1));
    semantics.dispose();
  });

  testWidgets('a stock never held made nothing', (tester) async {
    await open(tester, null);
    expect(find.text('已賣光'), findsOneWidget);
    expect(find.text('0'), findsOneWidget);
  });
}
