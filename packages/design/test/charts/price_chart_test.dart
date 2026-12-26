import 'package:design/charts/price_chart.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('a finger', () {
    // Ten days, a dollar a day, bought on the fourth.
    final days = [for (var i = 0; i < 10; i++) DateTime.utc(2026, 10, 1 + i)];
    final points = [
      for (final (i, day) in days.indexed) (day: day, value: 50000 + 100 * i),
    ];
    const bought = ['1,000 股'];

    Future<ValueNotifier<PriceFinger<String>>> open(WidgetTester tester) async {
      final finger = ValueNotifier<PriceFinger<String>>((
        day: null,
        buys: null,
      ));
      addTearDown(finger.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(),
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: PriceChart<String>(
                points: points,
                written: (price, {step}) => '${price / 100}',
                guide: (value: 50300, words: '均價 503'),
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
      final chart = tester.getRect(find.byType(PriceChart<String>));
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
      final chart = tester.getRect(find.byType(PriceChart<String>));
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
          places[3] - tester.getTopLeft(find.byType(PriceChart<String>)),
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
}
