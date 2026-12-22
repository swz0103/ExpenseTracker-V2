import 'package:ledger_entries/model/recurring.dart';

import '../model/recurring_reads.dart';
import 'recurring_schedule.dart';
import 'subscriptions.dart';

/// The sums the recurring screens show, worked out here once rather than
/// by each widget (review 54 7). Each item counts what it is worth in
/// NT$ at today's rate ([RecurringReads.worth]): an item kept in
/// another currency is converted, never added as its own figure; one
/// with no rate yet counts nothing and is named in [unrated].
final class RecurringTotals {
  RecurringTotals(this._book, {required this.today});

  final RecurringReads _book;
  final DateTime today;

  /// What the spending of [plan] (a month's days, [monthPlan]) not yet
  /// booked or let go, and asked for, comes to: 還沒扣.
  int toCome(Map<int, List<Due>> plan) =>
      _toCome(plan).fold(0, (sum, x) => sum + _book.worth(x.item));

  /// How many days [toCome] adds up; one with no rate is not among them
  /// ([unrated]).
  int countToCome(Map<int, List<Due>> plan) => _toCome(plan).length;

  /// 本月固定支出 and 本月合計 of the running [income] or spending items of
  /// a month's [plan] ([monthPlan]): its days added up as each day's 合計
  /// is ([onDay]), so the month is always the sum of its days (review
  /// 158, R158-6): those let go (略過) left out (review 67 1), and those
  /// before an item's first open month, which the book does not ask for
  /// (R90-4). A yearly item counts only in the month it falls.
  int ofMonth(Map<int, List<Due>> plan, {required bool income}) {
    var sum = 0;
    for (final day in plan.values) {
      sum += onDay(day, income: income);
    }
    return sum;
  }

  /// How many days the spending [ofMonth] adds up, as [countToCome]
  /// counts them.
  int countOfMonth(Map<int, List<Due>> plan) => _spending(plan).length;

  Iterable<Due> _toCome(Map<int, List<Due>> plan) =>
      _spending(plan).where((x) => x.open);

  /// The spending of [plan] the sums add up.
  Iterable<Due> _spending(Map<int, List<Due>> plan) => plan.values
      .expand((day) => day)
      .where(
        (x) => x.asked && !x.skipped && !x.item.income && _book.rated(x.item),
      );

  /// What the [income] or spending items due on one day come to: a
  /// day's 合計 is its spending, its 收入 apart, never the two added
  /// together (R87-4). A day not asked for adds nothing (R90-4), nor one
  /// let go (略過), as 本月合計 leaves it out (R95-5).
  int onDay(List<Due> items, {required bool income}) => items.fold(
    0,
    (sum, x) => x.asked && !x.skipped && x.item.income == income
        ? sum + _book.worth(x.item)
        : sum,
  );

  /// 全部項目's spending rows: each active spending item with what it
  /// costs over the next twelve months, the dearest first ([yearlyCosts]).
  late final List<(Recurring, int)> yearlyRows = yearlyCosts(
    _book,
    today: today,
  );

  /// 一年下來: [yearlyRows] together.
  late final int yearly = yearlyRows.fold(0, (sum, row) => sum + row.$2);

  /// The active items kept in another currency with no rate to count them
  /// by: they add nothing to the sums until one is fetched.
  List<Recurring> get unrated => [
    for (final r in _book.items)
      if (r.active && !_book.rated(r)) r,
  ];
}
