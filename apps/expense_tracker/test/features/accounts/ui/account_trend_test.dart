import 'package:design/charts/trend_line.dart';
import 'package:design/controls.dart';
import 'package:design/theme.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/accounts/ui/account_trend.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../baseline/baseline_ledger.dart';

void main() {
  final today = day(2026, 10, 4);
  final ledger = ledgerOf(
    today: today,
    accounts: const [Account('bank', '銀行', AccountKind.bank, 10000)],
    entries: [
      entryOf('old', day(2025, 3, 2), EntryType.expense, 1000, 'bank'),
      entryOf('summer', day(2026, 7, 1), EntryType.expense, 500, 'bank'),
      entryOf('pay', day(2026, 9, 20), EntryType.income, 3000, 'bank'),
    ],
  );

  Future<void> open(WidgetTester tester) => tester.pumpWidget(
    MaterialApp(
      theme: appTheme(),
      home: Scaffold(
        body: SingleChildScrollView(
          child: AccountTrend(
            balances: ledger.balanceService,
            today: today,
            hidden: false,
            account: ledger.account('bank'),
          ),
        ),
      ),
    ),
  );
  TrendLine line(WidgetTester tester) =>
      tester.widget<TrendLine>(find.byType(TrendLine));
  Future<void> pick(WidgetTester tester, TrendRange range) async {
    tester.widget<Segments>(find.byType(Segments)).onChanged(range.index);
    await tester.pumpAndSettle();
  }

  testWidgets('the change follows the range shown', (tester) async {
    await open(tester);
    // 10,000 - 1,000 - 500 + 3,000 = 11,500.
    expect(find.text('11,500'), findsOneWidget);
    expect(find.text('近 1 個月 +3,000'), findsOneWidget);
    expect(line(tester).points.first.day, day(2026, 9, 4));
    await pick(tester, TrendRange.month6);
    expect(find.text('近 6 個月 +2,500'), findsOneWidget);
    await pick(tester, TrendRange.all);
    expect(find.text('從開始到現在 +1,500'), findsOneWidget);
    // From the day before the first change, on the opening balance.
    expect(line(tester).points.first, (day: day(2025, 3, 1), value: 10000));
  });

  testWidgets('the line is read as from where to where, the highest and the '
      'lowest', (tester) async {
    await open(tester);
    expect(
      line(tester).spoken,
      '餘額走勢，近 1 個月，從 8,500 元 到 11,500 元，'
      '最高 11,500 元，最低 8,500 元',
    );
  });

  testWidgets('two fingers spread show fewer days, pinched more, one moves '
      'nothing', (tester) async {
    await open(tester);
    await pick(tester, TrendRange.month6);
    final at = tester.getCenter(find.byType(TrendLine));
    int days() => today.difference(line(tester).points.first.day).inDays;
    final before = days();

    await tester.drag(find.byType(TrendLine), const Offset(80, 0));
    await tester.pumpAndSettle();
    expect(days(), before);

    Future<void> twoFingers(double from, double to) async {
      final a = await tester.startGesture(at - Offset(from, 0));
      final b = await tester.startGesture(at + Offset(from, 0), pointer: 9);
      for (var i = 1; i <= 10; i++) {
        final x = from + (to - from) * i / 10;
        await a.moveTo(at - Offset(x, 0));
        await b.moveTo(at + Offset(x, 0));
        await tester.pump();
      }
      await a.up();
      await b.up();
      await tester.pumpAndSettle();
    }

    await twoFingers(40, 120);
    final closer = days();
    expect(closer, lessThan(before));
    // No segment holds the range now, and the change says the days.
    expect(tester.widget<Segments>(find.byType(Segments)).selected, -1);
    expect(find.textContaining('近 $closer 天'), findsOneWidget);
    await twoFingers(120, 40);
    expect(days(), greaterThan(closer));
    await pick(tester, TrendRange.month1);
    expect(line(tester).points.first.day, day(2026, 9, 4));
  });
}
