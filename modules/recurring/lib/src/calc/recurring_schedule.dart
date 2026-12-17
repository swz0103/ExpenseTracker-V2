import 'package:ledger_entries/model.dart' show Entry;

import 'package:ledger_entries/model/recurring.dart';

import '../model/recurring_reads.dart';
import 'period_status.dart';

/// One time a recurring item falls due on the calendar, and the entry
/// that booked it, if one has.
final class Due {
  const Due(
    this.item,
    this.day,
    this.booked, {
    this.skipped = false,
    this.asked = true,
  });

  final Recurring item;
  final DateTime day;
  final Entry? booked;

  /// Let go: its booking was deleted, so it is not booked again.
  final bool skipped;

  /// Whether the book asks for this day: false for a day before the
  /// item's first open month ([RecurringReads.firstOpen]), which nothing
  /// reminds of or books (R87-1).
  final bool asked;

  /// Booked or let go: nothing more to do for it.
  bool get settled => booked != null || skipped;

  /// Still to book: asked for, and neither booked nor let go.
  bool get open => asked && !settled;

  /// Whether this day is 到期 on [today]: asked for, come and not booked.
  bool dueOn(DateTime today) =>
      asked && statusOn(today) == RecurringPeriodStatus.due;

  /// Where this period stands on [today], as the recurring rules decide;
  /// a day not [asked] for is never due ([dueOn]).
  RecurringPeriodStatus statusOn(DateTime today) => recurringPeriodStatus(
    active: item.active,
    booked: booked != null,
    skipped: skipped,
    day: day,
    today: today,
  );
}

/// Each day of [year]/[month] with what falls due on it, the dearest
/// first: every active item's dates that month, each with the booking
/// that settles it, as the book matches them ([RecurringReads.bookedDays]);
/// a day before the item's first open month is not asked for ([Due.asked]).
Map<int, List<Due>> monthPlan(RecurringReads book, int year, int month) {
  final days = <int, List<Due>>{};
  for (final item in book.items) {
    if (!item.active) continue;
    final booked = book.bookedDays(item);
    final open = book.firstOpen(item);
    for (final day in item.datesIn(year, month)) {
      final skipped = item.skipped.contains(day);
      (days[day.day] ??= []).add(
        Due(
          item,
          day,
          skipped ? null : booked[day],
          skipped: skipped,
          asked: !day.isBefore(open),
        ),
      );
    }
  }
  for (final list in days.values) {
    list.sort((a, b) => book.worth(b.item).compareTo(book.worth(a.item)));
  }
  return days;
}

/// The day to show first: the first day from today on with something
/// still to book, else the first day due and not booked, else the first
/// day with anything; null for a month with nothing. A day not asked for
/// has nothing to book.
int? firstShown(Map<int, List<Due>> plan, DateTime today, int year, int month) {
  final days = plan.keys.toList()..sort();
  if (days.isEmpty) return null;
  final current = year == today.year && month == today.month;
  if (current) {
    for (final d in days) {
      if (d >= today.day && plan[d]!.any((x) => x.open)) return d;
    }
    for (final d in days) {
      if (plan[d]!.any((x) => x.open)) return d;
    }
  }
  return days.first;
}

/// The next [count] days [item] falls due from [from] on, however far
/// apart (R3).
List<DateTime> nextTimes(Recurring item, DateTime from, {int count = 3}) =>
    item.datesFrom(from, count: count);
