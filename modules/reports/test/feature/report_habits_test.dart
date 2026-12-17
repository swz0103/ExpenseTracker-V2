import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_reports/src/calc/report.dart';
import 'package:ledger_reports/src/calc/report_period.dart';
import 'package:ledger_reports/src/feature/report_habits.dart';

import '../support/fake_reads.dart';
import '../support/fake_source.dart';

void main() {
  test('each habit section heads its rows', () {
    final today = DateTime.utc(2026, 9, 30);
    final reads = FakeReads([
      spend(DateTime.utc(2026, 9, 2), 300, '飲食', merchant: 'A', tags: ['x']),
    ], today: today);
    final report = Report.of(
      ReportPeriod.of(ReportSpan.month, today),
      source: reads,
      today: today,
    );
    final book = bookOf(reads);
    expect(highlightsSection(book, report), isNotEmpty);
    expect(merchantsSection(book, report), isNotEmpty);
    expect(weekdaysSection(report), isNotEmpty);
    expect(tagsSection(book, report), isNotEmpty);
  });
}
