import 'package:core/time/utc_days.dart' show monthStart, monthStarts;
import 'package:ledger_reports/calc/period_tally.dart';
import 'package:ledger_reports/model/report_reads.dart';

import '../core/ledger/ledger.dart';

/// The book as the reports module reads it ([ReportReads]), over the
/// app's [ledger]: the month tallies, the report service's sums, the
/// balance service's net worth, a month's entries and the categories,
/// each the one place that figure is decided.
final class LedgerReports implements ReportReads {
  const LedgerReports(this.ledger);

  final Ledger ledger;

  /// What a report sums of the days from [from] to [to], both counted
  /// (review 45 3): each whole month's tally kept with the month's list
  /// of entries (a save makes a new list of the months it touches only,
  /// so only those are worked out again), a month cut by [from] or [to]
  /// tallied as it is asked. Worked out here, where the app hands the
  /// module its reads, so the ledger core needs no type of the module
  /// (review 86, R86-4).
  @override
  PeriodTally tallyBetween(DateTime from, DateTime to) {
    final today = ledger.today;
    return PeriodTally.sum([
      for (final m in monthStarts(from, to))
        if (!m.isBefore(from) && !monthStart(m, 1).isAfter(to.add(_day)))
          _monthTally(m.year, m.month, today)
        else
          PeriodTally.of([
            // Exception to as-of-today: the tally keeps the 預定 apart.
            for (final e in ledger.entries.inMonth(m.year, m.month))
              if (!e.date.isBefore(from) && !e.date.isAfter(to)) e,
          ], today),
    ]);
  }

  static const _day = Duration(days: 1);

  /// Each month's tally, with the day it was worked out for, kept with
  /// the month's list of entries.
  static final _monthTallies = Expando<(DateTime, PeriodTally)>('tally');

  PeriodTally _monthTally(int year, int month, DateTime today) {
    // Exception to as-of-today: the tally keeps the 預定 apart.
    final list = ledger.entries.inMonth(year, month);
    final kept = _monthTallies[list];
    if (kept != null && kept.$1 == today) return kept.$2;
    final made = PeriodTally.of(list, today);
    _monthTallies[list] = (today, made);
    return made;
  }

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
