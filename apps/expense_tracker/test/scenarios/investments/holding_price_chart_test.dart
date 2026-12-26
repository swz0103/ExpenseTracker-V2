/// Checks a holding's price chart: it reads the closes the exchanges gave
/// over the span picked, a finger on the line reads that day's close or,
/// on a buy, that buy and how it stands now, and without a connection or
/// closes it says so.
library;

import 'dart:async';

import 'package:design/charts/price_chart.dart';
import 'package:design/theme.dart';
import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/navigation/nav.dart';
import 'package:expense_tracker/src/core/platform/sync_job.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_investments/testing.dart';

import '../../support/investments_pages.dart';
import '../../support/places.dart';

/// Closes from the exchanges: one a day, rising by one each day, from
/// [start]; [asked] keeps each span asked for.
final class _Prices extends SyncJob implements PriceHistory {
  _Prices(this.start, {this.empty = false}) : super('收盤價');

  final DateTime start;
  final bool empty;
  final asked = <DateTime>[];

  @override
  Future<void> refresh({bool force = false}) async {}

  @override
  Future<PriceLine> history(
    String code,
    DateTime from, {
    void Function(PriceLine closes)? onPartial,
  }) async {
    asked.add(from);
    if (empty) return PriceLine.none;
    return PriceLine([
      for (var i = 0; i < 700; i++)
        (DateTime.utc(start.year, start.month, start.day + i), 500.0 + i),
    ]);
  }
}

/// A line that fills in: the days since August at once, then, once
/// [more] completes, the days since June as well.
final class _Filling extends SyncJob implements PriceHistory {
  _Filling(this.today) : super('收盤價');

  final DateTime today;
  final more = Completer<void>();

  PriceLine since(DateTime from) => PriceLine([
    for (var d = from; !d.isAfter(today); d = d.add(const Duration(days: 1)))
      (d, 500.0 + d.difference(DateTime.utc(2026)).inDays),
  ]);

  @override
  Future<void> refresh({bool force = false}) async {}

  @override
  Future<PriceLine> history(
    String code,
    DateTime from, {
    void Function(PriceLine closes)? onPartial,
  }) async {
    onPartial?.call(since(DateTime.utc(2026, 8)));
    await more.future;
    return since(DateTime.utc(2026, 6));
  }
}

/// What the feed draws while the older days are not yet read (D137): a
/// month's average (500) at each older month's start, then the last three
/// months day by day, 600 up.
final class _Mixed extends SyncJob implements PriceHistory {
  _Mixed(this.today) : super('收盤價');

  final DateTime today;

  /// The line last given.
  PriceLine line = PriceLine.none;

  @override
  Future<void> refresh({bool force = false}) async {}

  @override
  Future<PriceLine> history(
    String code,
    DateTime from, {
    void Function(PriceLine closes)? onPartial,
  }) async {
    final daily = DateTime.utc(today.year, today.month - 2);
    final months = [
      for (
        var m = DateTime.utc(from.year, from.month);
        m.isBefore(daily);
        m = DateTime.utc(m.year, m.month + 1)
      )
        m,
    ];
    return line = PriceLine([
      for (final m in months) (m, 500.0),
      for (var d = daily; !d.isAfter(today); d = d.add(const Duration(days: 1)))
        if (d.weekday <= DateTime.friday)
          (d, 600.0 + d.difference(daily).inDays),
    ], averages: months.toSet());
  }
}

/// Month averages from [first]'s month at first (D137), then every day
/// from [first] once [more] completes (review 77, 3).
final class _AveragesThenDays extends SyncJob implements PriceHistory {
  _AveragesThenDays(this.first, this.today) : super('收盤價');

  final DateTime first;
  final DateTime today;
  final more = Completer<void>();

  @override
  Future<void> refresh({bool force = false}) async {}

  @override
  Future<PriceLine> history(
    String code,
    DateTime from, {
    void Function(PriceLine closes)? onPartial,
  }) async {
    final months = [
      for (
        var m = DateTime.utc(first.year, first.month);
        !m.isAfter(today);
        m = DateTime.utc(m.year, m.month + 1)
      )
        m,
    ];
    onPartial?.call(
      PriceLine([for (final m in months) (m, 500.0)], averages: months.toSet()),
    );
    await more.future;
    final day = DateTime.utc(first.year, first.month, first.day);
    return PriceLine([
      for (var d = day; !d.isAfter(today); d = d.add(const Duration(days: 1)))
        (d, 600.0),
    ]);
  }
}

/// [words] in the reading over the line, not in the records under it.
Finder read(Pattern words) => find.descendant(
  of: find.byType(HoldingPriceReading),
  matching: find.textContaining(words),
);

void main() {
  late Ledger ledger;
  setUp(() => ledger = demoLedger());

  Future<void> open(WidgetTester tester, {SyncJob? market}) async {
    tester.view.physicalSize = const Size(420, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: Scaffold(
          body: holdingPage(
            ledger,
            Nav(
              open: (_) {},
              back: () {},
              compose: ({type = EntryType.expense, entry, draft}) async {},
              showEntry: (_) {},
              market: market,
            ),
            '2330',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// The first buy of 2330 and when the closes begin, well before it.
  Entry firstBuy() => ledger.entryQueryService
      .tradesOf('2330')
      .where((e) => e.type == EntryType.buy)
      .reduce((a, b) => a.date.isBefore(b.date) ? a : b);

  testWidgets('everything since the first buy is shown first, with how far '
      'the price moved', (tester) async {
    final start = DateTime.utc(2025);
    final prices = _Prices(start);
    await open(tester, market: prices);
    final from = firstBuy().date;
    expect(prices.asked.single, from);
    expect(find.text('買進至今'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^走勢圖')), findsOneWidget);
    // From the close of the first buy's day to the last one given.
    final first = 500.0 + from.difference(start).inDays;
    const last = 500.0 + 699;
    final moved = ((last - first) * 100 / first).toStringAsFixed(1);
    expect(find.text('+$moved%'), findsOneWidget);
  });

  testWidgets('the last three months are asked for when picked', (
    tester,
  ) async {
    final prices = _Prices(DateTime.utc(2025));
    await open(tester, market: prices);
    await go(tester, ['3月']);
    expect(prices.asked.last, DateTime.utc(2026, 7, 4));
    expect(find.text('這段期間'), findsOneWidget);
  });

  testWidgets('a finger on the line reads the close of that day', (
    tester,
  ) async {
    await open(tester, market: _Prices(DateTime.utc(2025)));
    await go(tester, ['3月']);
    final chart = find.bySemanticsLabel(RegExp('^走勢圖'));
    await tester.tapAt(tester.getTopLeft(chart) + const Offset(2, 100));
    await tester.pumpAndSettle();
    expect(find.textContaining('比均價 '), findsOneWidget);
    expect(find.text('這段期間'), findsNothing);
  });

  testWidgets('over all of it, a finger on a buy reads that buy', (
    tester,
  ) async {
    final buy = firstBuy();
    final prices = _Prices(buy.date);
    await open(tester, market: prices);
    expect(prices.asked.last, buy.date);
    // The first close is the first buy's day: a finger anywhere up the
    // left edge, where its dot is, reads it.
    final chart = find.bySemanticsLabel(RegExp('^走勢圖'));
    final corner = tester.getTopLeft(chart);
    for (var y = 0.0; y < 190; y += 20) {
      await tester.tapAt(corner + Offset(1, y));
      await tester.pumpAndSettle();
      if (read(RegExp('^買進 .* 股')).evaluate().isNotEmpty) break;
    }
    expect(find.text('買進 ${buy.shares} 股'), findsOneWidget);
  });

  testWidgets('a month and a year are asked for as they are picked', (
    tester,
  ) async {
    final prices = _Prices(DateTime.utc(2025));
    await open(tester, market: prices);
    await go(tester, ['1月']);
    await go(tester, ['1年']);
    expect(prices.asked.skip(1), [
      DateTime.utc(2026, 9, 4),
      DateTime.utc(2025, 10, 4),
    ]);
  });

  testWidgets('a span with no closes says so', (tester) async {
    await open(tester, market: _Prices(DateTime.utc(2025), empty: true));
    expect(find.text('這段期間沒有收盤價'), findsOneWidget);
  });

  testWidgets('without the exchanges there is no line', (tester) async {
    await open(tester);
    expect(find.text('連上證交所、櫃買中心後才有走勢'), findsOneWidget);
  });

  testWidgets('R72-2: month averages are placed by date, read as 均價, keep '
      'the buys in them and the month the span starts in', (tester) async {
    final prices = _Mixed(ledger.today);
    await open(tester, market: prices);
    final line = prices.line;
    final buy = firstBuy();
    // The first buy's month keeps its average, the line's first point.
    expect(line.first.$1, DateTime.utc(buy.date.year, buy.date.month));
    // So the change since the first buy starts from it, and says so: a
    // rough change from that month's average (review 74 #1).
    final moved = ((line.last.$2 - 500) * 100 / 500).toStringAsFixed(1);
    expect(find.text('≈+$moved%'), findsOneWidget);
    expect(
      find.text('自 ${buy.date.year}/${buy.date.month} 月均價'),
      findsOneWidget,
    );
    expect(find.text('買進至今'), findsNothing);
    // Each point is as far across as its day is in time, not as its place
    // in the list: a month's average takes a month's width.
    final drawn = tester
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((paint) => paint.painter)
        .whereType<PriceLinePainter>()
        .single;
    expect([for (final p in drawn.points) p.day], [for (final c in line) c.$1]);
    final places = drawn.placesIn(const Size(320, 180));
    final span = line.last.$1.difference(line.first.$1).inDays;
    for (final (i, (day, _)) in line.indexed) {
      expect(
        (places[i].dx - places.first.dx) / (places.last.dx - places.first.dx),
        closeTo(day.difference(line.first.$1).inDays / span, 1e-6),
        reason: '$day',
      );
    }
    // A finger 5% across, by time well into the averages, reads one.
    final chart = find.bySemanticsLabel(RegExp('^走勢圖'));
    final box = tester.getRect(chart);
    await tester.tapAt(box.topLeft + Offset(box.width * 0.05, 100));
    await tester.pumpAndSettle();
    expect(find.textContaining(RegExp(r'^202\d/\d+ 月均價$')), findsOneWidget);
    expect(find.text('500'), findsOneWidget);
    // The first buy, in an averaged month, has its dot on that month's
    // point, at the left edge, and a finger on it reads that buy.
    for (var y = 0.0; y < 190; y += 10) {
      await tester.tapAt(box.topLeft + Offset(1, y));
      await tester.pumpAndSettle();
      if (read(RegExp('^買進 .* 股')).evaluate().isNotEmpty) break;
    }
    expect(find.text('買進 ${buy.shares} 股'), findsOneWidget);
  });

  testWidgets('review 72 #4: the line filling in keeps the close under the '
      'finger', (tester) async {
    final prices = _Filling(ledger.today);
    await open(tester, market: prices);
    final chart = find.bySemanticsLabel(RegExp('^走勢圖'));
    final box = tester.getRect(chart);
    await tester.tapAt(box.topLeft + Offset(box.width * 0.6, 40));
    await tester.pump();
    final day = read(RegExp(r'^202\d/\d+/\d+$'));
    expect(day, findsOneWidget);
    final before = (day.evaluate().single.widget as Text).data;
    prices.more.complete();
    await tester.pumpAndSettle();
    expect(read(before!), findsOneWidget);
  });

  group('R26: a span picked on a day later months lack starts on their '
      'last day', () {
    for (final (today, span, from) in [
      // 31 Mar 2027, a month back: February 2027 has 28 days.
      (DateTime.utc(2027, 3, 31), '1月', DateTime.utc(2027, 2, 28)),
      // 31 Dec 2026, three months back: September has 30 days.
      (DateTime.utc(2026, 12, 31), '3月', DateTime.utc(2026, 9, 30)),
      // 29 Feb 2028, a year back: February 2027 has 28 days.
      (DateTime.utc(2028, 2, 29), '1年', DateTime.utc(2027, 2, 28)),
    ]) {
      testWidgets('$span on $today', (tester) async {
        ledger = demoLedger(today: today);
        final prices = _Prices(DateTime.utc(2025));
        await open(tester, market: prices);
        await go(tester, [span]);
        expect(prices.asked.last, from);
      });
    }
  });

  testWidgets('review 77, 3 and 4: a buy picked on a month\'s average is '
      'grouped again on its own day once the days are read', (tester) async {
    final buy = firstBuy();
    final prices = _AveragesThenDays(buy.date, ledger.today);
    await open(tester, market: prices);
    final box = tester.getRect(find.bySemanticsLabel(RegExp('^走勢圖')));
    for (var y = 0.0; y < 190; y += 10) {
      await tester.tapAt(box.topLeft + Offset(1, y));
      await tester.pump();
      if (read(RegExp('^買進 .* 股')).evaluate().isNotEmpty) break;
    }
    expect(read(RegExp('^買進 .* 股')), findsOneWidget);
    prices.more.complete();
    await tester.pumpAndSettle();
    // Only the buys of its own day stay picked, read by their full date.
    expect(
      find.textContaining('${buy.date.year}/${buy.date.month}/${buy.date.day}'),
      findsWidgets,
    );
    expect(find.text('買進 ${buy.shares} 股'), findsOneWidget);
  });
}
