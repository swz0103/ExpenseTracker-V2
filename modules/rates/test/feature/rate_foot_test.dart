import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_rates/src/calc/rate_days.dart';
import 'package:ledger_rates/src/feature/rate_foot.dart';

import '../support/screen.dart';

void main() {
  final friday = DateTime.utc(2026, 10, 2);
  final sunday = DateTime.utc(2026, 10, 4);
  final days =
      RateDays([
        RatesOn(friday, const {'JPY': 0.2, 'PLN': 8.1}),
      ]).withNow(
        RatesOn(
          sunday,
          const {'JPY': 0.2042},
          at: {'JPY': DateTime(2026, 10, 4, 6, 15)},
        ),
      );

  testWidgets('whose rate it is and of when: of the moment, or a day of the '
      'central banks', (tester) async {
    await onCard(tester, RateFoot(days: days, code: 'JPY'));
    expect(find.text('漲跌比上週 · 即匯站 10/4 06:15'), findsOneWidget);
    await onCard(tester, RateFoot(days: days, code: 'PLN'));
    expect(find.text('漲跌比上週 · 10/2 各國央行公布的中間價'), findsOneWidget);
  });

  testWidgets('with no rate of it, nothing', (tester) async {
    await onCard(tester, RateFoot(days: days, code: 'XYZ'));
    expect(find.byType(Text), findsNothing);
  });
}
