import 'package:ledger_reports/calc/period_tally.dart';
import 'package:ledger_reports/calc/report.dart' show ReportSource;

import '../../core/ledger/ledger.dart';

/// The book as the reports module reads it ([ReportSource]), over the
/// app's [ledger]: its report service's month tallies and sums, the
/// balance service's net worth, a month's entries and the categories'
/// parents, each the one place that figure is decided.
final class LedgerReports implements ReportSource {
  const LedgerReports(this.ledger);

  final Ledger ledger;

  @override
  PeriodTally tallyBetween(DateTime from, DateTime to) =>
      ledger.reportService.tallyBetween(from, to);

  @override
  (int, int) totalsBetween(DateTime from, DateTime to) =>
      ledger.reportService.totalsBetween(from, to);

  @override
  Map<String, int> spendingBetween(DateTime from, DateTime to) =>
      ledger.reportService.spendingBetween(from, to);

  @override
  int netWorthAt(DateTime day) => ledger.balanceService.netWorthAt(day);

  @override
  List<Entry> inMonth(int year, int month) =>
      ledger.entries.inMonth(year, month);

  @override
  String? parentOf(String name) => ledger.categories.byName(name).parent;
}
