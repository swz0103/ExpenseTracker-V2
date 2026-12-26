import 'package:design/charts/price_chart.dart';
import 'package:design/charts/price_pill.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_rates/ledger_rates.dart';
import 'package:ledger_rates/src/feature/rate_trend_chart.dart';

import '../support/screen.dart';

void main() {
  final chart = find.byWidgetPredicate((w) => w is PriceChart<Never>);
  int days(WidgetTester tester) =>
      tester.widget<PriceChart<Never>>(chart).points.length;

  testWidgets('the year, and a shorter span once picked, each with how far '
      'it moved', (tester) async {
    await onCard(
      tester,
      RateTrendChart(year: yearOfRates(from: 0.18, to: 0.2)),
    );
    expect(find.text('近一年'), findsOneWidget);
    expect(find.text('+11.1%'), findsOneWidget);
    expect(days(tester), 365);
    await tester.tap(find.text('1月'));
    await tester.pumpAndSettle();
    expect(find.text('近一個月'), findsOneWidget);
    expect(find.text('+0.8%'), findsOneWidget);
    expect(days(tester), 31);
  });

  testWidgets('it is read out from its first day to its last', (tester) async {
    await onCard(
      tester,
      RateTrendChart(year: yearOfRates(from: 0.18, to: 0.2)),
    );
    expect(
      find.bySemanticsLabel(
        RegExp(r'^走勢，近一年，從 2025.*到 2026.*最高 0\.2000，最低 0\.1800$'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('a finger reads the day under it against now, and lifted, the '
      'span is said again', (tester) async {
    await onCard(
      tester,
      RateTrendChart(year: yearOfRates(from: 0.18, to: 0.2)),
    );
    final box = tester.getRect(chart);
    final finger = await tester.startGesture(
      Offset(box.left + 4, box.center.dy),
    );
    await finger.moveBy(const Offset(30, 0));
    await tester.pumpAndSettle();
    final pill = tester.widget<PricePill>(find.byType(PricePill));
    expect(pill.more, startsWith('比現在便宜'));
    expect(double.parse(pill.price!), inInclusiveRange(0.18, 0.19));
    await finger.up();
    await tester.pumpAndSettle();
    expect(find.byType(PricePill), findsNothing);
    expect(find.text('近一年'), findsOneWidget);
  });

  testWidgets('a span with one day in it shows the whole, and another year '
      'is drawn anew', (tester) async {
    final sparse = RateLine([
      (DateTime.utc(2026, 5, 1), 30),
      (DateTime.utc(2026, 6, 1), 31),
      (latest, 33),
    ]);
    await onCard(tester, RateTrendChart(year: sparse));
    await tester.tap(find.text('1月'));
    await tester.pumpAndSettle();
    expect(days(tester), 3);
    await onCard(tester, RateTrendChart(year: yearOfRates()));
    expect(days(tester), 31);
  });

  testWidgets('its height is known before it is there', (tester) async {
    late double height;
    await onCard(
      tester,
      Builder(
        builder: (context) {
          height = RateTrendChart.heightOf(context);
          return RateTrendChart(year: yearOfRates());
        },
      ),
    );
    expect(tester.getSize(chart).height, closeTo(height, 0.5));
  });
}
