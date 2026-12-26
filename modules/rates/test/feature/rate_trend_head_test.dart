import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_rates/src/feature/rate_move.dart';
import 'package:ledger_rates/src/feature/rate_trend_head.dart';

import '../support/screen.dart';

void main() {
  testWidgets('what one unit is worth, and how far it moved', (tester) async {
    await onCard(
      tester,
      const RateTrendHead(code: 'JPY', name: '日圓', worth: 0.2042, move: -0.008),
    );
    expect(find.text('1 日圓'), findsOneWidget);
    expect(find.text('0.2042'), findsOneWidget);
    expect(find.text('0.8%'), findsOneWidget);
    expect(
      tester.getSemantics(find.text('0.2042')),
      isSemantics(label: '1 日圓\n0.2042\n比上週跌 0.8%'),
    );
    expect(tester.getSize(find.byType(RateTrendHead)).height, 148);
  });

  testWidgets('with no rate, its name and a dash', (tester) async {
    await onCard(
      tester,
      const RateTrendHead(code: 'EUR', name: '歐元', worth: null, move: null),
    );
    expect(find.text('歐元'), findsOneWidget);
    expect(find.text('—'), findsOneWidget);
    expect(find.byType(RateMove), findsNothing);
  });

  testWidgets('with large text it grows with its words', (tester) async {
    await onCard(
      tester,
      const RateTrendHead(code: 'JPY', name: '日圓', worth: 0.2042, move: 0.01),
      scale: 2,
    );
    expect(tester.getSize(find.byType(RateTrendHead)).height, greaterThan(200));
    expect(tester.takeException(), isNull);
    expect(
      tester.getRect(find.text('比上週')).bottom,
      lessThan(tester.getRect(find.byType(ClipRRect)).bottom - 48),
    );
  });
}
