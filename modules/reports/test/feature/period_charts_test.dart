import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_reports/feature/period_charts.dart';

void main() {
  testWidgets('the bars of the stretches pick one when tapped', (tester) async {
    int? picked;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PeriodBars(
            buckets: const [
              PeriodBucket('1', 300, 100),
              PeriodBucket('2', 0, 500),
              PeriodBucket('3', 0, 0, ahead: true),
            ],
            selected: null,
            onSelect: (i) => picked = i,
          ),
        ),
      ),
    );
    await tester.tapAt(tester.getCenter(find.byType(PeriodBars)));
    expect(picked, isNotNull);
  });
}
