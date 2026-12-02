import 'package:core/time/utc_days.dart' show dayOf, monthStarts;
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
    // Exception to as-of-today: an export. A copy: the book's list is a
    // live view, and the writing apart reads it across awaits (review 91,
    // R91-2).
    ExportSpan.all => book.entries.toList(),
    ExportSpan.custom => [
      // Days, not instants: the entry's, [from]'s and [to]'s own fields.
      for (final e in months(from, to))
        if (!dayOf(e.date).isBefore(dayOf(from)) &&
            !dayOf(e.date).isAfter(dayOf(to)))
          e,
    ],
  };
}

/// What an export writes, apart from the book: the `entries` and every
/// account they name, by id. Plain values, so it can be sent to a worker
/// isolate whole ([writeExport]); nothing of the ledger goes with it.
typedef CsvExport = ({Map<String, Account> accounts, List<Entry> entries});

/// [entries] of [book] with the accounts they name, as [book] reads each
/// ([ImportBook.account]), to be written apart ([writeExport]).
CsvExport exportOf(ImportBook book, List<Entry> entries) {
  final accounts = <String, Account>{};
  for (final e in entries) {
    if (!accounts.containsKey(e.account)) {
      accounts[e.account] = book.account(e.account);
    }
    if (e.to case final to? when !accounts.containsKey(to)) {
      accounts[to] = book.account(to);
    }
  }
  return (accounts: accounts, entries: entries);
}

/// [export] as CSV ([toCsv]): what a worker isolate runs, given only
/// [exportOf]'s plain values (review 86, R86-1).
String writeExport(CsvExport export) {
  final accounts = export.accounts;
  return toCsv((id) => accounts[id]!, export.entries);
}
