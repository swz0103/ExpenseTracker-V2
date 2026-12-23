import 'dart:convert';

import 'package:core/foundation_values.dart' show BusinessDate;
import 'package:vault/backup_security.dart';

import 'package:design/display/amount.dart';

import '../../../core/ledger/ledger.dart';

import 'package:design/display/date.dart';

import 'package:design/words/status_words.dart';

import '../../../core/messages/recurring_messages.dart';
import '../../../core/messages/shell_messages.dart' show ShellWords;

/// What the inbox brought when the ledger opened: how many recurring
/// items were booked; what was recorded again from a notification or the
/// widget, with what takes it back; and what could not be, for the person
/// to look at.
typedef InboxOutcome = ({
  int booked,
  List<Entry> recorded,
  Undo? takeBack,
  List<String> review,
});

/// The parts of the ledger the inbox is applied to
/// (docs/adr/0013-models-take-what-they-use.md).
typedef InboxBook = ({
  RecurringReader recurring,
  RecurringService service,
  RecurringCommands commands,
  EntryReader entries,

  /// Why an entry would be refused; null when it would not be.
  RecordIssue? Function(Entry entry) refusal,

  /// Adds entries, all or none, and hands back what takes them back.
  Undo Function(List<Entry> entries) record,

  /// Whether an account is still in use.
  bool Function(String account) isOpen,
});

/// Applies the requests written while the ledger was locked. An entry to
/// record again is recorded on the day it was asked for, as 記一筆 starts
/// from it: the same category, merchant, account and amount. A
/// 「確認入帳」 books its recurring item when that day is the one still
/// due, the same as confirming it on the page; one booked since (by hand
/// or by itself) is let go. Anything else is not guessed at but listed:
/// an item deleted, paused or with an earlier day still unbooked, a
/// booking the ledger refuses (such as one in another currency with no
/// rate yet), and
/// requests that cannot be read (sealed for a ledger restored over).
InboxOutcome applyInbox(List<InboxItem> items, InboxBook book) {
  final InboxBook(:recurring, :service, :commands) = book;
  var booked = 0;
  final again = <Entry>[];
  var unreadable = 0;
  final review = <String>[];
  for (final item in items) {
    final plain = item.plain;
    final request = plain == null ? null : _read(plain);
    if (request == null) {
      unreadable++;
      continue;
    }
    final (kind, id, day) = request;
    if (kind == _again) {
      _recordAgain(book, item.name, id, day, again, review);
      continue;
    }
    final label = formatMd(day);
    Recurring? found;
    for (final r in recurring.all) {
      if (r.id == id) found = r;
    }
    if (found == null) {
      review.add('$label 確認的定期項目已刪除，沒有入帳');
      continue;
    }
    if (!found.active) {
      review.add('「${found.name}」${StatusWords.paused}，$label 的確認沒有入帳');
      continue;
    }
    // The day confirmed is booked on that day (D66), if it is still open.
    final open = service.unpostedDates(found, from: day, to: day).isNotEmpty;
    final refusal = open ? commands.refusalOf(found, day: day) : null;
    if (refusal != null) {
      // Booked as the ledger keeps it, or not at all: told, not guessed.
      review.add(inboxRefused(found.name, label, refusal));
    } else if (open) {
      commands.confirm(found, day: day);
      booked++;
    }
    // Otherwise that day is booked already, or let go.
    final pending = service.pendingDate(found);
    if (pending != null && pending.isBefore(day)) {
      review.add('「${found.name}」還有 ${formatMd(pending)} 那期沒入帳，請到定期交易確認');
    }
  }
  if (unreadable > 0) {
    review.add(
      '有 ${countOf(unreadable, CountUnit.notes)}通知上的確認無法讀取（可能是換帳本前留下的），${StatusWords.skipped}',
    );
  }
  return (
    booked: booked,
    recorded: again,
    takeBack: again.isEmpty ? null : book.record(again),
    review: review,
  );
}

/// Adds to [again] the entry [id] once more on [day], or says in [review]
/// why it is not recorded. It is known by the inbox's [name] for it, so
/// one applied before (the app stopped before the inbox was emptied) is
/// not recorded twice.
void _recordAgain(
  InboxBook book,
  String name,
  String id,
  DateTime day,
  List<Entry> again,
  List<String> review,
) {
  final key = 'again-${name.split('.').first}';
  if (book.entries.byId(key) != null) return;
  final source = book.entries.byId(id);
  if (source == null) {
    review.add(ShellWords.inboxGone);
    return;
  }
  final entry = Entry(
    id: key,
    date: day,
    type: source.type,
    amount: source.amount,
    account: source.account,
    category: source.category,
    merchant: source.merchant,
    home: source.home,
  );
  final label = source.merchant.isEmpty ? source.category : source.merchant;
  if (!book.isOpen(source.account)) {
    review.add(inboxNotRecorded(label, formatMd(day)));
    return;
  }
  if (book.refusal(entry) case final issue?) {
    review.add(inboxNotRecorded(label, formatMd(day), issue));
    return;
  }
  again.add(entry);
}

/// The kinds of request: a recurring item's day confirmed, and an entry
/// to record again.
const _confirm = 'confirm';
const _again = 'again';

/// The kind of [plain], what it names (a recurring item, or an entry) and
/// its day; null when it does not read.
(String, String, DateTime)? _read(List<int> plain) {
  try {
    final json = jsonDecode(utf8.decode(plain));
    if (json is! Map<String, Object?>) return null;
    return switch (json) {
      {
        'kind': _confirm,
        'recurring': final String id,
        'day': final String day,
      } =>
        (_confirm, id, BusinessDate.parse(day).asUtcMidnight),
      {'kind': _again, 'entry': final String id, 'day': final String day} => (
        _again,
        id,
        BusinessDate.parse(day).asUtcMidnight,
      ),
      _ => null,
    };
  } on FormatException {
    // A line that cannot be read is left out, and counted for the person
    // (`unreadable` above).
    return null;
  }
}
