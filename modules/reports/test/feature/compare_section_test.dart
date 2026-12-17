import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_reports/src/calc/report_period.dart';
import 'package:ledger_reports/src/feature/compare_section.dart';

import '../support/fake_reads.dart';
import '../support/fake_source.dart';

void main() {
  testWidgets('two periods side by side, against each choice', (tester) async {
    final today = DateTime.utc(2026, 10, 31);
    final reads = FakeReads([
      spend(DateTime.utc(2026, 9, 2), 300, '飲食'),
      spend(DateTime.utc(2026, 10, 2), 900, '交通'),
      spend(DateTime.utc(2025, 10, 2), 100, '飲食'),
    ], today: today);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: CompareSection(
              book: bookOf(reads),
              period: ReportPeriod.of(ReportSpan.month, today),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('變化最多的分類'), findsOneWidget);
    await tester.tap(find.text('去年同期'));
    await tester.pumpAndSettle();
    expect(find.text('變化最多的分類'), findsOneWidget);
  });
}
