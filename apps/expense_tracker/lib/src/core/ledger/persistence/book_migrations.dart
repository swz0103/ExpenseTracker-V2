// Exception to ledger words: the tags earlier versions identified
// cashback, an annual fee and an e-invoice by, read once by book step 4.
import 'dart:convert';
import 'dart:math' show max;

import 'package:core/foundation_values.dart' show PublicId;
import 'package:core/time/calendar_day.dart' show BusinessDate;
import 'package:core/time/utc_days.dart' show dayOf;
import 'package:ledger_entries/model.dart'
    show Entry, EntryMark, EntryType, homeCode;
import 'package:ledger_entries/rules.dart' show refundShare;

import 'package:storage/storage.dart';

import '../models/models.dart' show Recurring, RepeatUnit;
import 'codec/category_refs.dart';
import 'trash_clock_kept.dart' show markTrashStarted;
import 'codec/row_decoding.dart';
import 'ledger_data_source.dart' show Collection;
import 'old_shapes_step.dart';
import 'record_version.dart';

export 'book_apart.dart';

// The book's own version, and the steps that bring a book kept by an
// earlier version of the app up to it. The store's layout (its tables)
// has its own ladder in the storage package; a record's shape has its
// version in each row (record_version.dart). This is what lies between:
// changes across the records of a book, such as which category a record
// names and how.

/// The store keeps the book's version under
/// [EncryptedDatabase.bookVersionKey]: how many of [bookSteps] it has
/// been through. A book kept before versions were has none: 0. A backup
/// carries it, so a book restored is not brought up again.

/// One step up: reads the rows of [store] and writes what changes through
/// [writer], inside the transaction every step of an opening shares. A
/// row that cannot be read, or that a later version wrote, is left
/// exactly as it is. [today] is the day the book is brought up on, which
/// a step that keeps what it did dates it by (step 9).
typedef BookStep = void Function(
  RowStore store,
  RowWriter writer,
  DateTime today,
);

/// `bookSteps[n]` brings a book at version n to n + 1. A change across
/// the records of a book adds a step at the end; a step is never changed
/// once released, since books already through it will not run it again.
/// Step 9 is the one exception (reviews 112 and 114): it was changed
/// after its first release, and again after its second, and steps 10 and
/// 11 repair what those releases left in the books already through it.
const List<BookStep> bookSteps = [
  _categoryIds,
  _namesToIds,
  _refundsMirrorPurchases,
  _marksFromTags,
  _trashedRefundsMirrorPurchases,
  _loanStarts,
  _firstDueMonths,
  _firstAskedMonths,
  putOldShapesRight,
  _missingAccountOut,
  _receivedOffMoved,
];

/// The version this app brings every book it opens up to.
final bookVersion = bookSteps.length;

/// Where a book opened stands against this app's [bookVersion].
enum BookStanding {
  /// Nothing kept yet: a ledger just made, to be given its first records.
  fresh,

  /// Kept at an earlier version: the steps it lacks are due.
  behind,

  /// At this version.
  current,

  /// Brought up by a later version of the app. It opens as it is: each
  /// row a later version wrote is set aside, the rest read.
  ahead,
}

BookStanding standingOf(EncryptedDatabase store) {
  final version = store.meta(EncryptedDatabase.bookVersionKey);
  if (version == null && store.count == 0) return BookStanding.fresh;
  final at = version ?? 0;
  if (at < bookVersion) return BookStanding.behind;
  return at == bookVersion ? BookStanding.current : BookStanding.ahead;
}

/// Runs the steps of [steps] the book in [store] has not been through,
/// on [today], then notes its version, all in one transaction: a step
/// that throws leaves the book as it was. Not a change of the book: no
/// backup is due for it, and the records' revision stays. The journal's
/// mark is forgotten in the same transaction (R112-2), so a journal kept
/// beside the records is posted afresh from what the steps left at the
/// next opening, never trusted for records it did not see written.
/// Nothing is done for a book at or past the version of [steps].
void bringUpBook(
  RowStore store, {
  required DateTime today,
  List<BookStep>? steps,
}) {
  final ladder = steps ?? bookSteps;
  final at = store.meta(EncryptedDatabase.bookVersionKey) ?? 0;
  if (at >= ladder.length) return;
  store.writeWith((w) {
    for (final step in ladder.skip(at)) {
      step(store, w, today);
    }
    w.setMeta(EncryptedDatabase.bookVersionKey, ladder.length);
    store.journal.forgetMark();
  }, counts: false);
}

// Version 8 to 9 (D153) is putOldShapesRight (old_shapes_step.dart): the
// old shapes the app can put right by itself put right once, what was
// done kept to show.

/// Version 9 to 10 (review 112): 找不到的帳戶 as the first release of
/// step 9 made it put outside net worth ([keepMissingAccountOut]).
void _missingAccountOut(RowStore store, RowWriter w, DateTime _) =>
    keepMissingAccountOut(store, w);

/// Version 10 to 11 (review 114): what step 9 said arrived on a record
/// it had just moved taken off again ([dropReceivedOnMoved]).
void _receivedOffMoved(RowStore store, RowWriter w, DateTime _) =>
    dropReceivedOnMoved(store, w);

/// Notes, through [writer], that the book just given its first records
/// is at this app's version.
void markCurrent(RowWriter writer) =>
    writer.setMeta(EncryptedDatabase.bookVersionKey, bookVersion);

/// Notes, through [writer], that the book made [today] is at this app's
/// version ([markCurrent]) and that its trash believes [today]
/// ([markTrashStarted]).
void markStarted(RowWriter writer, DateTime today) {
  markCurrent(writer);
  markTrashStarted(writer, today);
}

/// Version 0 to 1: each category kept by its name, as books were before
/// categories had ids, is given an id and kept under it. Two kept under
/// the same name become one, the later kept.
void _categoryIds(RowStore store, RowWriter w, DateTime _) {
  final named = <String, String>{};
  final shelf = Collection.category.name;
  final rows = store.rows(shelf: shelf);
  for (final row in rows) {
    final json = readableRecord(row.body);
    if (json case {'id': final String id, 'name': final String name}) {
      named[name] = id;
    }
  }
  for (final row in rows) {
    final json = readableRecord(row.body);
    if (json == null || json['id'] != null) continue;
    final name = json['name'];
    if (name is! String) continue;
    final id = named[name] ??= PublicId.generate().value;
    w
      ..drop(shelf, row.id)
      ..put(shelf, id, jsonEncode({...json, 'id': id}));
  }
}

/// Version 1 to 2: each record that names a category by name, where a
/// category of that name is kept, names it by its id. A name no category
/// has stays a name. A budget is kept under what it covers, so one of a
/// category moves under its id. A record of version 1 is of version 2
/// once through this step (record_version.dart).
void _namesToIds(RowStore store, RowWriter w, DateTime _) {
  final ids = <String, String>{};
  for (final row in store.rows(shelf: Collection.category.name)) {
    if (readableRecord(row.body) case {
      'id': final String id,
      'name': final String name,
    }) {
      ids[name] = id;
    }
  }
  for (final shelf in namingCollections) {
    for (final row in store.rows(shelf: shelf)) {
      final json = readableRecord(row.body);
      if (json == null) continue;
      final version = rowVersion(json);
      final byId = namesToIds(shelf, json, (name) => ids[name]);
      if (byId == null && version >= 2) continue;
      final next = {...byId ?? json, '_v': max(version, 2)};
      var key = row.id;
      if (shelf == Collection.budget.name) {
        final moved = budgetKeyAfter(store, row, next);
        if (moved != row.id) {
          w.drop(shelf, row.id);
          key = moved;
        }
      }
      w.put(shelf, key, jsonEncode(next));
    }
  }
}

/// Version 2 to 3: a refund of a split purchase kept without a split is
/// given its share of each part, and a refund kept without tags the
/// purchase's tags, as every refund is written since D65 (the ledger's
/// one rule, `refundShare`): a purchase refunded in full then leaves no
/// category and no tag total behind. The refunds of a purchase are
/// shared in the order the book keeps them, the order the ledger's
/// `refundsOf` gives them in; a tag the refund was given itself is left
/// as it is. A refund on a foreign account kept without a worth at home
/// is given its share of the purchase's (D62), as the composer and an
/// import give it (r13 F2): a split given without one would count its
/// foreign parts as NT$. A refund whose purchase is not kept, or cannot
/// be read, stays as it was.
void _refundsMirrorPurchases(RowStore store, RowWriter w, DateTime _) =>
    _mirrorRefunds(store, w, trash: false);

/// Version 4 to 5: [_refundsMirrorPurchases] for the trash too (review 49
/// 1), which that step left as it was: a refund in the trash, and a
/// refund whose purchase is in the trash, given their share as one in the
/// book was. Purchases are found in the book and the trash; the refunds
/// of a purchase are shared in the book's order, those in the trash after.
/// A refund the earlier step gave its share already is left as it is.
void _trashedRefundsMirrorPurchases(RowStore store, RowWriter w, DateTime _) =>
    _mirrorRefunds(store, w, trash: true);

/// An entry kept on a shelf: in the book, or inside a row of the trash.
typedef _Kept = ({
  String shelf,
  String row,
  Map<String, Object?> entry,

  /// The row's body with [entry] in place of the one it holds.
  String Function(Map<String, Object?> entry) body,
});

/// The entries of [store]'s book, then, with [trash], those of its trash.
List<_Kept> _keptEntries(RowStore store, {required bool trash}) {
  final entries = Collection.entry.name;
  final bin = Collection.trash.name;
  return [
    for (final row in store.rows(shelf: entries))
      if (readableRecord(row.body) case final json?)
        (shelf: entries, row: row.id, entry: json, body: jsonEncode),
    if (trash)
      for (final row in store.rows(shelf: bin))
        if (readableRecord(row.body)
            case final json? && {'entry': final Map<String, Object?> entry})
          (
            shelf: bin,
            row: row.id,
            entry: entry,
            body: (next) => jsonEncode({...json, 'entry': next}),
          ),
  ];
}

/// The rule of [_refundsMirrorPurchases], over the book alone or, with
/// [trash], over the book and its trash.
void _mirrorRefunds(RowStore store, RowWriter w, {required bool trash}) {
  final kept = _keptEntries(store, trash: trash);
  final foreign = <String>{
    for (final row in store.rows(shelf: Collection.account.name))
      if (readableRecord(row.body)
          case {'id': final String id, 'currency': final String currency}
          when currency != homeCode)
        id,
  };
  final byId = <String, Map<String, Object?>>{};
  for (final k in kept) {
    if (k.entry case {'id': final String id}) byId[id] = k.entry;
  }
  // What each purchase's refunds gave back so far, as the rule reads them.
  final earlier = <String, List<Entry>>{};
  for (final k in kept) {
    final json = k.entry;
    if (json['type'] != EntryType.income.name) continue;
    final of = json['refundOf'];
    if (of is! String) continue;
    final original = byId[of];
    final amount = json['amount'];
    if (original == null || amount is! int) continue;
    if (original['type'] != EntryType.expense.name) continue;
    final purchase = _keyed(original);
    if (purchase == null) continue;
    final given = earlier.putIfAbsent(of, () => []);
    final share = refundShare(purchase, amount, earlier: given);
    final ownParts = json['parts'];
    final ownTags = json['tags'];
    final next = {...json};
    var changed = false;
    if ((ownParts is! List || ownParts.isEmpty) && share.parts.isNotEmpty) {
      for (final key in _categoryKeys) {
        next.remove(key);
      }
      next.addAll(_unkey(share.category, entry: true));
      next['parts'] = [
        for (final (key, value) in share.parts)
          {..._unkey(key, entry: false), 'amount': value},
      ];
      changed = true;
    }
    if ((ownTags is! List || ownTags.isEmpty) && share.tags.isNotEmpty) {
      next['tags'] = share.tags;
      changed = true;
    }
    if (json['home'] == null &&
        share.home != null &&
        foreign.contains(json['account'])) {
      next['home'] = share.home;
      changed = true;
    }
    // The refund as it now stands, for the next refund of the purchase.
    if (_keyed(next) case final mine?) given.add(mine);
    if (changed) w.put(k.shelf, k.row, k.body(next));
  }
}

/// Version 3 to 4: an entry the app identified by a tag's words is given
/// its mark (D52), so a tag renamed changes no figure: cashback (income
/// tagged 回饋), an annual fee (spending tagged 年費), an e-invoice
/// (spending tagged 發票); in the trash too. The tags stay as they are.
///
/// Only an entry of the shape the app's own page wrote is marked (r13
/// F7), never one the person merely tagged so: cashback and an annual fee
/// on a card (the card page writes them there and nowhere else), an
/// e-invoice whose note still names its number (`發票 AB12345678`, as the
/// scanner and the import wrote it). One whose note was edited since
/// keeps its tag, unmarked.
void _marksFromTags(RowStore store, RowWriter w, DateTime _) {
  final cards = <String>{
    for (final row in store.rows(shelf: Collection.account.name))
      if (readableRecord(row.body) case {'id': final String id, 'kind': 'card'})
        id,
  };
  Map<String, Object?>? marked(Map<String, Object?> json) {
    if (json['mark'] != null) return null;
    final tags = json['tags'];
    if (tags is! List) return null;
    final onCard = cards.contains(json['account']);
    final note = json['note'];
    final namesInvoice = note is String && _invoiceNote.hasMatch(note);
    final mark = switch (json['type']) {
      'income' when onCard && tags.contains(_rewardTag) => EntryMark.reward,
      'expense' when onCard && tags.contains(_annualFeeTag) =>
        EntryMark.annualFee,
      'expense' when namesInvoice && tags.contains(_invoiceTag) =>
        EntryMark.invoice,
      _ => null,
    };
    return mark == null ? null : {...json, 'mark': mark.name};
  }

  final entries = Collection.entry.name;
  for (final row in store.rows(shelf: entries)) {
    final json = readableRecord(row.body);
    if (json == null) continue;
    if (marked(json) case final next?) {
      w.put(entries, row.id, jsonEncode(next));
    }
  }
  final trash = Collection.trash.name;
  for (final row in store.rows(shelf: trash)) {
    final json = readableRecord(row.body);
    final entry = json?['entry'];
    if (json == null || entry is! Map<String, Object?>) continue;
    if (marked(entry) case final next?) {
      w.put(trash, row.id, jsonEncode({...json, 'entry': next}));
    }
  }
}

/// The tags earlier versions identified these entries by, read once to
/// give them their mark.
// Exception to shared words: the tags as earlier versions wrote them, read
// as they were whatever the screens say now.
const _rewardTag = '回饋';
// Exception to shared words: as above.
const _annualFeeTag = '年費';
// Exception to shared words: the tag as earlier versions wrote it, read
// as it was whatever the screens say now.
const _invoiceTag = '發票';

/// An invoice's number in a note as the scanner and the import wrote it
/// then: the word ([_invoiceTag]), a space, two letters and eight digits.
// Exception to shared words: frozen, the shape of the number as the
// notes of that time were written (invoices.dart's `invoiceNumberShape`
// owns it for what the app writes and reads now); a migration step reads
// old books the same way whatever the app comes to write.
final _invoiceNote = RegExp(
  '(?:^| )$_invoiceTag [A-Z]{2}\\d{8}(?![A-Za-z0-9])',
);

/// The keys an entry names its category under: by id, or by name.
const _categoryKeys = ['categoryId', 'category'];

/// [json], an entry row, as an [Entry] of its amount, split and tags
/// whose categories are opaque keys (`id:` and an id, `name:` and a
/// name), for [refundShare]. Null when not readable.
Entry? _keyed(Map<String, Object?> json) {
  final amount = json['amount'];
  if (amount is! int) return null;
  String? key(Map<String, Object?> m, String nameKey) => switch (m) {
    {'categoryId': final String id} => 'id:$id',
    _ when m[nameKey] is String => 'name:${m[nameKey]}',
    _ => null,
  };
  final parts = <(String, int)>[];
  final kept = json['parts'];
  for (final p in kept is List ? kept : const []) {
    if (p is! Map<String, Object?>) return null;
    final k = key(p, 'name');
    final value = p['amount'];
    if (k == null || value is! int) return null;
    parts.add((k, value));
  }
  final home = json['home'];
  return Entry(
    id: switch (json['id']) {
      final String id => id,
      _ => '',
    },
    date: DateTime.utc(2000),
    type: json['type'] == EntryType.expense.name
        ? EntryType.expense
        : EntryType.income,
    amount: amount,
    account: '',
    category: key(json, 'category') ?? '',
    parts: parts,
    tags: [
      for (final t in switch (json['tags']) {
        final List<Object?> tags => tags,
        _ => const <Object?>[],
      })
        if (t is String) t,
    ],
    home: home is int ? home : null,
  );
}

/// The JSON naming the category of an opaque [key] of [_keyed]: an
/// entry's (`category`) or a part's (`name`), by id or by name.
Map<String, Object?> _unkey(String key, {required bool entry}) =>
    key.startsWith('id:')
    ? {'categoryId': key.substring(3)}
    : {(entry ? 'category' : 'name'): key.substring(5)};

/// The key the budget [row] is kept under once it holds [json]: its
/// category's id when it names one by id and no other budget is kept
/// under that id; else where it is.
String budgetKeyAfter(
  RowStore store,
  StoredRow row,
  Map<String, Object?> json,
) {
  final id = json['categoryId'];
  if (id is! String || id == row.id) return row.id;
  return store.row(row.shelf, id) == null ? id : row.id;
}

/// Version 6 to 7: each recurring item is given the month it was first
/// due in (`Recurring.firstDue`, review 50 2), as the app read it until
/// then: that of its earliest booking in the book, bookings in the trash
/// left out as the app left them out (review 66 5). An item never
/// booked, or given one already, is left.
void _firstDueMonths(RowStore store, RowWriter w, DateTime _) {
  final earliest = <String, String>{};
  void note(Object? json) {
    if (json case {'recurring': final String id, 'date': final String day}) {
      final now = earliest[id];
      if (now == null || day.compareTo(now) < 0) earliest[id] = day;
    }
  }

  for (final row in store.rows(shelf: Collection.entry.name)) {
    note(readableRecord(row.body));
  }
  final shelf = Collection.recurring.name;
  for (final row in store.rows(shelf: shelf)) {
    final json = readableRecord(row.body);
    if (json == null || json['firstDue'] != null) continue;
    final id = json['id'];
    final day = id is String ? earliest[id] : null;
    // A day is kept as 2026-11-05: its month's first is 2026-11-01.
    if (day == null || day.length < 7) continue;
    w.put(
      shelf,
      row.id,
      jsonEncode({...json, 'firstDue': '${day.substring(0, 7)}-01'}),
    );
  }
}

/// Version 7 to 8 (R90-1): each recurring item still without a first
/// month (never booked) is given the month of its first day due from its
/// start, so it no longer rolls forward with today: an item never booked
/// was asked for from this month only, and lost its first period, missed,
/// as the month turned. A book keeps no day an item was made, and the
/// start is the day it was made unless the person chose one, so no period
/// it was ever asked for is lost; one whose start was set back before the
/// day it was made asks for those months too. An item with no start (kept
/// before items had one), or one that never falls due, is left, and asked
/// for from this month as before.
void _firstAskedMonths(RowStore store, RowWriter w, DateTime _) {
  final shelf = Collection.recurring.name;
  for (final row in store.rows(shelf: shelf)) {
    final json = readableRecord(row.body);
    if (json == null || json['firstDue'] != null) continue;
    final first = _firstMonthOf(json);
    if (first == null) continue;
    final month = BusinessDate(first.year, first.month, 1).toString();
    w.put(shelf, row.id, jsonEncode({...json, 'firstDue': month}));
  }
}

/// The month of the first day the item kept as [json] falls due from its
/// start; null for one with no start, or that cannot be read (left as it
/// is, as every step leaves a row it cannot read).
DateTime? _firstMonthOf(Map<String, Object?> json) {
  final day = json['day'];
  final unit = RepeatUnit.values.asNameMap()[json['unit'] ?? 'month'];
  final every = json['every'] ?? 1;
  final start = _dayOf(json['start']);
  if (day is! int || unit == null || every is! int || start == null) {
    return null;
  }
  return Recurring(
    id: '',
    name: '',
    amount: 0,
    day: day,
    account: '',
    category: '',
    unit: unit,
    every: every,
    start: start,
    end: _dayOf(json['end']),
  ).startMonth;
}

/// The day kept as [text] (2026-11-05), at midnight UTC; null for none,
/// or one that cannot be read.
DateTime? _dayOf(Object? text) {
  if (text is! String || !_keptDay.hasMatch(text)) return null;
  return switch (DateTime.tryParse(text)) {
    final day? => dayOf(day),
    null => null,
  };
}

/// How a day is kept: 2026-11-05.
final _keptDay = RegExp(r'^[0-9]{4}-[0-9]{2}-[0-9]{2}$');

/// Step 6 (D131, review 53, 2): a loan with terms keeps the day of its
/// first payment, the first transfer into it, so its months gone are
/// counted from it; one paid nothing yet is left without, and takes the
/// day of its first payment when it comes (`BalanceService.loanStart`).
void _loanStarts(RowStore store, RowWriter w, DateTime _) {
  final loans = <String, String>{};
  final accounts = Collection.account.name;
  for (final row in store.rows(shelf: accounts)) {
    final json = readableRecord(row.body);
    if (json == null || json['loanStart'] != null) continue;
    if (json case {'id': final String id, 'kind': 'loan', 'months': int _}) {
      loans[id] = row.id;
    }
  }
  if (loans.isEmpty) return;
  final first = <String, String>{};
  for (final row in store.rows(shelf: Collection.entry.name)) {
    final json = readableRecord(row.body);
    if (json case {'to': final String to, 'date': final String day}
        when loans.containsKey(to)) {
      final kept = first[to];
      if (kept == null || day.compareTo(kept) < 0) first[to] = day;
    }
  }
  for (final row in store.rows(shelf: accounts)) {
    final json = readableRecord(row.body);
    final id = json?['id'];
    if (json == null || id is! String || !loans.containsKey(id)) continue;
    if (first[id] case final day?) {
      w.put(accounts, row.id, jsonEncode({...json, 'loanStart': day}));
    }
  }
}
