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

  test('R92-8: a stretch whose refunds outweigh its spending has no bar '
      'below the baseline', () {
    expect(barHeight(-500, 1000, 100), 0);
    expect(barHeight(0, 1000, 100), 0);
    expect(barHeight(500, 1000, 100), 50);
    expect(barHeight(500, 0, 100), 0);
  });

  testWidgets('R92-8: dragging over no stretches chooses none and does not '
      'throw', (tester) async {
    int? picked;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PeriodBars(
            buckets: const [],
            selected: null,
            onSelect: (i) => picked = i,
          ),
        ),
      ),
    );
    final center = tester.getCenter(find.byType(PeriodBars));
    await tester.dragFrom(center, const Offset(40, 0));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(picked, isNull);
  });

  testWidgets('R92-8: refunds outweighing a week paint without throwing', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PeriodBars(
            buckets: const [
              PeriodBucket('1', 300, -800),
              PeriodBucket('2', 0, 500),
            ],
            selected: null,
            onSelect: (_) {},
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });
}
