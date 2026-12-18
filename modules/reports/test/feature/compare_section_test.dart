import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_reports/src/calc/report_period.dart';
import 'package:ledger_reports/src/feature/compare_section.dart';

import '../support/fake_reads.dart';
import '../support/fake_source.dart';

void main() {
  testWidgets('October set against 9/1–9/30, then 2025/10/1–10/31, with '
      'each sum and the categories that moved', (tester) async {
    final today = DateTime.utc(2026, 10, 31);
    final reads = FakeReads([
      // October: 900 on 交通, 100 earned.
      spend(DateTime.utc(2026, 10, 1), 900, '交通'),
      earn(DateTime.utc(2026, 10, 31), 100),
      // September, its first and last day in, the days around it out.
      spend(DateTime.utc(2026, 8, 31), 7000, '飲食'),
      spend(DateTime.utc(2026, 9, 1), 200, '飲食'),
      spend(DateTime.utc(2026, 9, 30), 100, '飲食'),
      // October a year before, its days only.
      spend(DateTime.utc(2025, 9, 30), 5000, '交通'),
      spend(DateTime.utc(2025, 10, 31), 40, '飲食'),
      spend(DateTime.utc(2025, 11, 1), 6000, '飲食'),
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
    Finder line(String text) => find.textContaining(text, findRichText: true);
    // 上一期: September's 300 spent and nothing earned.
    expect(line('900 ／上一期 300'), findsOneWidget);
    expect(line('100 ／上一期 0'), findsOneWidget);
    expect(find.text('變化最多的分類'), findsOneWidget);
    expect(find.text('+900'), findsOneWidget);
    expect(find.text('−300'), findsOneWidget);
    await tester.tap(find.text('去年同期'));
    await tester.pumpAndSettle();
    // 去年: only 2025/10/31's 40.
    expect(line('900 ／去年 40'), findsOneWidget);
    expect(line('100 ／去年 0'), findsOneWidget);
    expect(find.text('−40'), findsOneWidget);
  });
}
