import 'package:design/display/date.dart';
import 'package:core/time/utc_days.dart';

import '../../../core/ledger/ledger.dart';
import '../model/record_rows.dart';

/// The lines 紀錄 lists, newest first: a week's line, a day's heading,
/// or one of the day's entries (2026-12-20: this week open, the weeks
/// before it folded to one line each).

/// One line of the record list.
sealed class RecordLine {}

/// A week, by its first day ([start], a Sunday), with its first and last
/// listed days ([from], [end]),
/// how many rows it holds, whether they are [folded] away under it, and
/// whether it is today's week ([current]), which never folds.
final class WeekLine extends RecordLine {
  WeekLine({
    required this.start,
    required this.from,
    required this.end,
    required this.count,
    required this.folded,
    required this.current,
  });

  final DateTime start;
  final DateTime from;
  final DateTime end;
  final int count;
  final bool folded;
  final bool current;
}

/// A day's date, and while the list is narrowed what its listed entries
/// came to ([sums]); null when it is headed with the day's whole
/// spending.
final class DayLine extends RecordLine {
  DayLine(this.day, this.sums);

  final DateTime day;
  final ({int income, int expense})? sums;
}

/// One of a day's rows: [first] and [last] of its day, so the line of
/// marks runs on between them; [merge] as a record row's `merge`.
final class EntryLine extends RecordLine {
  EntryLine(
    this.entry, {
    required this.merge,
    required this.first,
    required this.last,
  });

  final Entry entry;
  final bool merge;
  final bool first;
  final bool last;
}

/// The week [day] is in, by its Sunday.
DateTime weekOf(DateTime day) => startOfWeek(dayOf(day));

/// The weeks of [days] (newest first) folded until opened: every week
/// before [today]'s; when none of [days] is in today's week or later (a
/// month gone by), every week but the newest.
Set<DateTime> foldedWeeks(Iterable<DateTime> days, DateTime today) {
  final weeks = {for (final d in days) weekOf(d)};
  if (weeks.isEmpty) return const {};
  final now = weekOf(today);
  final open = {
    for (final w in weeks)
      if (!w.isBefore(now)) w,
  };
  return weeks.difference(open.isEmpty ? {weeks.first} : open);
}

/// Each day's heading, then its rows, newest first, one line each; with
/// [daySums], each heading carries what its listed entries sum to.
///
/// With [today], the rows go by week, each under a [WeekLine]; the weeks
/// [foldedWeeks] folds and [opened] does not open show their line only.
List<RecordLine> recordLines(
  List<RecordRow> shown, {
  Map<DateTime, ({int income, int expense})>? daySums,
  DateTime? today,
  Set<DateTime> opened = const {},
}) {
  final folded = today == null
      ? const <DateTime>{}
      : foldedWeeks([
          for (final r in shown) r.entry.date,
        ], today).difference(opened);
  final lines = <RecordLine>[];
  for (final (i, (:entry, :merge)) in shown.indexed) {
    final day = entry.date;
    final firstOfDay = i == 0 || shown[i - 1].entry.date != day;
    if (today != null) {
      final week = weekOf(day);
      if (i == 0 || weekOf(shown[i - 1].entry.date) != week) {
        final ofWeek = shown
            .skip(i)
            .takeWhile((r) => weekOf(r.entry.date) == week);
        lines.add(
          WeekLine(
            start: week,
            from: dayOf(ofWeek.last.entry.date),
            end: dayOf(day),
            count: ofWeek.length,
            folded: folded.contains(week),
            current: week == weekOf(today),
          ),
        );
      }
      if (folded.contains(week)) continue;
    }
    if (firstOfDay) {
      lines.add(
        DayLine(
          day,
          daySums == null ? null : daySums[day] ?? (income: 0, expense: 0),
        ),
      );
    }
    lines.add(
      EntryLine(
        entry,
        merge: merge,
        first: firstOfDay,
        last: i == shown.length - 1 || shown[i + 1].entry.date != day,
      ),
    );
  }
  return lines;
}
