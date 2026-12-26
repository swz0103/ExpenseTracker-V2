import 'dart:math';

import 'package:core/percent/percent.dart' show divideRounded;

import 'package:ledger_entries/model.dart';
import 'package:ledger_entries/rules.dart'
    show byTopCategory, isUnder, spendingUnder;

import 'period_tally.dart';
import 'report_period.dart';

import 'package:core/foundation_values.dart' show BusinessDate;
import 'package:core/time/utc_days.dart';

// The figures of one period, worked out once for every tab.

/// What a report reads of the book, and nothing else: the sums the app's
/// report service keeps a month at a time, net worth on a day, a month's
/// entries and a category's parent. The app implements it over its
/// ledger; the module never sees the ledger.
abstract interface class ReportSource {
  /// What the days from [from] to [to], both counted, came to: those
  /// that count today summed, the 預定 ones listed apart (D25).
  PeriodTally tallyBetween(DateTime from, DateTime to);

  /// Net worth at the end of [day].
  int netWorthAt(DateTime day);

  /// The entries of a month, 預定 ones included.
  List<Entry> inMonth(int year, int month);

  /// The parent of the category [name]; null for a top category.
  String? parentOf(String name);
}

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
    required this.leavesOutRunning,
    required this.worthBefore,
    required this.worthNow,
    required this.worth,
    required this.spending,
    required this.lastSpending,
    required this.spendingByStretch,
    required this.names,
    required this.refunded,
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
    required ReportSource source,
    required DateTime today,
  }) {
    final parentOf = source.parentOf;
    final from = period.from;
    final to = period.to;
    final until = to.isAfter(today) ? today : to;
    final stretches = period.stretches;
    // Only what counts today: a 預定 entry is shown apart (D25). Each
    // sum from the month tallies the report service keeps (review 45 3):
    // a year after a save works out again the month it touched only.
    final tally = source.tallyBetween(from, to);
    final expense = tally.expense;
    // The same days a year before (none is 預定).
    final before = source.tallyBetween(yearBefore(from), yearBefore(until));
    final lastExpense = before.expense;
    // Each stretch's own; none for one still ahead.
    final tallies = [
      for (final (_, a, b) in stretches)
        a.isAfter(today) ? null : source.tallyBetween(a, b),
    ];
    final buckets = [
      for (final (i, (label, _, _)) in stretches.indexed)
        switch (tallies[i]) {
          null => StretchSum(label, 0, 0, ahead: true),
          final t => StretchSum(label, t.income, t.expense),
        },
    ];
    final passed = [
      for (final (i, b) in buckets.indexed)
        if (!b.ahead) i,
    ];
    final peak = _peakOf(buckets, passed);
    // A longer period's average counts whole months only: the month still
    // running would pull it down as if it were a whole one. A month's is
    // per seven days of the days counted, as a month's weeks are not all
    // seven days long (review 48 #2).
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
    // A category the period's refunds of earlier purchases took below
    // nothing (D65) gets no block: it is listed apart, and the blocks'
    // shares are of what the blocks themselves spent.
    final names = [
      for (final MapEntry(:key, :value) in spending.entries)
        if (value > 0) key,
    ]..sort((a, b) => spending[b]!.compareTo(spending[a]!));
    final refunded = [
      for (final MapEntry(:key, :value) in spending.entries)
        if (value < 0) key,
    ]..sort((a, b) => spending[a]!.compareTo(spending[b]!));

    return Report._(
      today: today,
      stretches: stretches,
      income: tally.income,
      expense: expense,
      dividends: tally.dividends,
      lastExpense: lastExpense,
      buckets: buckets,
      peak: peak,
      perStretch: period.span == ReportSpan.month
          ? _perWeek(expense, from, until)
          : whole.isNotEmpty
          ? divideRounded(whole.fold(0, (sum, x) => sum + x), whole.length)
          : passed.isEmpty
          ? 0
          : expense,
      leavesOutRunning:
          period.span != ReportSpan.month &&
          whole.isNotEmpty &&
          whole.length < passed.length,
      worthBefore: source.netWorthAt(from.subtract(const Duration(days: 1))),
      worthNow: source.netWorthAt(until),
      worth: [
        for (final (_, a, b) in stretches)
          a.isAfter(today)
              ? null
              : source.netWorthAt(b.isAfter(today) ? today : b),
      ],
      spending: spending,
      lastSpending: lastSpending,
      spendingByStretch: [
        for (final t in tallies)
          t == null ? const {} : byTopCategory(t.spending, parentOf),
      ],
      names: names,
      refunded: refunded,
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

  /// The stretch that spent the most, of those begun; null when none
  /// spent anything.
  final int? peak;

  /// For a month, spending per seven days over the days counted: every
  /// day of a past month, those up to today of this one (review 48 #2).
  /// For a longer period, spending per month over the months already
  /// over; while none is over, what the one under way has spent so far.
  /// Rounded half away from zero.
  final int perStretch;

  /// Whether [perStretch], over the months already over, leaves out a
  /// month still under way: the page then names it as theirs.
  final bool leavesOutRunning;
  final int worthBefore;
  final int worthNow;

  /// Net worth at the end of each stretch; null for those to come.
  final List<int?> worth;

  /// Spending by category, now and a year before.
  final Map<String, int> spending;
  final Map<String, int> lastSpending;

  /// Spending by category in each of [stretches]; nothing in one ahead.
  final List<Map<String, int>> spendingByStretch;

  /// What the category [name] spent in each of [stretches].
  List<int> spentBy(String name) => [
    for (final spent in spendingByStretch) spent[name] ?? 0,
  ];

  /// The stretch today is in; null for a period gone by.
  int? get runningStretch {
    final at = stretches.indexWhere(
      (stretch) => !stretch.$2.isAfter(today) && !stretch.$3.isBefore(today),
    );
    return at < 0 ? null : at;
  }

  /// The category that spent the most more than over the same days a year
  /// before, and by how much; null when none spent more, or when there is
  /// nothing of a year before to compare with.
  (String, int)? get mostMore {
    if (lastExpense == 0) return null;
    (String, int)? most;
    for (final name in names) {
      final more = spending[name]! - (lastSpending[name] ?? 0);
      if (more > 0 && (most == null || more > most.$2)) most = (name, more);
    }
    return most;
  }

  /// The categories spent on (more than their refunds), largest first:
  /// those the blocks show.
  final List<String> names;

  /// The categories whose refunds of earlier purchases came to more than
  /// the period spent on them (D65), most refunded first: no block, but
  /// listed under the blocks.
  final List<String> refunded;

  /// What the blocks spent together ([names]): what their shares are of,
  /// so they add up to 100% whatever was refunded.
  int get spentOnBlocks => names.fold(0, (sum, n) => sum + spending[n]!);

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

  /// [expense] per seven days over the days from [from] to [until]; none
  /// when the period has not begun.
  static int _perWeek(int expense, DateTime from, DateTime until) {
    final days = BusinessDate.of(from).daysUntil(BusinessDate.of(until)) + 1;
    return days <= 0 ? 0 : divideRounded(expense * DateTime.daysPerWeek, days);
  }

  /// The entries from [from] to [to], read from those months only.
  static List<Entry> entriesBetween(
    ReportSource entries,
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
    ReportSource entries,
    ReportPeriod period,
    DateTime today,
  ) {
    final parentOf = entries.parentOf;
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
  /// [passed]; null when none has begun, or none spent anything: a
  /// stretch at 0 is no 支出最高 (UX-04).
  static int? _peakOf(List<StretchSum> buckets, List<int> passed) {
    if (passed.isEmpty) return null;
    final most = passed.reduce(
      (a, b) => buckets[b].expense > buckets[a].expense ? b : a,
    );
    return buckets[most].expense > 0 ? most : null;
  }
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
