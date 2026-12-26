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
/// that settles it, as the book matches them ([RecurringReads.bookedDays],
/// or one written by hand, [RecurringReads.byHand]);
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
          skipped ? null : booked[day] ?? book.byHand(item, day),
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

/// A month's plan ([monthPlan]) as the page lists it: the days with
/// something still to do, and what is done with.
final class MonthAgenda {
  MonthAgenda(Map<int, List<Due>> plan)
    : this._([for (final d in plan.keys.toList()..sort()) ...plan[d]!]);

  MonthAgenda._(List<Due> all)
    : open = [
        for (final x in all)
          if (x.open) x,
      ],
      booked = [
        for (final x in all)
          if (x.booked != null) x,
      ],
      skipped = [
        for (final x in all)
          if (x.skipped) x,
      ],
      notAsked = [
        for (final x in all)
          if (!x.asked && !x.settled) x,
      ];

  /// What is still to book, the earliest day first and within a day the
  /// dearest.
  final List<Due> open;

  /// What is booked, what was let go, and what the book does not ask for
  /// ([Due.asked]), each in the order of their days.
  final List<Due> booked;
  final List<Due> skipped;
  final List<Due> notAsked;

  /// [open] a day at a time.
  Map<DateTime, List<Due>> get openDays {
    final days = <DateTime, List<Due>>{};
    for (final x in open) {
      (days[x.day] ??= []).add(x);
    }
    return days;
  }

  /// Whether nothing of the month is booked, let go or not asked for.
  bool get nothingSettled =>
      booked.isEmpty && skipped.isEmpty && notAsked.isEmpty;

  /// What may be booked or let go now: every day come, or, when none
  /// waits, the nearest of [today]'s month. Not one of a later month: a
  /// booking is dated today at the latest, and today's month is the only
  /// one it settles ahead. Nor one of an item that waits for an earlier
  /// day, its [next]: that day would take the booking.
  bool offers(
    Due x,
    DateTime today, {
    required DateTime? Function(Recurring item) next,
  }) {
    if (!x.open) return false;
    if (x.dueOn(today)) return true;
    return identical(x, open.first) &&
        x.day.year == today.year &&
        x.day.month == today.month &&
        next(x.item) == x.day;
  }
}

/// The first of the months before [today]'s with a day come and not
/// booked, as the book asks for it ([RecurringBook.due]); null when none
/// waits there.
(int, int)? earlierMonthWaiting(RecurringBook book, DateTime today) {
  final month = DateTime.utc(today.year, today.month);
  DateTime? first;
  for (final item in book.due) {
    final day = book.nextDate(item);
    if (day == null || !day.isBefore(month)) continue;
    if (first == null || day.isBefore(first)) first = day;
  }
  return first == null ? null : (first.year, first.month);
}

/// The next [count] days [item] falls due from [from] on, however far
/// apart (R3).
List<DateTime> nextTimes(Recurring item, DateTime from, {int count = 3}) =>
    item.datesFrom(from, count: count);
