import 'package:ledger_reports/calc/period_tally.dart';
import 'package:ledger_reports/model/report_reads.dart';

import '../core/ledger/ledger.dart';

/// The book as the reports module reads it ([ReportReads]), over the
/// app's [ledger]: its report service's month tallies and sums, the
/// balance service's net worth, a month's entries and the categories,
/// each the one place that figure is decided.
final class LedgerReports implements ReportReads {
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
      // Exception to as-of-today: a stretch's reader; Report takes each
      // entry through countedOn.
      ledger.entries.inMonth(year, month);

  @override
  String? parentOf(String name) => ledger.categories.byName(name).parent;

  @override
  DateTime get today => ledger.today;

  @override
  int get revision => ledger.revision;

  @override
  bool get amountsHidden => ledger.amounts.hidden;

  @override
  DateTime get firstDay => ledger.reportService.firstDay;

  @override
  List<(String, int, int)> get tagStats => ledger.reportService.tagStats;

  @override
  bool get hasHoldings => ledger.holdings.all.isNotEmpty;

  @override
  (int, int) monthTotals(int year, int month) => (
    ledger.reportService.income(year, month),
    ledger.reportService.expense(year, month),
  );

  @override
  ReportCategory category(String name) {
    final c = ledger.category(name);
    return ReportCategory(c.name, c.icon, c.color);
  }

  /// The same reads as another of the same ledger, so a page's report
  /// kept for it is kept across rebuilds (review 71, 1).
  ///
  /// It compares the ledger only: a later read that is filtered or taken
  /// as of a day must add its own field here too, or two different reads
  /// would count as one (review 75).
  @override
  bool operator ==(Object other) =>
      other is LedgerReports && identical(other.ledger, ledger);

  @override
  int get hashCode => identityHashCode(ledger);
}
