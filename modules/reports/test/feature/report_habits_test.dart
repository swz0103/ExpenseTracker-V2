import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_reports/src/calc/report.dart';
import 'package:ledger_reports/src/calc/report_period.dart';
import 'package:ledger_reports/src/feature/report_habits.dart';

import '../support/fake_reads.dart';
import '../support/fake_source.dart';

void main() {
  testWidgets('each habit section shows its figures: the busiest weekday, '
      'the merchants gone to most, and each tag', (tester) async {
    final today = DateTime.utc(2026, 9, 30);
    final reads = FakeReads([
      // Wednesday 9/2: A, 300, tagged x.
      spend(DateTime.utc(2026, 9, 2), 300, '飲食', merchant: 'A', tags: ['x']),
      // Thursdays 9/3 and 9/10: B twice, 400 in all.
      spend(DateTime.utc(2026, 9, 3), 150, '飲食', merchant: 'B'),
      spend(DateTime.utc(2026, 9, 10), 250, '飲食', merchant: 'B'),
    ], today: today);
    final report = Report.of(
      ReportPeriod.of(ReportSpan.month, today),
      source: reads,
      today: today,
    );
    final book = bookOf(reads);
    tester.view.physicalSize = const Size(1080, 6000);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: [
              ...highlightsSection(book, report),
              ...merchantsSection(book, report),
              ...weekdaysSection(report),
              ...tagsSection(book, report),
            ],
          ),
        ),
      ),
    );
    // Thursday took 400, Wednesday 300.
    expect(find.text('週四'), findsWidgets);
    expect(find.text('這段時間共 400'), findsOneWidget);
    // B was gone to most: twice, 200 each time; then A.
    expect(find.text('這 2 家 · 合計 700'), findsOneWidget);
    expect(find.textContaining('每次約 200'), findsWidgets);
    expect(find.textContaining('每次約 300'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('B').first).dy,
      lessThan(tester.getTopLeft(find.text('A').last).dy),
    );
    // The tag, its spending and its entries.
    expect(find.text('#x'), findsOneWidget);
    expect(find.text('300'), findsWidgets);
  });
}
