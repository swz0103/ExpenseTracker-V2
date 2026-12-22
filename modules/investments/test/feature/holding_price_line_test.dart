import 'package:design/charts/trend_line.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_investments/src/feature/holding_price_line.dart';

import '../support/fake_investments.dart';

void main() {
  test('a price is placed to the cent, halves away from zero', () {
    expect(HoldingPriceLine.hundredths(505.15), 50515);
    // 1.005 is a hair under in binary; a price is as it is written.
    expect(HoldingPriceLine.hundredths(1.005), 101);
    expect(HoldingPriceLine.hundredths(0), 0);
  });

  group('a finger', () {
    // Ten days, a dollar a day, bought on the fourth.
    final days = [for (var i = 0; i < 10; i++) DateTime.utc(2026, 10, 1 + i)];
    final points = [
      for (final (i, day) in days.indexed) (day: day, value: 50000 + 100 * i),
    ];
    final bought = [trade('b', EntryType.buy, days[3], 503000, shares: 1000)];

    Future<ValueNotifier<PriceFinger>> open(WidgetTester tester) async {
      final finger = ValueNotifier<PriceFinger>((day: null, buys: null));
      addTearDown(finger.dispose);
      await onScreen(
        tester,
        Align(
          alignment: Alignment.topLeft,
          child: HoldingPriceLine(
            points: points,
            average: 503,
            buys: {days[3]: bought},
            color: AppColors.rise,
            spoken: '走勢圖',
            finger: finger,
          ),
        ),
      );
      return finger;
    }

    /// Where the line has its points on the screen.
    List<Offset> placed(WidgetTester tester) {
      final chart = tester.getRect(find.byType(HoldingPriceLine));
      return [
        for (final p in TrendPainter(
          points: points,
          color: AppColors.rise,
          guide: 50300,
        ).placesIn(chart.size))
          chart.topLeft + p,
      ];
    }

    PriceFingerPainter mark(WidgetTester tester) => tester
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((p) => p.painter)
        .whereType<PriceFingerPainter>()
        .single;

    testWidgets('reads the day nearest under it, and marks it there', (
      tester,
    ) async {
      final finger = await open(tester);
      expect(mark(tester).at, isNull);
      final places = placed(tester);
      final chart = tester.getRect(find.byType(HoldingPriceLine));
      await tester.tapAt(Offset(places[7].dx + 3, chart.top + 20));
      await tester.pump();
      expect(finger.value, (day: days[7], buys: null));
      expect(mark(tester).at, places[7] - chart.topLeft);
      expect(mark(tester).buy, isFalse);
    });

    testWidgets(
      'within reach of a circle reads its buys, and marks it larger',
      (tester) async {
        final finger = await open(tester);
        final places = placed(tester);
        await tester.tapAt(places[3] + const Offset(6, 8));
        await tester.pump();
        expect(finger.value.day, isNull);
        expect(finger.value.buys, bought);
        expect(mark(tester).buy, isTrue);
        expect(
          mark(tester).at,
          places[3] - tester.getTopLeft(find.byType(HoldingPriceLine)),
        );
      },
    );

    testWidgets('is read as one line, told apart from what is over it', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await open(tester);
      expect(find.bySemanticsLabel('走勢圖'), findsOneWidget);
      semantics.dispose();
    });
  });

  testWidgets('the legend names only what is drawn, and is not read out', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    for (final drawn in [true, false]) {
      await onScreen(
        tester,
        HoldingPriceLegend(
          color: AppColors.rise,
          average: drawn,
          buys: drawn,
          last: '現價',
          range: drawn ? '最高 509 · 最低 500' : null,
        ),
      );
      final named = drawn ? findsOneWidget : findsNothing;
      expect(find.text('均價'), named);
      expect(find.text('買進（點一下看那批）'), named);
      expect(find.text('現價'), findsOneWidget);
      expect(find.text('最高 509 · 最低 500'), named);
      expect(find.bySemanticsLabel(RegExp('均價|現價|最高')), findsNothing);
    }
    semantics.dispose();
  });
}
