import 'package:core/percent/percent.dart' show divideRounded;
import 'package:core/time/utc_days.dart';

import 'package:ledger_entries/model/recurring.dart';

import '../model/recurring_reads.dart';

/// What the fixed spending costs a year: each active spending item with
/// what it costs over the next twelve months (this month on), the dearest
/// first: its days let go (略過) left out (review 67 1). An item worth
/// nothing, as one in a currency with no rate yet, is left out too:
/// 定期交易 names those (`RecurringTotals.unrated`), and a list of rows
/// worth NT$0 would have no total to share out (FIX-R53, review 81 #1).
List<(Recurring, int)> yearlyCosts(
  RecurringReads book, {
  required DateTime today,
}) {
  final rows = <(Recurring, int)>[];
  for (final r in book.items) {
    if (!r.active || r.income) continue;
    var times = 0;
    for (var k = 0; k < 12; k++) {
      final month = monthStart(today, k);
      times += r.dueIn(month.year, month.month).length;
    }
    final cost = book.worth(r) * times;
    if (cost == 0) continue;
    rows.add((r, cost));
  }
  return rows..sort((a, b) => b.$2.compareTo(a.$2));
}

/// What [yearly] comes to a month on average, rounded half away from
/// zero: the one rule for 平均每月 and an item's 每月 (review 81 #2).
int perMonth(int yearly) => divideRounded(yearly, 12);
