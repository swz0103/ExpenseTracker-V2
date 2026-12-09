import 'dart:collection';

import 'package:core/time/utc_days.dart' show dayOf, monthEnd, monthStarts;
import 'package:ledger_accounts/model.dart' show Account;
import 'package:ledger_entries/model.dart' show Entry;

import '../model/import_book.dart';
import 'import_file.dart' show toCsv;

/// How much an export takes: this month, this year, everything, or from
/// one day to another.
enum ExportSpan { month, year, all, custom }

/// The entries [span] of [book] covers as of [today] ([from] to [to] for
/// [ExportSpan.custom]): every entry written, 預定 ones too. A month, a
/// year and a span of days are read from the book's month index, never
/// from a pass over the whole book (review 86, R86-1); each month is
/// turned oldest first, a month's own as a year's (review 91, R91-5), so
/// [toCsv] writes the same file as from the entries in the order written.
List<Entry> exportEntries(
  ImportBook book,
  ExportSpan span, {
  required DateTime today,
  required DateTime from,
  required DateTime to,
}) {
  // [ImportBook.inMonth] is newest day first, the later written first
  // within a day: turned, the oldest day first, in the order written.
  Iterable<Entry> months(DateTime first, DateTime last) => [
    for (final m in monthStarts(first, last))
      // Exception to as-of-today: an export.
      ...book.inMonth(m.year, m.month).reversed,
  ];
  return switch (span) {
    // Exception to as-of-today: an export. Turned as a year's months are:
    // each day in the order written (review 91, R91-5).
    ExportSpan.month => [...months(today, today)],
    ExportSpan.year => [
      ...months(DateTime.utc(today.year), DateTime.utc(today.year, 12)),
    ],
    // Exception to as-of-today: an export. A snapshot, as the writing
    // apart reads it across awaits (review 91, R91-2): the month lists,
    // never changed once handed out, held as they are, not a copy of
    // every entry on the screen's isolate (the export gate).
    ExportSpan.all => _Months([...book.newestMonths].reversed.toList()),
    ExportSpan.custom => [
      // Days, not instants: the entry's, [from]'s and [to]'s own fields.
      for (final e in months(from, to))
        if (!dayOf(e.date).isBefore(dayOf(from)) &&
            !dayOf(e.date).isAfter(dayOf(to)))
          e,
    ],
  };
}

/// How many entries [exportEntries] gives for the same [span], counted
/// from the month index without gathering them: what the export sheet
/// shows on each build, its list made only when 匯出 is tapped (review
/// 101, R101-10). A month inside [from] to [to] counts whole; only the
/// two months at its ends are read day by day.
int exportCount(
  ImportBook book,
  ExportSpan span, {
  required DateTime today,
  required DateTime from,
  required DateTime to,
}) {
  int months(DateTime first, DateTime last) {
    var n = 0;
    for (final m in monthStarts(first, last)) {
      // Exception to as-of-today: an export.
      n += book.inMonth(m.year, m.month).length;
    }
    return n;
  }

  switch (span) {
    case ExportSpan.month:
      return months(today, today);
    case ExportSpan.year:
      return months(DateTime.utc(today.year), DateTime.utc(today.year, 12));
    case ExportSpan.all:
      return book.entries.length;
    case ExportSpan.custom:
      final (first, last) = (dayOf(from), dayOf(to));
      var n = 0;
      for (final m in monthStarts(from, to)) {
        final lastDay = monthEnd(m.year, m.month);
        // Exception to as-of-today: an export.
        final month = book.inMonth(m.year, m.month);
        if (!m.isBefore(first) && !lastDay.isAfter(last)) {
          n += month.length;
          continue;
        }
        for (final e in month) {
          final day = dayOf(e.date);
          if (!day.isBefore(first) && !day.isAfter(last)) n++;
        }
      }
      return n;
  }
}

/// What an export writes, apart from the book: the `entries` and every
/// account they name, by id. Plain values, so it can be sent to a worker
/// isolate whole ([writeExport]); nothing of the ledger goes with it.
typedef CsvExport = ({Map<String, Account> accounts, List<Entry> entries});

/// [entries] of [book] with the accounts they name, as [book] reads each
/// ([ImportBook.account]), to be written apart ([writeExport]).
CsvExport exportOf(ImportBook book, List<Entry> entries) {
  final accounts = <String, Account>{};
  void note(List<Entry> list) {
    for (final e in list) {
      if (!accounts.containsKey(e.account)) {
        accounts[e.account] = book.account(e.account);
      }
      if (e.to case final to? when !accounts.containsKey(to)) {
        accounts[to] = book.account(to);
      }
    }
  }

  // Of 全部, the months as held, each a plain list gone through at its
  // fastest: the order does not matter here (the export gate).
  if (entries is _Months) {
    entries._months.forEach(note);
  } else {
    note(entries);
  }
  return (accounts: accounts, entries: entries);
}

/// [export] as CSV ([toCsv]): what a worker isolate runs, given only
/// [exportOf]'s plain values (review 86, R86-1).
String writeExport(CsvExport export) {
  final accounts = export.accounts;
  return toCsv((id) => accounts[id]!, export.entries);
}

/// Months, each newest first ([ImportBook.inMonth]), as one list of
/// their entries, the oldest month first and each turned: the oldest day
/// first, a day's in the order written. Read, never copied: indexed by a
/// search of where each month starts, gone through a month at a time.
final class _Months extends ListBase<Entry> {
  _Months(this._months)
    : _starts = [
        for (var i = 0, at = 0; i < _months.length; at += _months[i++].length)
          at,
      ],
      length = _months.fold(0, (sum, m) => sum + m.length);

  final List<List<Entry>> _months;

  /// Where each month starts in the list.
  final List<int> _starts;

  @override
  final int length;

  @override
  set length(int _) => throw UnsupportedError('an export is read only');

  /// The month [index] falls in: the last that starts at or before it.
  int _monthOf(int index) {
    var low = 0;
    var high = _starts.length - 1;
    while (low < high) {
      final mid = (low + high + 1) ~/ 2;
      if (_starts[mid] <= index) {
        low = mid;
      } else {
        high = mid - 1;
      }
    }
    return low;
  }

  @override
  Entry operator [](int index) {
    RangeError.checkValidIndex(index, this);
    final m = _monthOf(index);
    final month = _months[m];
    return month[month.length - 1 - (index - _starts[m])];
  }

  @override
  void operator []=(int index, Entry value) =>
      throw UnsupportedError('an export is read only');

  @override
  Iterator<Entry> get iterator =>
      _months.expand((month) => month.reversed).iterator;

  /// [start] to [end], a month at a time from the one [start] is in:
  /// what the writing apart sends, a chunk at a time.
  @override
  List<Entry> sublist(int start, [int? end]) {
    final last = RangeError.checkValidRange(start, end, length);
    final taken = <Entry>[];
    for (var m = _monthOf(start); taken.length < last - start; m++) {
      final month = _months[m];
      final from = start + taken.length - _starts[m];
      final to = last - _starts[m] < month.length
          ? last - _starts[m]
          : month.length;
      for (var i = from; i < to; i++) {
        taken.add(month[month.length - 1 - i]);
      }
    }
    return taken;
  }
}
