import 'dart:math' show max;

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
  /// kept with it too, for those days. The sum is kept while every part
  /// it adds up is the same: after a save, a span the save did not touch
  /// (the same days a year before, a month not the saved one) is not
  /// added up again, and a year costs about what a month does
  /// (`year_report_gate`). Worked out here, where the app hands the
  /// module its reads, so the ledger core needs no type of the module
  /// (review 86, R86-4).
  @override
  PeriodTally tallyBetween(DateTime from, DateTime to) {
    final today = ledger.today;
    final parts = [
      for (final m in monthStarts(from, to))
        if (!m.isBefore(from) && !monthStart(m, 1).isAfter(to.add(_day)))
          _monthTally(m.year, m.month, today)
        else
          _partTally(m, from, to, today),
    ];
    // One part, a whole month or a stretch of one: the part itself, not
    // a copy of it.
    if (parts.length == 1) return parts.single;
    final key = (from, to);
    bool same(List<PeriodTally> was, int upTo) =>
        was.length == parts.length &&
        [for (var i = 0; i < upTo; i++) identical(parts[i], was[i])]
            .every((same) => same);
    final last = parts.length - 1;
    final kept = _sums[key];
    if (kept != null && same(kept.parts, parts.length)) return kept.sum;
    if (_sums.length >= _sumsKept) _sums.clear();
    // The months before the last kept added up: a save is mostly in the
    // latest month, so only it is added to them again.
    final before = kept != null && last > 0 && same(kept.parts, last)
        ? kept.before
        : PeriodTally.sum(parts.take(max(last, 0)));
    final sum = last < 0 ? before : PeriodTally.sum([before, parts[last]]);
    _sums[key] = (parts: parts, before: before, sum: sum);
    return sum;
  }

  static const _day = Duration(days: 1);

  /// Each month's tally, with the day it was worked out for, kept with
  /// the month's list of entries.
  static final _monthTallies = Expando<(DateTime, PeriodTally)>('tally');

  /// A month's tally of the days from one day to another, by those days
  /// and the day it was worked out for, kept with the month's list.
  static final _partTallies =
      Expando<Map<(DateTime, DateTime, DateTime), PeriodTally>>('part');

  /// Each span's sum, with the parts it added up and the sum of all
  /// but the last.
  static final _sums =
      <
        (DateTime, DateTime),
        ({List<PeriodTally> parts, PeriodTally before, PeriodTally sum})
      >{};

  /// How many spans' sums are kept, the latest asked: a report reads a
  /// few dozen (the period, the year before, each stretch).
  static const _sumsKept = 64;

  PeriodTally _monthTally(int year, int month, DateTime today) {
    // Exception to as-of-today: the tally keeps the 預定 apart.
    final list = ledger.entries.inMonth(year, month);
    final kept = _monthTallies[list];
    if (kept != null && kept.$1 == today) return kept.$2;
    final made = PeriodTally.of(list, today);
    _monthTallies[list] = (today, made);
    return made;
  }

  PeriodTally _partTally(
    DateTime month,
    DateTime from,
    DateTime to,
    DateTime today,
  ) {
    // Exception to as-of-today: the tally keeps the 預定 apart.
    final list = ledger.entries.inMonth(month.year, month.month);
    final kept = _partTallies[list] ??= {};
    // A few spans a month: the period's ends, the year before's.
    if (kept.length >= 16) kept.clear();
    return kept[(from, to, today)] ??= PeriodTally.of([
      for (final e in list)
        if (!e.date.isBefore(from) && !e.date.isAfter(to)) e,
    ], today);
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
