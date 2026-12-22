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
  }) => onScreen(
    tester,
    HoldingPriceReading(
      closes: closes,
      averages: averages,
      day: day,
      buys: buys,
      price: 550,
      sinceFirstBuy: sinceFirstBuy,
      color: AppColors.rise,
      hidden: hidden,
    ),
  );

  testWidgets('the span, or the day under the finger, and how far the price '
      'moved over it', (tester) async {
    await open(tester, sinceFirstBuy: true);
    expect(find.text('股價漲跌 · 從第一次買到現在'), findsOneWidget);
    // 500 to 550.
    expect(
      tester.widget<Text>(find.text('+10.0%')).style!.color,
      AppColors.rise,
    );
    await open(tester, day: DateTime.utc(2026, 9, 1));
    expect(find.text('2026/9/1 收盤 520'), findsOneWidget);
    // Hidden, its size in ink.
    await open(tester, hidden: true);
    expect(tester.widget<Text>(find.text('10.0%')).style!.color, AppColors.ink);
  });

  testWidgets("a month's average says so, and the move from it is rough", (
    tester,
  ) async {
    await open(tester, averages: {closes.first.$1}, day: closes.first.$1);
    expect(find.textContaining('500'), findsOneWidget);
    expect(find.textContaining('收盤 500'), findsNothing);
    expect(find.text('≈+10.0%'), findsOneWidget);
  });

  testWidgets('the buys picked: how many at what price, and how they stand, '
      'dotted while hidden', (tester) async {
    final buys = [
      trade('a', EntryType.buy, DateTime.utc(2026, 9, 1), 52000, shares: 100),
      trade('b', EntryType.buy, DateTime.utc(2026, 9, 1), 48000, shares: 100),
    ];
    await open(tester, buys: buys);
    // 100,000 over 200 shares, 550 now.
    expect(find.textContaining('200 股'), findsOneWidget);
    expect(find.textContaining('@ 500'), findsOneWidget);
    expect(find.textContaining('+10.0%'), findsOneWidget);
    await open(tester, buys: buys, hidden: true);
    expect(find.textContaining('200'), findsNothing);
    expect(find.textContaining('@ ••••'), findsOneWidget);
    expect(find.textContaining('+'), findsNothing);
    expect(find.textContaining('10.0%'), findsOneWidget);
  });
}
