import 'package:design/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_investments/src/feature/holding_price_line.dart';
import 'package:ledger_investments/src/feature/holding_price_paint.dart';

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
            reading: (read) => Text(
              read.buys != null ? '買' : '${read.day?.day}',
              key: const ValueKey('reading'),
            ),
          ),
        ),
      );
      return finger;
    }

    /// Where the line has its points on the screen.
    List<Offset> placed(WidgetTester tester) {
      final chart = find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is PriceLinePainter,
      );
      final line =
          tester.widget<CustomPaint>(chart).painter! as PriceLinePainter;
      return [
        for (final p in line.placesIn(tester.getSize(chart)))
          tester.getTopLeft(chart) + p,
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
      await tester.tapAt(Offset(places[7].dx + 3, chart.top + 60));
      await tester.pump();
      expect(finger.value, (day: days[7], buys: null));
      expect(mark(tester).at, places[7] - chart.topLeft);
      expect(mark(tester).buy, isFalse);
    });

    testWidgets('a tap keeps its reading until tapped again; a drag lets go '
        'at its end; the reading stands over the finger, whole', (
      tester,
    ) async {
      final finger = await open(tester);
      const nothing = (day: null, buys: null);
      final places = placed(tester);
      final reading = find.byKey(const ValueKey('reading'));
      final chart = tester.getRect(find.byType(HoldingPriceLine));
      Offset over(int i) => Offset(places[i].dx, chart.top + 60);
      expect(tester.widget<Text>(reading).data, 'null');
      await tester.tapAt(over(6));
      await tester.pump();
      expect(finger.value.day, days[6]);
      expect(tester.getCenter(reading).dx, closeTo(places[6].dx, 1));
      await tester.tapAt(over(6));
      await tester.pump();
      expect(finger.value, nothing);

      final drag = await tester.startGesture(over(5));
      await drag.moveBy(const Offset(30, 0));
      await drag.moveTo(Offset(chart.left, chart.top + 60));
      await tester.pump();
      expect(finger.value.day, days[0]);
      expect(tester.getRect(reading).left, greaterThanOrEqualTo(chart.left));
      await drag.up();
      await tester.pump();
      expect(finger.value, nothing);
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

  testWidgets('under it how many times was bought, and that it ends on the '
      'last close; not read out', (tester) async {
    final semantics = tester.ensureSemantics();
    await onScreen(tester, const HoldingPriceLegend(buys: 2, last: false));
    expect(find.text('買進 2 次'), findsOneWidget);
    expect(find.textContaining('收盤'), findsNothing);
    expect(find.bySemanticsLabel(RegExp('買進')), findsNothing);
    await onScreen(tester, const HoldingPriceLegend(buys: 0, last: true));
    expect(find.textContaining('買進'), findsNothing);
    expect(find.text('線到最後收盤'), findsOneWidget);
    semantics.dispose();
  });
}
