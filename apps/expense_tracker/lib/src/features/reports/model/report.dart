import 'dart:math';

import 'package:core/percent/percent.dart' show divideRounded;

import '../../../core/ledger/ledger.dart';
import 'report_period.dart';

import 'package:core/time/utc_days.dart';

// The figures of one period, worked out once for every tab.

/// What came in and went out in one stretch of a report, a week or a
/// month; one still ahead has [ahead] set and no figures.
final class StretchSum {
  const StretchSum(this.label, this.income, this.expense, {this.ahead = false});

  final String label;
  final int income;
  final int expense;
  final bool ahead;
}

/// Every sum the page shows for one period, worked out together. Entries
/// are read a month at a time from the ledger's index of months, so a
/// stretch costs only its own months rather than the whole book.
final class Report {
  Report._({
    required this.today,
    required this.stretches,
    required this.income,
    required this.expense,
    required this.dividends,
    required this.lastExpense,
    required this.buckets,
    required this.peak,
    required this.perStretch,
    required this.worthBefore,
    required this.worthNow,
    required this.worth,
    required this.spending,
    required this.lastSpending,
    required this.names,
    required this.largest,
    required this.merchants,
    required this.tags,
    required this.count,
    required this.days,
    required this.biggestSpend,
    required this.weekdays,
    required this.planned,
  });

  factory Report.of(
    ReportPeriod period, {
    required EntryReader entries,
    required ReportService reports,
    required BalanceService balances,
    required CategoryReader categories,
    required DateTime today,
  }) {
    String? parentOf(String name) => categories.byName(name).parent;
    final from = period.from;
    final to = period.to;
    final until = to.isAfter(today) ? today : to;
    final stretches = period.stretches;
    // Only what counts today: a 預定 entry is shown apart (D25). Each
    // sum from the month tallies the report service keeps (review 45 3):
    // a year after a save works out again the month it touched only.
    final tally = reports.tallyBetween(from, to);
    final expense = tally.expense;
    // The same days a year before (none is 預定).
    final before = reports.tallyBetween(yearBefore(from), yearBefore(until));
    final lastExpense = before.expense;
    final buckets = [
      for (final (label, a, b) in stretches)
        if (a.isAfter(today))
          StretchSum(label, 0, 0, ahead: true)
        else
          switch (reports.tallyBetween(a, b)) {
            final t => StretchSum(label, t.income, t.expense),
          },
    ];
    final passed = [
      for (final (i, b) in buckets.indexed)
        if (!b.ahead) i,
    ];
    final peak = _peakOf(buckets, passed);
    // The average counts whole stretches only: the month (or week) still
    // running would pull it down as if it were a whole one.
    final whole = [
      for (final (i, (_, _, end)) in stretches.indexed)
        if (end.isBefore(today)) buckets[i].expense,
    ];
    // The ledger's own sum keeps the categories in the order it always
    // has, so equal amounts keep their places. Each category counts with
    // its subcategories (D54), as the budgets and the filter count it,
    // so a block opens on the entries it sums.
    final spending = byTopCategory(tally.spending, parentOf);
    final lastSpending = byTopCategory(before.spending, parentOf);
    final names = spending.keys.toList()
      ..sort((a, b) => spending[b]!.compareTo(spending[a]!));

    return Report._(
      today: today,
      stretches: stretches,
      income: tally.income,
      expense: expense,
      dividends: tally.dividends,
      lastExpense: lastExpense,
      buckets: buckets,
      peak: peak,
      perStretch: whole.isNotEmpty
          ? divideRounded(whole.fold(0, (sum, x) => sum + x), whole.length)
          : passed.isEmpty
          ? 0
          : expense,
      worthBefore: balances.netWorthAt(from.subtract(const Duration(days: 1))),
      worthNow: balances.netWorthAt(until),
      worth: [
        for (final (_, a, b) in stretches)
          a.isAfter(today)
              ? null
              : balances.netWorthAt(b.isAfter(today) ? today : b),
      ],
      spending: spending,
      lastSpending: lastSpending,
      names: names,
      largest: names.fold(
        1,
        (m, n) => max(m, max(spending[n] ?? 0, lastSpending[n] ?? 0)),
      ),
      merchants: tally.merchants.take(5).toList(),
      tags: tally.tags,
      count: tally.count,
      days: tally.days,
      biggestSpend: tally.biggest,
      weekdays: tally.weekdays,
      planned: tally.planned,
    );
  }

  final DateTime today;
  final List<ReportStretch> stretches;
  final int income;
  final int expense;
  final int dividends;

  /// Spending over the same days a year before.
  final int lastExpense;
  final List<StretchSum> buckets;

  /// The stretch that spent the most, of those begun.
  final int? peak;

  /// Spending per stretch over the stretches already over, rounded half
  /// away from zero; while none is over, what the one under way has
  /// spent so far.
  final int perStretch;
  final int worthBefore;
  final int worthNow;

  /// Net worth at the end of each stretch; null for those to come.
  final List<int?> worth;

  /// Spending by category, now and a year before.
  final Map<String, int> spending;
  final Map<String, int> lastSpending;

  /// The categories spent on, largest first.
  final List<String> names;

  /// The scale of the category bars.
  final int largest;
  final List<(String, int, int)> merchants;
  final List<(String, int)> tags;

  /// How many entries, on how many days.
  final int count;
  final int days;

  /// The largest single spending.
  final Entry? biggestSpend;

  /// Spending on each day of the week, Sunday first.
  final List<int> weekdays;

  /// The period's 預定 entries, dated after today: in none of the sums
  /// above until their day comes, shown apart (D25).
  final List<Entry> planned;

  /// What the [planned] entries will spend, as the sums count it.
  int get plannedSpending => planned.fold(0, (sum, e) => sum + e.spending);

  /// The [count] largest categories, each with what it spent a year
  /// before, and the rest together in one [RestShare]: a block with its
  /// own identity, never one of the categories (D53).
  List<ReportShare> blocks(int count) {
    final rest = names.skip(count).toList();
    final restAmount = rest.fold(0, (sum, n) => sum + (spending[n] ?? 0));
    return [
      for (final n in names.take(count))
        CategoryShare(n, spending[n] ?? 0, lastSpending[n]),
      if (restAmount > 0) RestShare(restAmount, rest),
    ];
  }

  /// The entries from [from] to [to], read from those months only.
  static List<Entry> entriesBetween(
    EntryReader entries,
    DateTime from,
    DateTime to,
  ) => [
    for (final m in monthStarts(from, to))
      // Exception to as-of-today: the one reader of a stretch; each caller
      // takes it through countedOn.
      for (final e in entries.inMonth(m.year, m.month))
        if (!e.date.isBefore(from) && !e.date.isAfter(to)) e,
  ];

  /// The entries of [period] spent (in whole or in part) under the
  /// category [name], its subcategories included (D54), latest first,
  /// and how much of them was.
  static (List<Entry>, int) spentUnder(
    String name,
    EntryReader entries,
    ReportPeriod period,
    DateTime today,
    CategoryReader categories,
  ) {
    String? parentOf(String n) => categories.byName(n).parent;
    final under = [
      for (final e in countedOn(
        entriesBetween(entries, period.from, period.to),
        today,
      ))
        if (e.spendingParts.any((p) => isUnder(p.$1, name, parentOf))) e,
    ]..sort((a, b) => b.date.compareTo(a.date));
    var total = 0;
    for (final e in under) {
      total += spendingUnder(e, name, parentOf);
    }
    return (under, total);
  }

  /// The index of the stretch of [buckets] that spent the most, of those
  /// [passed]; null when none has begun.
  static int? _peakOf(List<StretchSum> buckets, List<int> passed) =>
      passed.isEmpty
      ? null
      : passed.reduce(
          (a, b) => buckets[b].expense > buckets[a].expense ? b : a,
        );
}

/// One block of the report's categories ([Report.blocks]).
sealed class ReportShare {
  const ReportShare(this.amount);

  /// What it spent.
  final int amount;
}

/// A category's block, with what it spent a year before ([last], null
/// when nothing).
final class CategoryShare extends ReportShare {
  const CategoryShare(this.name, super.amount, this.last);

  final String name;
  final int? last;
}

/// The smallest categories together, [names].
final class RestShare extends ReportShare {
  const RestShare(super.amount, this.names);

  final List<String> names;
}
