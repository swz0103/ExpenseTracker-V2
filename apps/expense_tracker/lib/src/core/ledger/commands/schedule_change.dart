import 'package:core/time/calendar_day.dart';
import 'package:core/time/utc_days.dart';
import 'package:core/time/week.dart';

import '../models/models.dart';

/// Whether [now] falls due by another schedule than [before]: its start,
/// day or rhythm changed. Its end is not one: it only says where the
/// schedule stops.
bool scheduleChanged(Recurring before, Recurring now) =>
    before.start != now.start ||
    before.day != now.day ||
    before.unit != now.unit ||
    before.every != now.every;

/// [now] as it is kept when its schedule was [old]'s until [today]: the
/// days it fell due so far stay as they were ([Recurring.earlierDays])
/// and the new schedule counts from a day on ([Recurring.scheduledFrom]),
/// so no booking of before stands for a day of it, and no day gone by is
/// made up.
///
/// A period (the month of a monthly item, the week, year or day of the
/// others) is asked for once:
/// - this one booked or let go, or a later one ahead: the new schedule
///   counts from the period after the last that is;
/// - this one's day still waiting or to come: it moves to the new
///   schedule's day of the same period, even one gone by; without one
///   there, a day already come stays as it was;
/// - another unit (every week, then every month) has no period in common:
///   the new schedule counts from [today].
///
/// [first] is the first day [old] is asked for from, [done] its days
/// booked or let go.
Recurring changeSchedule(
  Recurring old,
  Recurring now, {
  required DateTime today,
  required DateTime first,
  required Set<DateTime> done,
}) {
  // The days that came before [until], with those done or kept from an
  // earlier schedule whenever they are.
  Set<DateTime> come(DateTime until) => {
    ...done,
    ...old.earlierDays,
    ..._days(old.datesIn, first, until),
  };
  Recurring from(DateTime day, Iterable<DateTime> kept) =>
      _counting(now, day, kept, first, done);
  final tomorrow = _after(today);
  if (old.unit != now.unit) return from(today, come(tomorrow));

  final (start, next) = _period(now.unit, today);
  // The days of the schedule itself, not of one it had before.
  bool own(DateTime d) =>
      old.scheduledIn(d.year, d.month).contains(d) && old.fallsOn(d);
  final counted = old.scheduledFrom;
  final after = [
    // Changed already since this period's day was booked.
    if (counted != null && counted.isAfter(today)) counted,
    for (final d in done)
      if (!d.isBefore(start) && own(d)) _period(now.unit, d).$2,
  ]..sort();
  if (after.isNotEmpty) {
    return from(after.last, come(after.last));
  }

  final waiting = _days(old.scheduledIn, start, next).where(own).toSet();
  final moved = waiting.isEmpty
      ? const <DateTime>[]
      : _days(now.scheduledIn, start, next);
  return from(today, [
    for (final d in come(tomorrow))
      if (moved.isEmpty || !waiting.contains(d)) d,
    for (final d in moved)
      if (d.isBefore(today) && !d.isBefore(first)) d,
  ]);
}

/// [now] with its schedule counting from [from] on, beside the days
/// [kept] of before; as a plain item when the schedule alone gives the
/// very same days and none of them waits, as one changed and changed back
/// does.
Recurring _counting(
  Recurring now,
  DateTime from,
  Iterable<DateTime> kept,
  DateTime first,
  Set<DateTime> done,
) {
  bool given(DateTime d) => now.scheduledIn(d.year, d.month).contains(d);
  final earlier = {
    for (final d in kept)
      if (d.isBefore(from) || !given(d)) d,
  };
  final plain =
      earlier.every((d) => done.contains(d) && given(d)) &&
      _days(now.scheduledIn, first, from).every(earlier.contains);
  return plain
      ? now.copyWith(earlierDays: const {}, scheduledFrom: null)
      : now.copyWith(earlierDays: earlier, scheduledFrom: from);
}

DateTime _after(DateTime day) => day.add(const Duration(days: 1));

/// The days [datesIn] gives from [from] up to [to], [to] left out.
List<DateTime> _days(
  List<DateTime> Function(int year, int month) datesIn,
  DateTime from,
  DateTime to,
) => [
  for (final month in monthStarts(from, to))
    for (final d in datesIn(month.year, month.month))
      if (!d.isBefore(from) && d.isBefore(to)) d,
];

/// The period of [unit] that [day] is in: its first day, and the first of
/// the next.
(DateTime, DateTime) _period(RepeatUnit unit, DateTime day) {
  switch (unit) {
    case RepeatUnit.day:
      return (day, _after(day));
    case RepeatUnit.week:
      final first = startOfWeek(BusinessDate.of(day));
      return (
        first.asUtcMidnight,
        first.addDays(DateTime.daysPerWeek).asUtcMidnight,
      );
    case RepeatUnit.month:
      return (monthStart(day), monthStart(day, 1));
    case RepeatUnit.year:
      return (DateTime.utc(day.year), DateTime.utc(day.year + 1));
  }
}
