import 'dart:collection';

import 'package:design/design_system.dart' show Segments;
import 'package:design/paint.dart';
import 'package:domain/investments.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_investments/src/feature/holding_price_chart.dart';
import 'package:ledger_investments/src/feature/holding_price_line.dart';

import '../support/fake_investments.dart';

/// The buys, counting each read of one (its date read with it).
final class CountedBuys extends ListBase<Entry> {
  CountedBuys(this._all);

  final List<Entry> _all;
  var reads = 0;

  @override
  int get length => _all.length;

  @override
  set length(int _) => throw UnsupportedError('fixed');

  @override
  Entry operator [](int i) {
    reads++;
    return _all[i];
  }

  @override
  void operator []=(int i, Entry e) => throw UnsupportedError('fixed');
}

void main() {
  final today = DateTime.utc(2026, 10, 9);

  // Review 155 R155-2: a finger dragged along ten years of closes with a
  // buy each month reads no buy, builds nothing but the reading and the
  // mark under the finger, and lays out no word.
  testWidgets('R155-2: a drag reads no buy and builds only what moves', (
    tester,
  ) async {
    final from = DateTime.utc(today.year - 10, today.month, today.day);
    final closes = PriceLine([
      for (var d = from; !d.isAfter(today); d = d.add(const Duration(days: 1)))
        if (d.weekday <= 5) (d, 500 + d.difference(from).inDays * 0.1),
    ]);
    final buys = CountedBuys([
      for (var i = 0; i < 120; i++)
        trade(
          'b$i',
          EntryType.buy,
          DateTime.utc(from.year, from.month + i, 5),
          10000,
          shares: 20,
        ),
    ]);
    await onScreen(
      tester,
      ListView(
        children: [
          HoldingPriceChart(
            today: today,
            record: keepFault,
            price: 610,
            prices: FakePrices(closes),
            code: '2330',
            average: 520,
            buys: buys,
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
    final rebuilt = <String, int>{};
    final laidOut = debugLaidOutText = [];
    addTearDown(() => debugLaidOutText = null);
    buys.reads = 0;
    debugOnRebuildDirtyWidget = (e, _) {
      final type = e.widget.runtimeType.toString();
      rebuilt[type] = (rebuilt[type] ?? 0) + 1;
    };
    final chart = find.byType(HoldingPriceLine);
    final finger = await tester.startGesture(
      tester.getTopLeft(chart) + const Offset(10, 60),
    );
    await tester.pump();
    for (var i = 0; i < 30; i++) {
      await finger.moveBy(const Offset(8, 0));
      await tester.pump();
    }
    debugOnRebuildDirtyWidget = null;
    // The reading follows the finger: no longer the span's own words.
    expect(find.text('買進至今'), findsNothing);
    await finger.up();
    await tester.pump();
    expect(find.text('買進至今'), findsOneWidget);
    expect(buys.reads, 0, reason: 'buys read while dragging');
    expect(rebuilt['Segments'] ?? 0, 0);
    expect(rebuilt['HoldingPriceLegend'] ?? 0, 0);
    // The line under the mark is not painted again: the finger's mark has
    // no words, so none is laid out.
    expect(rebuilt['HoldingPriceLine'] ?? 0, 0);
    expect(laidOut, isEmpty);
    // A span picked anew reads each buy a bounded number of times.
    buys.reads = 0;
    await tester.tap(find.text('1年'));
    await tester.pumpAndSettle();
    expect(buys.reads, lessThanOrEqualTo(2 * buys.length));
    // That line's months are laid out, and let go once painted.
    expect(laidOut, isNotEmpty);
    expect(laidOut.where((p) => !p.debugDisposed), isEmpty);
    expect(find.byType(Segments), findsOneWidget);
  });
}
