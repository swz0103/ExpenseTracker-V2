import 'package:core/foundation_values.dart' show BusinessDate;
import 'package:kernel/kernel.dart';
import 'package:ledger_postings/model/vocabulary.dart';

import '../journal/parity.dart';
import '../models/models.dart';
import 'write_batch.dart';

/// The most records a change may touch for the journal's check after it
/// to read back what each was posted as before and after
/// ([scopeOfWrite]): past it, the change's own accounts and months are
/// compared over their whole history, as an import's are.
const scopeReadsUpTo = 64;

/// What of the book the journal's check compares after [batch] was kept
/// (PRF-01): the accounts, months and stocks it touched, and its
/// accounts' balances from the first day it touched on, never the whole
/// book for one entry.
///
/// [postings] are the postings of every record the change posted afresh
/// or took away, as they stood before it and as they stand after (its
/// refunds' too): what a record was before (another account, another
/// day, another stock) is compared as much as what it is now. Null when
/// they were not read ([scopeReadsUpTo]): then a record taken away is
/// not known, and everything is compared, as before. [unknownGone] says
/// whether a record taken away had no postings to tell where it was:
/// everything is compared then too. [accounts] are the book's, by which a posting's
/// account is told as one of them.
ParityScope scopeOfWrite(
  WriteBatch batch, {
  required List<Posting>? postings,
  required bool unknownGone,
  required Iterable<Account> accounts,
}) {
  final dropped = batch.dropped.any(
    (d) =>
        d.$1 == Collection.account ||
        (d.$1 == Collection.entry && (postings == null || unknownGone)),
  );
  if (dropped || batch.categories.isNotEmpty) return everything;
  final touched = <String>{for (final a in batch.accounts) a.id};
  final months = <int>{};
  final codes = <String>{};
  // An account changed changes how its whole history posts (its opening,
  // its card's bills): compared from its first day.
  var fromStart = batch.accounts.isNotEmpty || postings == null;
  int? since;
  void on(Day day) {
    if (day == Day.beforeAll) {
      fromStart = true;
      return;
    }
    months.add(day.monthKey);
    if (since == null || day.ymd < since!) since = day.ymd;
  }

  for (final e in batch.entries) {
    touched.add(e.account);
    if (e.to case final to?) touched.add(to);
    on(Day.of(BusinessDate.of(e.date)));
    if (e.holding case final code?) codes.add(code);
  }
  if (postings != null) {
    final owners = <String, String>{
      for (final a in accounts) ...{
        moneyAccount(a.id).value: a.id,
        pendingInstalments(moneyAccount(a.id)).value: a.id,
      },
    };
    final holding = holdingAccount('').value;
    for (final p in postings) {
      on(p.date);
      final account = p.account.value;
      if (owners[account] case final id?) {
        touched.add(id);
      } else if (account.startsWith(holding)) {
        codes.add(account.substring(holding.length));
      }
    }
  }
  return (
    accounts: touched,
    months: months,
    codes: codes,
    since: fromStart ? null : since,
  );
}

/// Whether [a] and [b] bill a card's purchases on the same days: their
/// closing and due days, the closes moved by hand and the history of
/// both.
bool sameSchedule(Account a, Account b) =>
    a.closingDay == b.closingDay &&
    a.dueDay == b.dueDay &&
    _sameCloses(a.closes, b.closes) &&
    _sameHistory(a, b);

bool _sameCloses(Map<DateTime, DateTime> a, Map<DateTime, DateTime> b) =>
    a.length == b.length && a.entries.every((e) => b[e.key] == e.value);

bool _sameHistory(Account a, Account b) {
  if (a.history.length != b.history.length) return false;
  for (final (i, h) in a.history.indexed) {
    final o = b.history[i];
    if (h.until != o.until ||
        h.closingDay != o.closingDay ||
        h.dueDay != o.dueDay) {
      return false;
    }
  }
  return true;
}
