import '../models/models.dart';

import 'package:core/time/month_arithmetic.dart';

/// Where the entries of 過往投資, which are in no month of the records, are
/// kept beside the months: no month's number.
const pastMonth = -1;

/// The month [e] is in ([monthIndex]), or [pastMonth].
int monthOf(Entry e) =>
    e.isPast ? pastMonth : monthIndex(e.date.year, e.date.month);

/// The entries of [written] (in the order written) by month ([monthOf]),
/// each month newest day first and the last written first within a day:
/// the order of `EntryReader.inMonth`.
///
/// Put in a bucket by day as they come and read out from the last day to
/// the first, each day's bucket backwards: one read of
/// each entry's date, no comparisons. A sort by date and then by place in
/// [written] read each date about twenty times on a large book. A day holds
/// one date when every date is midnight UTC, as the book keeps them; a
/// month with any other date is sorted as before, so the order is the same
/// whatever the dates.
Map<int, List<Entry>> monthsNewestFirst(List<Entry> written) {
  final byMonth = <int, List<List<Entry>?>>{};
  Set<int>? unsorted;
  List<Entry>? past;
  for (final e in written) {
    if (e.isPast) {
      (past ??= []).add(e);
      continue;
    }
    final date = e.date;
    final month = monthIndex(date.year, date.month);
    final days = byMonth[month] ??= List<List<Entry>?>.filled(32, null);
    (days[date.day] ??= []).add(e);
    if (!date.isUtc || date.microsecondsSinceEpoch % _day != 0) {
      (unsorted ??= {}).add(month);
    }
  }
  final months = <int, List<Entry>>{
    for (final MapEntry(key: month, value: days) in byMonth.entries)
      if (unsorted == null || !unsorted.contains(month))
        month: List.unmodifiable([
          for (var day = days.length - 1; day > 0; day--)
            if (days[day] case final bucket?) ...bucket.reversed,
        ]),
  };
  if (unsorted != null) months.addAll(_sorted(written, unsorted));
  if (past != null) months[pastMonth] = _newestDayFirst(past);
  return months;
}

const _day = Duration.microsecondsPerDay;

/// Each of [months] of [written], sorted newest date first and the last
/// written first within one date.
Map<int, List<Entry>> _sorted(List<Entry> written, Set<int> months) {
  final groups = <int, List<(int, Entry)>>{};
  for (final (i, e) in written.indexed) {
    final month = monthOf(e);
    if (months.contains(month)) (groups[month] ??= []).add((i, e));
  }
  return {
    for (final MapEntry(key: month, value: found) in groups.entries)
      month: List.unmodifiable([
        for (final (_, e) in found..sort(_newestFirst)) e,
      ]),
  };
}

int _newestFirst((int, Entry) a, (int, Entry) b) {
  final byDate = b.$2.date.compareTo(a.$2.date);
  return byDate != 0 ? byDate : b.$1.compareTo(a.$1);
}

/// [written] in one list, whatever the months.
List<Entry> _newestDayFirst(List<Entry> written) => List.unmodifiable([
  for (final (_, e) in [...written.indexed]..sort(_newestFirst)) e,
]);
