import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_investments/src/calc/dividend_outlook.dart';
import 'package:ledger_investments/src/feature/dividend_timeline.dart';

import '../support/fake_investments.dart';

void main() {
  const names = {'0056': '高股息', '2330': '台積電'};

  Future<void> open(
    WidgetTester tester,
    List<(String, int year, int month, int amount)> guesses,
  ) => onScreen(
    tester,
    DividendTimeline(
      book: pageBook(FakeInvestments()),
      outlook: DividendOutlook.of([
        for (final (code, year, month, amount) in guesses)
          (
            code: code,
            name: code,
            month: DateTime.utc(year, month),
            amount: amount,
          ),
      ], DateTime.utc(2026, 10, 9)),
      names: names,
    ),
  );

  testWidgets('the months to come, the soonest marked, next year\'s said to '
      'be', (tester) async {
    final semantics = tester.ensureSemantics();
    await open(tester, [
      ('2330', 2026, 12, 500),
      ('2330', 2027, 1, 800),
      ('0056', 2027, 1, 1200),
    ]);
    expect(find.text('下一次'), findsOneWidget);
    expect(find.text('明年'), findsOneWidget);
    expect(
      tester.getSemantics(find.text('12 月')).label,
      '12 月\n下一次\n台積電\n約 500 元',
    );
    // Several in a month: their total over them, the most first.
    expect(
      tester.getSemantics(find.text('1 月')).label,
      '明年\n1 月\n共 2 檔\n約 2,000 元\n高股息\n約 1,200 元\n台積電\n約 800 元',
    );
    expect(find.byType(TextButton), findsNothing);
    semantics.dispose();
  });

  testWidgets('four months, and all of them after a tap', (tester) async {
    await open(tester, [
      for (final month in [1, 2, 3, 4, 5, 6]) ('2330', 2027, month, 100),
    ]);
    expect(find.text('4 月'), findsOneWidget);
    expect(find.text('5 月'), findsNothing);
    await tester.tap(find.text('看全部 6 個月'));
    await tester.pumpAndSettle();
    expect(find.text('6 月'), findsOneWidget);
    expect(find.byType(TextButton), findsNothing);
  });
}
