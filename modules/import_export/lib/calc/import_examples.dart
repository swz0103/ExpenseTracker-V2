import 'package:core/foundation_values.dart' show BusinessDate;
import 'package:domain/data_exchange.dart';
import 'package:ledger_accounts/model.dart' show Account;
import 'package:ledger_entries/model.dart';

import '../model/import_book.dart';
import '../model/words.dart';
import 'import.dart' show LineExample;
import 'import_lines.dart' show LineCell;

/// The line of [cell] as a question about an account shows it (review
/// 121, R121-2): of its receiving end when [into].
LineExample lineExampleOf(LineCell cell, {required bool into}) {
  final received = cell(ExchangeColumn.received);
  final to = cell(ExchangeColumn.into);
  return (
    day: cell(ExchangeColumn.date),
    amount: into && received.isNotEmpty
        ? received
        : cell(ExchangeColumn.amount),
    what: [
      cell(ExchangeColumn.merchant),
      cell(ExchangeColumn.note),
      if (to.isNotEmpty) ImportPageWords.transferTo(to),
      cell(ExchangeColumn.category),
    ].firstWhere((w) => w.isNotEmpty, orElse: () => ''),
  );
}

/// What each of [accounts] offered is told by (review 121, R121-2): its
/// latest entry in [book], or, of one an import adds, its first line in
/// the file ([firstOf]).
Map<String, LineExample> accountExamplesOf(
  ImportBook book,
  Iterable<Account> accounts,
  LineExample? Function(String id) firstOf,
) {
  final found = latestExamplesOf(book, {
    for (final a in accounts)
      if (book.holdsAccount(a.id)) a.id,
  });
  for (final a in accounts) {
    if (!book.holdsAccount(a.id)) {
      if (firstOf(a.id) case final first?) found[a.id] = first;
    }
  }
  return found;
}

/// The latest entry of [book] naming each of [ids], as a question shows
/// it: one pass from the newest month, stopped once all are found.
Map<String, LineExample> latestExamplesOf(ImportBook book, Set<String> ids) {
  final found = <String, LineExample>{};
  if (ids.isEmpty) return found;
  final left = {...ids};
  // Exception to as-of-today: an account's latest entry of any day
  // tells it apart from another of its name.
  for (final month in book.newestMonths) {
    for (final e in month) {
      for (final id in [e.account, ?e.to]) {
        if (left.remove(id)) found[id] = _exampleOfEntry(book, e, id);
      }
    }
    if (left.isEmpty) break;
  }
  return found;
}

LineExample _exampleOfEntry(ImportBook book, Entry e, String id) {
  final account = book.account(id);
  final to = e.to;
  return (
    day: ExchangeColumn.date.cell.write(BusinessDate.of(e.date)),
    amount: ExchangeColumn.amount.cell.write(
      id == to ? e.arrived : e.amount,
      account.currency,
      coded: account.foreign,
    ),
    what: [
      e.merchant,
      e.note,
      if (to != null) ImportPageWords.transferTo(book.account(to).name),
      e.category,
    ].firstWhere((w) => w.isNotEmpty, orElse: () => ''),
  );
}
