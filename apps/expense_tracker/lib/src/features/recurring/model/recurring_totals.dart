import '../../../core/ledger/ledger.dart';
import 'recurring_schedule.dart';
import 'subscriptions.dart';

/// The sums the recurring screens show, worked out here once rather than
/// by each widget (review 54 7). Each item counts what it is worth in
/// NT$ at today's rate ([RecurringService.worth]): an item kept in
/// another currency is converted, never added as its own figure; one
/// with no rate yet counts nothing and is named in [unrated].
final class RecurringTotals {
  RecurringTotals(this._recurring, this._service, {required this.today});

  final RecurringReader _recurring;
  final RecurringService _service;
  final DateTime today;

  /// What the spending of [plan] (a month's days, `monthPlanOf`) not yet
  /// booked or let go comes to: 還沒扣, or N 月要扣 for another month.
  int toCome(Map<int, List<Due>> plan) {
    var sum = 0;
    for (final list in plan.values) {
      for (final d in list) {
        if (!d.settled && !d.item.income) sum += _service.worth(d.item);
      }
    }
    return sum;
  }

  /// 本月合計 of the running [income] or spending items: what this
  /// month's days of each come to, those let go (略過) left out (review
  /// 67 1). A yearly item counts only in the month it falls.
  int thisMonth({required bool income}) {
    var sum = 0;
    for (final r in _recurring.all) {
      if (!r.active || r.income != income) continue;
      sum += _service.worth(r) * r.dueIn(today.year, today.month).length;
    }
    return sum;
  }

  /// What the items due on one day come to, income and spending alike.
  int onDay(List<Due> items) =>
      items.fold(0, (sum, x) => sum + _service.worth(x.item));

  /// 訂閱總覽's rows: each active spending item with what it costs over
  /// the next twelve months, the dearest first ([yearlyCosts]).
  late final List<(Recurring, int)> yearlyRows = yearlyCosts(
    _recurring,
    _service,
    today: today,
  );

  /// 固定支出/年: [yearlyRows] together.
  late final int yearly = yearlyRows.fold(0, (sum, row) => sum + row.$2);

  /// The active items kept in another currency with no rate to count them
  /// by: they add nothing to the sums until one is fetched.
  List<Recurring> get unrated => [
    for (final r in _recurring.all)
      if (r.active && !_service.rated(r)) r,
  ];
}
