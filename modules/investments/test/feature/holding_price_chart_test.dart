import 'dart:math';
import 'dart:ui' show Paragraph;

import 'package:design/charts/trend_line.dart' show TrendLine;
import 'package:design/theme.dart';
import 'package:domain/investments.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_investments/src/feature/holding_price_chart.dart';
import 'package:ledger_investments/src/feature/holding_price_line.dart';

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
          record: keepFault,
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

  HoldingPriceLine line(WidgetTester tester) =>
      tester.widget<HoldingPriceLine>(find.byType(HoldingPriceLine));

  testWidgets('no feed: offline; an empty answer: no closes', (tester) async {
    await open(tester, null);
    expect(find.text('連上證交所、櫃買中心後才有走勢'), findsOneWidget);
    await open(tester, FakePrices(PriceLine.none), bought: const []);
    expect(find.text('這段期間沒有收盤價'), findsOneWidget);
  });

  testWidgets('a feed that fails says so and keeps the fault, rather than '
      'reading on and on', (tester) async {
    faults.clear();
    await open(tester, FakePrices(PriceLine.none, fails: StateError('disk')));
    await tester.pumpAndSettle();
    expect(find.text('讀取收盤價…'), findsNothing);
    expect(find.text('無法讀取收盤價，稍後再試'), findsOneWidget);
    expect(faults, ['讀取收盤價']);
    // What was drawn before the failure stays.
    await tester.pumpWidget(const SizedBox());
    final from = DateTime.utc(2025, 3, 3);
    await open(
      tester,
      FakePrices(PriceLine.none, partial: days(from), fails: StateError('x')),
    );
    await tester.pumpAndSettle();
    expect(find.text('股價漲跌 · 從第一次買到現在'), findsOneWidget);
    expect(find.text('無法讀取收盤價，稍後再試'), findsNothing);
  });

  testWidgets('a screen reader hears the span, its days, the last close '
      'and how far it moved', (tester) async {
    // 500 on 2026/9/9 to 530 on 2026/10/9: up 6.0%.
    final from = DateTime.utc(2026, 9, 9);
    await open(tester, FakePrices(days(from)), bought: const []);
    await tester.tap(find.text('1月'));
    await tester.pumpAndSettle();
    expect(
      find.bySemanticsLabel(
        '走勢圖，1月，2026/9/9 到 2026/10/9，最後收盤 530，+6.0%，最高 530 · 最低 500',
      ),
      findsOneWidget,
    );
  });

  testWidgets('the line since the first buy, its spans, and a finger on it', (
    tester,
  ) async {
    final prices = FakePrices(days(DateTime.utc(2025, 3, 3)));
    await open(tester, prices);
    expect(prices.asked, [DateTime.utc(2025, 3, 3)]);
    expect(find.text('股價漲跌 · 從第一次買到現在'), findsOneWidget);
    final chart = find.byType(HoldingPriceLine);
    // A day under the finger reads its close.
    await tester.tapAt(tester.getTopLeft(chart) + const Offset(60, 20));
    await tester.pump();
    expect(find.textContaining(RegExp(r'^2025/\d+/\d+ 收盤 ')), findsOneWidget);
    // A drag reads as it goes.
    await tester.dragFrom(
      tester.getTopLeft(chart) + const Offset(60, 20),
      const Offset(80, 0),
    );
    await tester.pump();
    // Each span asks from its own first day.
    for (final (span, from) in [
      ('1月', DateTime.utc(2026, 9, 9)),
      ('3月', DateTime.utc(2026, 7, 9)),
      ('6月', DateTime.utc(2026, 4, 9)),
      ('1年', DateTime.utc(2025, 10, 9)),
    ]) {
      await tester.tap(find.text(span));
      await tester.pumpAndSettle();
      expect(prices.asked.last, from, reason: span);
      expect(line(tester).points.first.day, from, reason: span);
    }
    expect(find.text('股價漲跌 · 這段期間'), findsOneWidget);
  });

  testWidgets('the line has the average dashed, a circle at each day bought '
      'and the price as its last dot, each named under it', (tester) async {
    // 500 on 2025/3/3, a dollar a day: 1,085 on 2026/10/9.
    final prices = FakePrices(days(DateTime.utc(2025, 3, 3)));
    await open(tester, prices, price: 1085);
    final drawn = tester.widget<TrendLine>(find.byType(TrendLine));
    expect(drawn.points.last, (day: today, value: 108500));
    expect(drawn.guide, 52000);
    expect(
      {for (final i in drawn.marks) drawn.points[i].day},
      {DateTime.utc(2025, 3, 3), DateTime.utc(2026, 7, 1)},
    );
    expect(drawn.color, AppColors.rise);
    for (final key in ['均價', '買進（點一下看那批）', '現價', '最高 1,085 · 最低 500']) {
      expect(find.text(key), findsOneWidget, reason: key);
    }
    // A price typed by hand is not the last close: the dot says so.
    await open(tester, prices, price: 1200);
    expect(find.text('現價'), findsNothing);
    expect(find.text('最後收盤'), findsOneWidget);
    // Hidden, neither the average nor a buy, drawn or named.
    await open(tester, prices, price: 1085, hidden: true);
    final quiet = tester.widget<TrendLine>(find.byType(TrendLine));
    expect(quiet.guide, isNull);
    expect(quiet.marks, isEmpty);
    expect(quiet.color, AppColors.ink);
    expect(find.text('均價'), findsNothing);
    expect(find.textContaining('買進'), findsNothing);
    // Nor the lowest price since the first buy, near what the shares cost.
    expect(find.textContaining('最低'), findsNothing);
    expect(quiet.spoken, isNot(contains('最低')));
  });

  testWidgets('a finger on buys reads them, together on one day', (
    tester,
  ) async {
    final prices = FakePrices(days(DateTime.utc(2025, 3, 3), base: 100));
    await open(tester, prices, price: null);
    final chart = find.byType(HoldingPriceLine);
    final box = tester.getRect(chart);
    // Sweep the line for the buys' dots.
    var found = false;
    for (var x = box.left + 2; x < box.right && !found; x += 2) {
      for (var y = box.top; y < box.bottom && !found; y += 6) {
        await tester.tapAt(Offset(x, y));
        await tester.pump();
        found = find.textContaining('筆').evaluate().isNotEmpty;
      }
    }
    expect(found, isTrue);
    expect(find.textContaining('這幾批'), findsOneWidget);
  });

  testWidgets('R108-7, review 146 MED-1: with 隱藏金額 on, a finger finds '
      'no buy on the line, so reads no shares, price or how it stands', (
    tester,
  ) async {
    final prices = FakePrices(days(DateTime.utc(2025, 3, 3), base: 100));
    await open(tester, prices, price: null, hidden: true);
    final box = tester.getRect(find.byType(HoldingPriceLine));
    for (var x = box.left + 2; x < box.right; x += 4) {
      for (var y = box.top; y < box.bottom; y += 10) {
        await tester.tapAt(Offset(x, y));
        await tester.pump();
        for (final bought in ['股', '筆', '這批', '這幾批', '@']) {
          expect(find.textContaining(bought), findsNothing, reason: bought);
        }
      }
    }
    // Nor a key for dots that are not drawn.
    expect(find.textContaining('買進'), findsNothing);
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
    final chart = find.byType(HoldingPriceLine);
    final box = tester.getRect(chart);
    await tester.tapAt(Offset(box.left + 4, box.center.dy));
    await tester.pump();
    for (var x = box.left + 2; x < box.right; x += 3) {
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
    final box = tester.getRect(find.byType(HoldingPriceLine));
    var found = false;
    for (var x = box.left + 2; x < box.right && !found; x += 2) {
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
      'close against; shown, a buy stands up in red with its sign', (
    tester,
  ) async {
    final prices = FakePrices(days(DateTime.utc(2025, 3, 3), base: 100));
    for (final hidden in [false, true]) {
      await open(tester, prices, price: null, hidden: hidden);
      expect(find.text('均價'), hidden ? findsNothing : findsOneWidget);
    }
    final box = tester.getRect(find.byType(HoldingPriceLine));
    await open(tester, prices, price: null);
    final lot = find.textContaining('這');
    for (var x = box.left + 2; x < box.right; x += 2) {
      for (var y = box.top; y < box.bottom; y += 6) {
        await tester.tapAt(Offset(x, y));
        await tester.pump();
        if (lot.evaluate().isNotEmpty) break;
      }
      if (lot.evaluate().isNotEmpty) break;
    }
    // Every buy is under the last close: each stands up.
    final stands = tester.widget<Text>(lot.last);
    expect(stands.data, contains('+'));
    expect(stands.style?.color, AppColors.rise);
  });

  // Review 146 MED-1: the buys' dots sat on their closes, under or over
  // today's: with amounts hidden they told a gain from a loss as the
  // average's line did. A book that bought at a trough and one that
  // bought at a crest of the same closes draw the same chart for 1年.
  testWidgets('review 146 MED-1: hidden, a book that gained and one that '
      'lost draw the same chart', (tester) async {
    final start = DateTime.utc(2025, 3, 3);
    // A wave of 120 days: crests at day 30 + 120k, troughs at 90 + 120k.
    final waves = PriceLine([
      for (var d = start; !d.isAfter(today); d = d.add(const Duration(days: 1)))
        (d, 600 + 200 * sin(d.difference(start).inDays * 2 * pi / 120)),
    ]);
    final close = {for (final (d, c) in waves) d: c};
    final trough = start.add(const Duration(days: 330));
    final crest = start.add(const Duration(days: 270));
    expect(close[trough]!, lessThan(close[today]!));
    expect(close[crest]!, greaterThan(close[today]!));
    Future<List<String>> drawn(DateTime bought, {required bool hidden}) async {
      await onScreen(
        tester,
        ListView(
          children: [
            HoldingPriceChart(
              today: today,
              record: keepFault,
              price: close[today],
              prices: FakePrices(waves),
              code: '2330',
              average: close[bought]!,
              buys: [trade('b', EntryType.buy, bought, 6000000, shares: 10000)],
              hidden: hidden,
            ),
          ],
        ),
      );
      await tester.tap(find.text('1年'));
      await tester.pumpAndSettle();
      final chart = find.byType(HoldingPriceLine);
      final canvas = _Drawn();
      for (final layer in tester.widgetList<CustomPaint>(
        find.descendant(of: chart, matching: find.byType(CustomPaint)),
      )) {
        layer.painter?.paint(canvas, tester.getSize(chart));
      }
      return canvas.calls;
    }

    final gained = await drawn(trough, hidden: true);
    expect(gained, isNotEmpty);
    expect(await drawn(crest, hidden: true), gained);
    // No circle but the last close's dot and the ring around it: a buy's
    // would be more, and no finger is down.
    expect(gained.where((c) => c.contains('drawCircle')), hasLength(2));
    expect(find.textContaining('買進'), findsNothing);
    // Shown, each book's buy is a dot where it was bought.
    expect(
      await drawn(crest, hidden: false),
      isNot(await drawn(trough, hidden: false)),
    );
  });
}

/// A canvas that keeps what is drawn on it, each call with what it was
/// given, so two charts can be set side by side.
class _Drawn implements Canvas {
  final calls = <String>[];

  String _arg(Object? a) => switch (a) {
    final Path path => 'path ${path.getBounds()}',
    final Paragraph _ => 'words',
    final Paint paint => 'paint ${paint.color} ${paint.strokeWidth}',
    _ => '$a',
  };

  @override
  dynamic noSuchMethod(Invocation invocation) {
    calls.add(
      '${invocation.memberName} '
      '${invocation.positionalArguments.map(_arg).join(', ')}',
    );
    return null;
  }
}
