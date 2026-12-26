import 'package:design/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_investments/src/feature/holding_price_reading.dart';

import '../support/fake_investments.dart';

void main() {
  final closes = [
    (DateTime.utc(2026, 8), 500.0),
    (DateTime.utc(2026, 9, 1), 520.0),
    (DateTime.utc(2026, 10, 8), 550.0),
  ];

  Future<void> open(
    WidgetTester tester, {
    Set<DateTime> averages = const {},
    DateTime? day,
    List<Entry>? buys,
    bool sinceFirstBuy = false,
    bool hidden = false,
    bool loading = false,
    DateTime? from,
  }) => onScreen(
    tester,
    HoldingPriceReading(
      closes: closes,
      averages: averages,
      day: day,
      buys: buys,
      average: 400,
      sinceFirstBuy: sinceFirstBuy,
      from: from ?? closes.first.$1,
      loading: loading,
      color: AppColors.rise,
      hidden: hidden,
    ),
  );

  testWidgets('the span, or the day under the finger, and how far the price '
      'moved over it', (tester) async {
    await open(tester, sinceFirstBuy: true);
    expect(find.text('買進至今'), findsOneWidget);
    // 500 to 550.
    expect(
      tester.widget<Text>(find.text('+10.0%')).style!.color,
      AppColors.rise,
    );
    await open(tester, day: DateTime.utc(2026, 9, 1));
    expect(find.text('2026/9/1'), findsOneWidget);
    expect(find.text('520'), findsOneWidget);
    // 520 against an average cost of 400.
    expect(find.text('比均價 +30.0%'), findsOneWidget);
    // Hidden, its size in ink, and nothing against the average.
    await open(tester, hidden: true);
    expect(tester.widget<Text>(find.text('10.0%')).style!.color, AppColors.ink);
    await open(tester, day: DateTime.utc(2026, 9, 1), hidden: true);
    expect(find.text('520'), findsOneWidget);
    expect(find.textContaining('均價'), findsNothing);
  });

  testWidgets("a month's average says so, and the move from it is rough", (
    tester,
  ) async {
    await open(tester, averages: {closes.first.$1}, day: closes.first.$1);
    expect(find.text('2026/8 月均價'), findsOneWidget);
    expect(find.text('500'), findsOneWidget);
    await open(tester, averages: {closes.first.$1});
    expect(find.text('自 2026/8 月均價'), findsOneWidget);
    expect(find.text('≈+10.0%'), findsOneWidget);
  });

  testWidgets('the buys picked: when, at what price, how many; dotted while '
      'hidden', (tester) async {
    final buys = [
      trade('a', EntryType.buy, DateTime.utc(2026, 9, 1), 52000, shares: 100),
      trade('b', EntryType.buy, DateTime.utc(2026, 9, 1), 48000, shares: 100),
    ];
    await open(tester, buys: buys);
    // 100,000 over 200 shares.
    expect(find.text('2026/9/1'), findsOneWidget);
    expect(find.text('500'), findsOneWidget);
    expect(find.text('2 筆買進 200 股'), findsOneWidget);
    await open(tester, buys: [buys.first]);
    expect(find.text('520'), findsOneWidget);
    expect(find.text('買進 100 股'), findsOneWidget);
    await open(tester, buys: buys, hidden: true);
    expect(find.textContaining('200'), findsNothing);
    expect(find.text('••••'), findsOneWidget);
    // On two days of a month whose days are not read: the month.
    await open(
      tester,
      buys: [
        ...buys,
        trade('c', EntryType.buy, DateTime.utc(2026, 9, 9), 50000, shares: 100),
      ],
    );
    expect(find.text('2026/9'), findsOneWidget);
  });

  testWidgets('while the closes are still read, no change over those read so '
      'far (A56, G16)', (tester) async {
    await open(tester, sinceFirstBuy: true, loading: true);
    expect(find.text('讀取中'), findsOneWidget);
    expect(find.textContaining('%'), findsNothing);
    // A day under the finger is read already.
    await open(tester, day: DateTime.utc(2026, 9, 1), loading: true);
    expect(find.text('520'), findsOneWidget);
    expect(find.text('讀取中'), findsNothing);
  });

  testWidgets('closes that begin later than the span say from which day', (
    tester,
  ) async {
    await open(tester, sinceFirstBuy: true, from: DateTime.utc(2026, 7, 15));
    expect(find.text('自 2026/8/1'), findsOneWidget);
    expect(find.text('買進至今'), findsNothing);
    // The exchanges closed over a holiday is no later beginning.
    await open(tester, sinceFirstBuy: true, from: DateTime.utc(2026, 7, 20));
    expect(find.text('買進至今'), findsOneWidget);
  });
}
