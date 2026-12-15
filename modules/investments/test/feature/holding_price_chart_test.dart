import 'package:design/theme.dart';
import 'package:domain/investments.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_investments/feature/holding_price_chart.dart';

import '../support/fake_investments.dart';

void main() {
  final today = DateTime.utc(2026, 10, 9);

  /// Every day from [from] to today, rising.
  PriceLine days(DateTime from, {double base = 500}) => PriceLine([
    for (var d = from; !d.isAfter(today); d = d.add(const Duration(days: 1)))
      (d, base + d.difference(from).inDays),
  ]);

  final buys = [
    trade('b1', EntryType.buy, DateTime.utc(2026, 7, 1), 100000, shares: 200),
    trade('b2', EntryType.buy, DateTime.utc(2026, 7, 1), 50000, shares: 100),
    trade('b3', EntryType.buy, DateTime.utc(2025, 3, 3), 60000, shares: 100),
  ];

  Future<void> open(
    WidgetTester tester,
    PriceHistory? prices, {
    List<Entry>? bought,
    double? price = 610,
    bool hidden = false,
  }) => onScreen(
    tester,
    ListView(
      children: [
        HoldingPriceChart(
          today: today,
          price: price,
          prices: prices,
          code: '2330',
          average: 520,
          buys: bought ?? buys,
          hidden: hidden,
        ),
      ],
    ),
  );

  testWidgets('no feed: offline; an empty answer: no closes', (tester) async {
    await open(tester, null);
    expect(find.text('連上證交所、櫃買中心後才有走勢'), findsOneWidget);
    await open(tester, FakePrices(PriceLine.none), bought: const []);
    expect(find.text('這段期間沒有收盤價'), findsOneWidget);
  });

  testWidgets('the line since the first buy, its spans, and a finger on it', (
    tester,
  ) async {
    final prices = FakePrices(days(DateTime.utc(2025, 3, 3)));
    await open(tester, prices);
    expect(prices.asked, [DateTime.utc(2025, 3, 3)]);
    expect(find.text('從第一次買到現在'), findsOneWidget);
    expect(find.text('現在'), findsOneWidget);
    final chart = find.byType(CustomPaint).last;
    // A day under the finger reads its close.
    await tester.tapAt(tester.getTopLeft(chart) + const Offset(60, 20));
    await tester.pump();
    expect(find.textContaining('收盤'), findsOneWidget);
    // A drag reads as it goes.
    await tester.dragFrom(
      tester.getTopLeft(chart) + const Offset(60, 20),
      const Offset(80, 0),
    );
    await tester.pump();
    for (final (i, span) in ['1月', '3月', '1年'].indexed) {
      await tester.tap(find.text(span));
      await tester.pumpAndSettle();
      expect(prices.asked, hasLength(i + 2));
    }
    expect(find.text('這段期間'), findsOneWidget);
  });

  testWidgets('a finger on buys reads them, together on one day', (
    tester,
  ) async {
    final prices = FakePrices(days(DateTime.utc(2025, 3, 3), base: 100));
    await open(tester, prices, price: null);
    final chart = find.byType(CustomPaint).last;
    final box = tester.getRect(chart);
    // Sweep the line for the buys' dots.
    var found = false;
    for (var x = box.left + 2; x < box.right - 46 && !found; x += 2) {
      for (var y = box.top; y < box.bottom && !found; y += 6) {
        await tester.tapAt(Offset(x, y));
        await tester.pump();
        found = find.textContaining('筆').evaluate().isNotEmpty;
      }
    }
    expect(found, isTrue);
    expect(find.textContaining('這幾批'), findsOneWidget);
  });

  testWidgets('R108-7: with 隱藏金額 on, a buy reads no shares or price', (
    tester,
  ) async {
    final prices = FakePrices(days(DateTime.utc(2025, 3, 3), base: 100));
    await open(tester, prices, price: null, hidden: true);
    final box = tester.getRect(find.byType(CustomPaint).last);
    var found = false;
    for (var x = box.left + 2; x < box.right - 46 && !found; x += 2) {
      for (var y = box.top; y < box.bottom && !found; y += 6) {
        await tester.tapAt(Offset(x, y));
        await tester.pump();
        found = find.textContaining('股').evaluate().isNotEmpty;
      }
    }
    expect(found, isTrue);
    for (final clear in ['100 股', '200 股', '300 股', '@ 5', '@ 6']) {
      expect(find.textContaining(clear), findsNothing, reason: clear);
    }
  });

  testWidgets("a month's average stands in until its days are read", (
    tester,
  ) async {
    final months = [
      for (var m = 3; m <= 12; m++) DateTime.utc(2025, m),
      for (var m = 1; m <= 7; m++) DateTime.utc(2026, m),
    ];
    final mixed = PriceLine([
      for (final m in months) (m, 500.0),
      for (final (d, c) in days(DateTime.utc(2026, 8))) (d, c),
    ], averages: months.toSet());
    final prices = FakePrices(
      days(DateTime.utc(2025, 3, 3)),
      partial: mixed,
      wait: true,
    );
    await open(tester, prices);
    expect(find.textContaining('均價'), findsWidgets);
    final chart = find.byType(CustomPaint).last;
    final box = tester.getRect(chart);
    await tester.tapAt(Offset(box.left + 4, box.center.dy));
    await tester.pump();
    for (var x = box.left + 2; x < box.right - 46; x += 3) {
      await tester.tapAt(Offset(x, box.center.dy));
      await tester.pump();
      if (find.textContaining('筆').evaluate().isNotEmpty) break;
    }
    prices.more.complete();
    await tester.pumpAndSettle();
    expect(find.text('讀取收盤價…'), findsNothing);
  });

  testWidgets('a buy picked on an average moves with it to its day', (
    tester,
  ) async {
    final months = [for (var m = 1; m <= 9; m++) DateTime.utc(2026, m)];
    final averages = PriceLine([
      for (final m in months) (m, 500.0 + m.month * 10),
      (today, 600.0),
    ], averages: months.toSet());
    final prices = FakePrices(
      days(DateTime.utc(2026, 1, 1)),
      partial: averages,
      wait: true,
    );
    await open(tester, prices, bought: [buys.first]);
    final box = tester.getRect(find.byType(CustomPaint).last);
    var found = false;
    for (var x = box.left + 2; x < box.right - 46 && !found; x += 2) {
      for (var y = box.top; y < box.bottom && !found; y += 6) {
        await tester.tapAt(Offset(x, y));
        await tester.pump();
        found = find.textContaining('買 200 股').evaluate().isNotEmpty;
      }
    }
    expect(found, isTrue);
    prices.more.complete();
    await tester.pumpAndSettle();
    expect(find.textContaining('買 200 股'), findsOneWidget);
  });

  testWidgets('a long wait reads 讀取中', (tester) async {
    final prices = FakePrices(PriceLine.none, wait: true);
    await open(tester, prices);
    expect(find.text('讀取收盤價…'), findsOneWidget);
    prices.more.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('review 143 MED-1: with 隱藏金額 on, no average cost to set the '
      'close against, and a buy stands at a size in ink, no sign', (
    tester,
  ) async {
    final prices = FakePrices(days(DateTime.utc(2025, 3, 3), base: 100));
    for (final hidden in [false, true]) {
      await open(tester, prices, price: null, hidden: hidden);
      expect(find.text('均價'), hidden ? findsNothing : findsOneWidget);
      final box = tester.getRect(find.byType(CustomPaint).last);
      final lot = find.textContaining('這');
      for (var x = box.left + 2; x < box.right - 46; x += 2) {
        for (var y = box.top; y < box.bottom; y += 6) {
          await tester.tapAt(Offset(x, y));
          await tester.pump();
          if (lot.evaluate().isNotEmpty) break;
        }
        if (lot.evaluate().isNotEmpty) break;
      }
      // Every buy is under the last close: each stands up.
      final stands = tester.widget<Text>(lot.last);
      expect(stands.data, hidden ? isNot(contains('+')) : contains('+'));
      expect(stands.style?.color, hidden ? AppColors.ink : AppColors.rise);
    }
  });
}
