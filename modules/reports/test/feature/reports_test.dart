import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_reports/src/calc/report_period.dart';
import 'package:ledger_reports/src/feature/reports.dart';

import '../support/fake_reads.dart';
import '../support/fake_source.dart';

void main() {
  test('a report of the book, and its 預定 row only when it has some', () {
    final today = DateTime.utc(2026, 9, 10);
    final reads = FakeReads([
      spend(DateTime.utc(2026, 9, 2), 300, '飲食'),
      spend(DateTime.utc(2026, 9, 20), 70, '飲食'),
    ], today: today);
    final period = ReportPeriod.of(ReportSpan.month, today);
    final report = reportOf(reads, period, today);
    expect(report.expense, 300);
    expect(reportPlannedRow(bookOf(reads), report), isNotNull);
    final (entries, total) = reportSpentUnder(bookOf(reads), '飲食', period);
    expect((entries.length, total), (1, 300));
    final none = reportOf(FakeReads(const [], today: today), period, today);
    expect(reportPlannedRow(bookOf(reads), none), isNull);
  });
}
