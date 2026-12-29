import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_reports/src/calc/report_period.dart';
import 'package:ledger_reports/src/feature/spent_under.dart';

import '../support/fake_reads.dart';
import '../support/fake_source.dart';

void main() {
  testWidgets('a category\'s entries of the period, with how many and how '
      'much; one opens, and the sheet goes', (tester) async {
    final nav = FakeNav();
    final book = bookOf(
      FakeReads([
        spend(DateTime.utc(2026, 2, 3), 3000, '飲食'),
        spend(DateTime.utc(2026, 2, 9), 500, '飲食'),
        spend(DateTime.utc(2026, 2, 9), 800, '交通'),
        spend(DateTime.utc(2026, 3, 1), 70, '飲食'),
      ], today: DateTime.utc(2026, 3, 5)),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showSpentUnder(
              context,
              book: book,
              nav: nav,
              name: '飲食',
              period: ReportPeriod.of(
                ReportSpan.month,
                DateTime.utc(2026, 2, 3),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('飲食'), findsOneWidget);
    expect(find.text('2026 年 2 月 · 2 筆 · 3,500'), findsOneWidget);
    expect(find.textContaining('row '), findsNWidgets(2));
    await tester.tap(find.textContaining('row ').first);
    await tester.pumpAndSettle();
    expect(nav.asked.single, startsWith('show '));
    expect(find.textContaining('row '), findsNothing);
  });
}
