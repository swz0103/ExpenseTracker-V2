import 'package:design/invest_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_investments/src/calc/dividend_outlook.dart';
import 'package:ledger_investments/src/feature/dividend_bars.dart';

import '../support/fake_investments.dart';

void main() {
  final outlook = DividendOutlook.of([
    for (final (code, amount) in [('0056', 4000), ('2330', 1000)])
      (code: code, name: code, month: DateTime.utc(2027, 1), amount: amount),
  ], DateTime.utc(2026, 10, 9));

  Future<void> open(
    WidgetTester tester, {
    double text = 1,
    bool hidden = false,
  }) => onScreen(
    tester,
    Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(text)),
        child: DividendBars(
          book: pageBook(FakeInvestments(hidden: hidden)),
          outlook: outlook,
          names: const {'0056': '高股息', '2330': '台積電'},
        ),
      ),
    ),
  );

  /// The bars drawn, each its width and its colours.
  List<(double, List<Color>)> bars(WidgetTester tester) => [
    for (final e
        in find
            .byWidgetPredicate(
              (w) =>
                  w is Container &&
                  w.decoration is BoxDecoration &&
                  (w.decoration! as BoxDecoration).gradient != null,
            )
            .evaluate())
      (
        e.size!.width,
        ((e.widget as Container).decoration! as BoxDecoration).gradient!.colors,
      ),
  ];

  testWidgets('the most first and in gold, each as long as its share of it', (
    tester,
  ) async {
    await open(tester);
    final [most, other] = bars(tester);
    expect(most.$2, InvestColors.mostBar);
    expect(other.$2, InvestColors.bar);
    expect(other.$1, closeTo(most.$1 / 4, 0.5));
    expect(find.text('4,000'), findsOneWidget);
    // The name, the bar and the sum on one line.
    expect(
      tester.getCenter(find.text('高股息')).dy,
      closeTo(tester.getCenter(find.text('4,000')).dy, 1),
    );
  });

  testWidgets('with large text the bar goes under its words, across the '
      'page', (tester) async {
    await open(tester, text: 2);
    final [most, _] = bars(tester);
    expect(most.$1, 420);
  });

  testWidgets('read as the name and about how much; hidden, dots', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await open(tester);
    expect(tester.getSemantics(find.text('高股息')).label, '高股息\n約 4,000 元');
    await open(tester, hidden: true);
    expect(find.text('4,000'), findsNothing);
    expect(tester.getSemantics(find.text('高股息')).label, '高股息\n約 金額已隱藏');
    semantics.dispose();
  });
}
