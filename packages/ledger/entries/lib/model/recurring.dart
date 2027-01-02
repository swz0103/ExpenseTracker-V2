/// A recurring item as the book keeps it: shared by
/// the app's ledger, which keeps and books it, and the recurring module,
/// which works out when it falls due. Whether one may be kept is
/// `recurringIssues`.
library;

import 'dart:math';

import 'package:core/time/utc_days.dart';
import 'package:core/time/month_arithmetic.dart';

/// How often a recurring item comes round.
enum RepeatUnit { day, week, month, year }

final class Recurring {
  const Recurring({
    required this.id,
    required this.name,
    required this.amount,
    required this.day,
    required this.account,
    required this.category,
    this.active = true,
    this.unit = RepeatUnit.month,
    this.every = 1,
    this.start,
    this.end,
    this.income = false,
    this.merchant = '',
    this.auto = false,
    this.skipped = const {},
    this.byHand = const {},
    this.openFrom,
    this.firstDue,
    this.movedBack,
    this.earlierDays = const {},
    this.scheduledFrom,
  });

  final String id;
  final String name;
  final int amount;

  /// Days it fell due that were let go: its entry deleted, so that day
  /// is not booked again. Restoring the entry, or 恢復 on the calendar,
  /// takes the day out again.
  final Set<DateTime> skipped;

  /// Days whose booking is an entry written by hand that
  /// `RecurringCommands.bookDue` linked to it by itself:
  /// not the person's choice, so deleting that entry opens the day again
  /// rather than letting it go.
  final Set<DateTime> byHand;

  /// The earliest day brought back by 恢復, from which its days are asked
  /// for again even when no booking is left from before; null when
  /// none was.
  final DateTime? openFrom;

  /// The first day of the month of the first day its first booking
  /// settled, kept when that booking was written: its days
  /// are asked for from that month on, wherever its bookings are dated
  /// since. Null for an item never booked, or one of a book kept before
  /// (brought up by book step 7).
  final DateTime? firstDue;

  /// The first day of a month before [firstDue] that a booking dated in
  /// it moved the first month back to, as it settled no day from
  /// [firstDue] on; null when none did. Worked out again from
  /// the item's bookings whenever one is written, so moving that booking
  /// back to [firstDue]'s month leaves no month before it asked for:
  /// [firstDue] itself never moves.
  final DateTime? movedBack;

  /// The first month its days are asked for from: [movedBack], else
  /// [firstDue].
  DateTime? get firstMonth => movedBack ?? firstDue;

  /// The days it fell due before its schedule ([day], [start], [unit],
  /// [every]) was changed, as they stood then: a change moves only the
  /// days from [scheduledFrom] on, so what was booked before keeps the
  /// day it was booked for and stands for none of the new ones. One of
  /// them still waiting is asked about, never booked by itself.
  final Set<DateTime> earlierDays;

  /// The first day its schedule as it stands counts from, the days before
  /// it being [earlierDays]; null while it has had one schedule only.
  final DateTime? scheduledFrom;

  /// Booked by itself on its day, when the ledger is next opened, rather
  /// than confirmed each time.
  final bool auto;

  /// Day of the month a monthly item falls due; a 31st falls on the last
  /// day of a shorter month.
  final int day;
  final String account;
  final String category;
  final bool active;
  final RepeatUnit unit;

  /// Every how many [unit]s.
  final int every;

  /// From when it falls due: a weekly item keeps its weekday, a yearly
  /// one its date, and a monthly one counts its months from it. Every
  /// item written since items had a start has one (the day it was made,
  /// unless chosen); one written before has none and falls due on [day]
  /// of every month, as it did then, with no first day.
  final DateTime? start;

  /// The last day it may fall due, if it ends.
  final DateTime? end;

  /// Money coming in, such as a salary, rather than going out.
  final bool income;
  final String merchant;

  Recurring copyWith({
    String? name,
    int? amount,
    String? account,
    String? category,
    bool? active,
    bool? auto,
    Set<DateTime>? skipped,
    Set<DateTime>? byHand,
    String? merchant,
    DateTime? openFrom,
    DateTime? firstDue,
    Object? movedBack = _same,
    Set<DateTime>? earlierDays,
    Object? scheduledFrom = _same,
  }) => Recurring(
    id: id,
    name: name ?? this.name,
    amount: amount ?? this.amount,
    day: day,
    account: account ?? this.account,
    category: category ?? this.category,
    active: active ?? this.active,
    unit: unit,
    every: every,
    start: start,
    end: end,
    income: income,
    merchant: merchant ?? this.merchant,
    auto: auto ?? this.auto,
    skipped: skipped ?? this.skipped,
    byHand: byHand ?? this.byHand,
    openFrom: openFrom ?? this.openFrom,
    firstDue: firstDue ?? this.firstDue,
    movedBack: identical(movedBack, _same)
        ? this.movedBack
        : movedBack as DateTime?,
    earlierDays: earlierDays ?? this.earlierDays,
    scheduledFrom: identical(scheduledFrom, _same)
        ? this.scheduledFrom
        : scheduledFrom as DateTime?,
  );

  /// [copyWith]'s mark for a field left as it is, so null can clear one.
  static const _same = Object();

  /// The days of [year]/[month] it falls due and was not let go.
  List<DateTime> dueIn(int year, int month) => [
    for (final d in datesIn(year, month))
      if (!skipped.contains(d)) d,
  ];

  /// Whether [d] is one of the days it falls due, let go or not.
  bool fallsOn(DateTime d) => datesIn(d.year, d.month).contains(d);

  /// The days in [year]/[month] it falls due, earliest first: those its
  /// schedule gives ([scheduledIn]), from [scheduledFrom] on once it was
  /// changed, with the [earlierDays] before; none after [end].
  List<DateTime> datesIn(int year, int month) {
    final scheduled = scheduledIn(year, month);
    final from = scheduledFrom;
    if (from == null) return scheduled;
    final stop = end;
    return {
      for (final d in earlierDays)
        if (d.year == year &&
            d.month == month &&
            (stop == null || !d.isAfter(stop)))
          d,
      for (final d in scheduled)
        if (!d.isBefore(from)) d,
    }.toList()..sort();
  }

  /// The days in [year]/[month] its schedule as it stands gives, whatever
  /// it was before; none for an item whose interval would never move its
  /// dates on (every below 1), which the ledger refuses to write but an
  /// older book may hold.
  List<DateTime> scheduledIn(int year, int month) {
    if (every < 1) return const [];
    final last = monthEnd(year, month);
    final first = start;
    final stop = end;
    bool keep(DateTime d) =>
        (first == null || !d.isBefore(first)) &&
        (stop == null || !d.isAfter(stop));
    // An item from before items had a start: on [day], every month.
    if (first == null) {
      final d = DateTime.utc(year, month, min(day, last.day));
      return keep(d) ? [d] : const [];
    }
    final dates = <DateTime>[];
    switch (unit) {
      case RepeatUnit.day || RepeatUnit.week:
        final step = every * (unit == RepeatUnit.week ? 7 : 1);
        final monthStart = DateTime.utc(year, month);
        final gap = monthStart.difference(first).inDays;
        var d = gap <= 0
            ? first
            : first.add(Duration(days: (gap + step - 1) ~/ step * step));
        while (!d.isAfter(last)) {
          if (keep(d)) dates.add(d);
          d = d.add(Duration(days: step));
        }
      case RepeatUnit.month:
        // On [day], which the form keeps when only the start moves.
        final months =
            monthIndex(year, month) - monthIndex(first.year, first.month);
        if (months >= 0 && months % every == 0) {
          final d = DateTime.utc(year, month, min(day, last.day));
          if (keep(d)) dates.add(d);
        }
      case RepeatUnit.year:
        final years = year - first.year;
        if (month == first.month && years >= 0 && years % every == 0) {
          final d = DateTime.utc(year, month, min(first.day, last.day));
          if (keep(d)) dates.add(d);
        }
    }
    return dates;
  }

  /// The first day of the month of its first day due on or after
  /// [from], let go or not; null when it never falls due from then on.
  DateTime? firstMonthFrom(DateTime from) {
    final first = datesFrom(from).firstOrNull;
    return first == null ? null : DateTime.utc(first.year, first.month);
  }

  /// [firstMonthFrom] its start: the first month an item kept without
  /// one is asked for from; null without a start.
  DateTime? get startMonth => switch (start) {
    final day? => firstMonthFrom(day),
    null => null,
  };

  /// How many months apart its dates may lie: what a look ahead for its
  /// next date must cover (a yearly item every three years is found).
  int get monthsApart => switch (unit) {
    RepeatUnit.day || RepeatUnit.week => 1,
    RepeatUnit.month => max(every, 1),
    RepeatUnit.year => 12 * max(every, 1),
  };

  /// The first [count] days from [from] on (counted) it falls due, let go
  /// or not, earliest first: looked for as far ahead as [count] periods
  /// reach, so a rare item is found as surely as a monthly one.
  List<DateTime> datesFrom(DateTime from, {int count = 1}) {
    final found = <DateTime>[];
    final day = dayOf(from);
    // A period further, for a date at the end of a month.
    final months = monthsApart * (count + 1);
    for (var k = 0; k <= months && found.length < count; k++) {
      final month = monthStart(from, k);
      for (final d in datesIn(month.year, month.month)) {
        if (d.isBefore(day)) continue;
        found.add(d);
        if (found.length == count) break;
      }
    }
    return found;
  }
}
