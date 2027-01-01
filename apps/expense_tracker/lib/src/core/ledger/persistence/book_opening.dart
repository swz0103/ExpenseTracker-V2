import 'package:ledger_entries/rules.dart' show namesOnLoops;
import 'package:core/time/calendar_day.dart' show BusinessDate;
import 'package:storage/storage.dart';

import '../models/models.dart';
import 'codec/category_refs.dart';
import 'market_rows.dart';
import 'codec/capture_json.dart';
import 'codec/goal_json.dart';
import 'codec/record_json.dart';
import 'codec/record_shape.dart';
import 'codec/row_decoding.dart';
import 'codec/same_values.dart';
import 'quarantine.dart';
import 'record_version.dart';
import '../repositories/holding_repository.dart'
    show ReadHoldings, readHoldings;
import 'write_batch.dart' show Collection;
import 'trash_expiry.dart';
import '../trash_clock.dart' show TrashClock;
import 'codec/book_settings_json.dart' show settingShelf;

export 'trash_expiry.dart' show TrashExpiry, goneShelf, noteGoneAt;

/// The shelf of the forms put aside in the composer, by tab.
const draftShelf = 'draft';

/// The book's records as this version reads them, from the rows as kept
/// ([decodeBook]): what the ledger is made of, what was set aside and
/// why, and what opening it drops from the file.
///
/// Plain values only, so it is made on a worker isolate and sent to the
/// screen's (the book is decoded once, there).
final class DecodedBook {
  DecodedBook._({
    required this.accounts,
    required this.loans,
    required this.categories,
    required this.entries,
    required this.budgets,
    required this.recurring,
    required this.goals,
    required this.captures,
    required this.trash,
    required this.market,
    required this.receipts,
    required this.drafts,
    required this.settings,
    required this.aside,
    required this.namesOf,
    required this.categoryNames,
    required this.entryPlaces,
    required this.expired,
    required this.expiredCounts,
    required this.holdings,
    required this.marketFolds,
  });

  final List<Account> accounts;

  /// The loans' terms, read from beside their accounts' fields, by
  /// account id.
  final Map<String, LoanTerms> loans;
  final List<Category> categories;
  final List<Entry> entries;
  final List<Budget> budgets;
  final List<Recurring> recurring;
  final List<Goal> goals;
  final List<Capture> captures;

  /// The entries in the trash still kept, the latest put there first.
  final List<Trashed> trash;

  /// The rows of [marketShelf], as kept, with the months long gone
  /// folded into a row each ([marketFolds]).
  final List<StoredRow> market;

  /// What folds the months long gone of the market into a row each
  /// (`foldedMarket`), worked out with the book on its worker
  /// as it opens: the changes to write, and the day rows they
  /// were worked out from, to check against the rows kept when they are
  /// written (`foldStillApplies`). None without a day, or with nothing
  /// to fold.
  final ({List<RowChange> changes, Map<String, String> from}) marketFolds;

  /// Each receipt's and draft's body, by id.
  final Map<String, String> receipts;
  final Map<String, String> drafts;

  /// The settings the book keeps, as kept, by id.
  final Map<String, String> settings;

  /// The rows set aside, each with why.
  final List<QuarantinedRow> aside;

  /// What each record (`shelf/id`) names by name ([namesToIds]).
  final Map<String, Set<String>> namesOf;

  /// Each category's id and name, as kept: what they stand for first.
  final List<(String, String)> categoryNames;

  /// Where each of [entries] stands in the order written, beside it (its
  /// row's place): for the screens' book, which takes the entries in that
  /// order without a lookup by id. Never a map by id: one was built on
  /// every opening, sent to the screen's isolate and kept there.
  final List<int> entryPlaces;

  /// What opening drops from the file: the entries in the trash longer
  /// than it keeps them, their receipts, and the notes of deletions as
  /// old; and the entries of the trash stamped anew (`StampAnew`). One
  /// write, a change of the book ([expiredCounts]) only when an entry goes
  /// for good.
  final List<RowChange> expired;
  final bool expiredCounts;

  /// The holdings replayed as of the day it was read for, worked out
  /// with the book (on its worker as it opens): what the ledger
  /// adopts in place of replaying them itself. None without a day.
  final ReadHoldings? holdings;
}

/// [rows] by shelf, in the order given.
Map<String, List<StoredRow>> shelvesOf(Iterable<StoredRow> rows) {
  final shelves = <String, List<StoredRow>>{};
  for (final row in rows) {
    (shelves[row.shelf] ??= []).add(row);
  }
  return shelves;
}

/// Reads the book from its rows by shelf, as this version reads it: each
/// record decoded, brought up to this version and read; a row that is not
/// a JSON object, that a later version wrote, or that cannot be read is
/// set aside instead ([DecodedBook.aside]), and the rest of the book
/// opens. [expiry], the trash's count of time, tells what has expired:
/// the entries of the trash it lets go of ([TrashClock.goneAt],
/// [dueOfTrash]) and the notes of deletions as old ([noteGoneAt]); and
/// stamps the entries of the trash it has not stamped (`StampAnew`);
/// none drops and stamps nothing. [entryRows], the entries' rows, are
/// gone through once, as they are decoded, in place of the entry shelf
/// of [shelves]: a page at a time as a book opens. [entryTail],
/// the last of the entry rows already decoded elsewhere ([decodeRows], on
/// a second worker as a large book opens), is taken as it is, each
/// record let go once read; with it, [entryRows] are a list, and a row
/// of the tail needs no body.
DecodedBook decodeBook(
  Map<String, List<StoredRow>> shelves, {
  TrashExpiry? expiry,
  DateTime? today,
  DecodedRecords? entryTail,
  Iterable<StoredRow>? entryRows,
}) {
  final unreadable = {for (final c in Collection.values) c: Quarantine()};
  final reader = _RecordReader(
    shelves,
    _records(shelves, unreadable, entryTail, entryRows),
    entryRows,
  );
  // One copy of what entries repeat, for the whole book.
  final same = SameValues();
  // What each category id stands for first: a category's parent and every
  // other record name theirs through it.
  final categoryNames = reader.categoryNames();
  final refs = CategoryRefs()..fill(categoryNames);
  final categories = reader.withoutLoops(
    reader.read(Collection.category, (j) => categoryFromJson(j, refs)),
  );
  final anew = StampAnew(expiry);
  final trash = _trashOf(shelves, reader, anew, refs, same);
  final expired = ExpiredAt(expiry, trash, shelves[goneShelf]);
  // Each entry's place in the order written, beside it: its row's.
  final entryPlaces = <int>[];
  final entries = reader.read(
    Collection.entry,
    (j) => entryFromJson(j, refs, same),
    seqs: entryPlaces,
  );
  final (folded, holdings) = _marketAsOf(shelves, today, entries);
  reader.dropFaulty(holdings, entries, entryPlaces);
  final accountRows = reader.read(
    Collection.account,
    (json) => (accountFromJson(json), loanTermsFromJson(json)),
  );
  return DecodedBook._(
    accounts: [for (final (a, _) in accountRows) a],
    loans: {for (final (a, terms) in accountRows) a.id: ?terms},
    categories: categories,
    entries: entries,
    entryPlaces: entryPlaces,
    budgets: reader.read(Collection.budget, (j) => budgetFromJson(j, refs)),
    recurring: reader.read(
      Collection.recurring,
      (j) => recurringFromJson(j, refs),
    ),
    goals: reader.read(Collection.goal, goalFromJson),
    captures: reader.read(Collection.capture, captureFromJson),
    trash: [
      for (final t in trash.reversed)
        if (!expired.ids.contains(t.entry.id)) t,
    ],
    market: folded.rows,
    receipts: _bodiesOn(shelves, Collection.receipt.name),
    drafts: _bodiesOn(shelves, draftShelf),
    settings: _bodiesOn(shelves, settingShelf),
    // Those that cannot be read at all first, shelf by shelf, then those
    // read but refused, in the order they were met.
    aside: [
      for (final c in Collection.values) ...[
        ...unreadable[c]!.rows,
        // The tail's after the head's, as when all are decoded here.
        if (c == Collection.entry) ...?entryTail?.aside,
      ],
      ...reader.aside.rows,
    ],
    namesOf: reader.namesOf,
    categoryNames: categoryNames,
    expired: [...expired.changes, ...anew.changes(trash), ...expired.noted],
    // Only an entry gone for good is a change of the book.
    expiredCounts: expired.ids.isNotEmpty,
    holdings: holdings,
    marketFolds: (changes: folded.changes, from: folded.from),
  );
}

/// The market as kept, the months long gone folded into a row each as
/// of [today], and the holdings of [entries] replayed as of it: neither
/// folded nor replayed without a day. A row that cannot be read is told
/// when the market is read (`readMarket`), on the screen's isolate.
(
  ({List<StoredRow> rows, List<RowChange> changes, Map<String, String> from}),
  ReadHoldings?,
)
_marketAsOf(
  Map<String, List<StoredRow>> shelves,
  DateTime? today,
  List<Entry> entries,
) {
  final kept = shelves[marketShelf] ?? const <StoredRow>[];
  // The prices typed by hand, on their own shelf, read with the market's.
  final typed = shelves[typedShelf] ?? const <StoredRow>[];
  if (today == null) {
    return (
      (rows: [...kept, ...typed], changes: const [], from: const {}),
      null,
    );
  }
  final folded = foldedMarket(kept, BusinessDate.of(today));
  final rows = [...folded.rows, ...typed];
  final market = readMarket(rows, history: false);
  final days = quoteDaysOf(market);
  return (
    (rows: rows, changes: folded.changes, from: folded.from),
    readHoldings(
      holdingsOf(market),
      entries,
      today,
      pricedOn: (code) => days[code] ?? market.quotedOn,
    ),
  );
}

/// Each row's body on [shelf] of [shelves], by id.
Map<String, String> _bodiesOn(
  Map<String, List<StoredRow>> shelves,
  String shelf,
) => {
  for (final row in shelves[shelf] ?? const <StoredRow>[]) row.id: row.body,
};

/// The entries of the trash as read ([StampAnew] stamping those with no
/// stamp of the count), each with its row's place: an entry moved to the
/// trash keeps it.
List<Trashed> _trashOf(
  Map<String, List<StoredRow>> shelves,
  _RecordReader reader,
  StampAnew anew,
  CategoryRefs refs,
  SameValues same,
) {
  final places = {
    for (final row in shelves[Collection.trash.name] ?? const <StoredRow>[])
      row.id: row.seq,
  };
  return [
    for (final t in reader.read(
      Collection.trash,
      (j) => anew.read(j, trashedFromJson(j, refs, same)),
    ))
      Trashed(
        t.entry,
        t.on,
        order: places[t.entry.id],
        letGo: t.letGo,
        spentOn: t.spentOn,
        since: t.since,
      ),
  ];
}

/// Reads the records of a shelf ([read]): each row's record decoded
/// (as `_records` decodes them) and read, one that cannot be read or that breaks the shape
/// rules set aside ([aside]), and what each record names by name noted
/// ([namesOf]). The entries' rows are those given, when they are.
final class _RecordReader {
  _RecordReader(this._shelves, this._json, this._entryRows);

  final Map<String, List<StoredRow>> _shelves;
  final Map<Collection, _RecordAt> _json;
  final Iterable<StoredRow>? _entryRows;
  final aside = Quarantine();
  final namesOf = <String, Set<String>>{};
  final _collected = <String>{};

  /// Each category's id and name, as kept.
  List<(String, String)> categoryNames() => [
    for (final (i, row)
        in (_shelves[Collection.category.name] ?? const []).indexed)
      if (_json[Collection.category]!(i, row) case {
        'id': final String id,
        'name': final String name,
      })
        (id, name),
  ];

  String? _collect(String name) {
    _collected.add(name);
    return null;
  }

  /// The records of [collection] read [from] their JSON, in row order,
  /// each row's place added to [seqs] beside it.
  List<T> read<T>(
    Collection collection,
    T Function(Map<String, Object?>) from, {
    List<int>? seqs,
  }) {
    final read = <T>[];
    final entryRows = _entryRows;
    final rows = collection == Collection.entry && entryRows != null
        ? entryRows
        : _shelves[collection.name] ?? const <StoredRow>[];
    final recordAt = _json[collection]!;
    for (final (i, row) in rows.indexed) {
      final record = recordAt(i, row);
      if (record == null) continue;
      final T value;
      try {
        value = from(record);
      } on Object catch (error) {
        // Not logged per row: the row is set aside and told on opening.
        aside.record(row.shelf, row.id, QuarantineReason.invalid, error: error);
        continue;
      }
      // The shape rules a backup is restored by ([checkRecord]): a record
      // no version of the app would write is set aside, never worked with.
      if (shapeProblem(shapeIssues(value!)) case final problem?) {
        aside.record(
          row.shelf,
          row.id,
          QuarantineReason.invalid,
          detail: problem,
        );
        continue;
      }
      read.add(value);
      seqs?.add(row.seq);
      namesToIds(row.shelf, record, _collect);
      if (_collected.isNotEmpty) {
        namesOf['${row.shelf}/${row.id}'] = {..._collected};
        _collected.clear();
      }
    }
    return read;
  }

  /// [categories] but those each other's parents: no form writes
  /// them, and no total could say what they sit under; set aside like any
  /// record of a shape the app never writes.
  List<Category> withoutLoops(List<Category> categories) {
    final looped = categoriesOnLoops(categories);
    if (looped.isEmpty) return categories;
    for (final c in looped) {
      aside.record(
        Collection.category.name,
        c.id,
        QuarantineReason.invalid,
        detail: parentLoopProblem,
      );
      namesOf.remove('${Collection.category.name}/${c.id}');
    }
    return [
      for (final c in categories)
        if (!looped.contains(c)) c,
    ];
  }

  /// A trade the [holdings] could not work in, whatever it threw, set
  /// aside like any record that cannot be read, and taken out of
  /// [entries] and its [places]; the holdings already leave it out.
  void dropFaulty(
    ReadHoldings? holdings,
    List<Entry> entries,
    List<int> places,
  ) {
    if (holdings == null || holdings.faulty.isEmpty) return;
    holdings.faulty.forEach((id, error) {
      aside.record(
        Collection.entry.name,
        id,
        QuarantineReason.invalid,
        error: error,
      );
      namesOf.remove('${Collection.entry.name}/$id');
    });
    final kept = [
      for (final (i, e) in entries.indexed)
        if (!holdings.faulty.containsKey(e.id)) i,
    ];
    final keptEntries = [for (final i in kept) entries[i]];
    final keptPlaces = [for (final i in kept) places[i]];
    entries
      ..clear()
      ..addAll(keptEntries);
    places
      ..clear()
      ..addAll(keptPlaces);
  }
}

/// The record of each row of [shelves] but the receipts, by shelf, by
/// the place of its row: decoded and brought up to the current version;
/// null for a row that is not a JSON object, or that a later version
/// wrote, which is set aside instead, in [unreadable] under its shelf.
/// Every collection has its reader, of no rows when it has none. The last
/// entry rows, as many as [entryTail] holds, are taken from it (their
/// rows set aside are [entryTail]'s own, told after the others').
///
/// The entries' records are decoded one at a time, as each is asked
/// for, and are let go once read: decoded all at once, the
/// JSON of 100,000 entries stayed alive until the last was read, and the
/// worker's collections copying it (one isolate group) held the screen.
/// Each entry row is to be asked for once, in order.
Map<Collection, _RecordAt> _records(
  Map<String, List<StoredRow>> shelves,
  Map<Collection, Quarantine> unreadable,
  DecodedRecords? entryTail,
  Iterable<StoredRow>? entryRows,
) {
  final records = <Collection, _RecordAt>{};
  for (final collection in Collection.values) {
    if (collection == Collection.receipt) continue;
    final rows = shelves[collection.name] ?? const <StoredRow>[];
    final aside = unreadable[collection]!;
    if (collection == Collection.entry) {
      final tail = entryTail?.records;
      if (tail == null) {
        records[collection] = (_, row) => _recordOf(row, aside);
        continue;
      }
      assert(entryRows == null || entryRows is List, 'counted, not read');
      final head = (entryRows ?? rows).length - tail.length;
      records[collection] = (i, row) {
        if (i < head) return _recordOf(row, aside);
        // Let go once read: the entry made of it is what stays.
        final record = tail[i - head];
        tail[i - head] = null;
        return record;
      };
    } else {
      final decoded = _shelfRecords(rows, aside);
      records[collection] = (i, _) => decoded[i];
    }
  }
  return records;
}

/// The record of the row at a place of one shelf ([_records]).
typedef _RecordAt = Map<String, Object?>? Function(int i, StoredRow row);

/// The record of [row] alone, as [_shelfRecords] decodes each.
Map<String, Object?>? _recordOf(StoredRow row, Quarantine aside) =>
    _record(row, decodeBodies([row.body]), 0, aside);

/// [rows], all of one shelf, decoded and brought up to this version as
/// the book opens them ([decodeBook]), with the rows set aside: done on a
/// worker of its own for the last half of a large book's entries.
DecodedRecords decodeRows(List<StoredRow> rows) {
  final aside = Quarantine();
  return (records: _shelfRecords(rows, aside), aside: aside.rows);
}

/// What [decodeRows] made: each row's record, null for one set aside,
/// and those set aside, in order.
typedef DecodedRecords = ({
  List<Map<String, Object?>?> records,
  List<QuarantinedRow> aside,
});

List<Map<String, Object?>?> _shelfRecords(
  List<StoredRow> rows,
  Quarantine aside,
) {
  final decoded = decodeBodies([for (final row in rows) row.body]);
  return [for (final (i, row) in rows.indexed) _record(row, decoded, i, aside)];
}

Map<String, Object?>? _record(
  StoredRow row,
  DecodedRows decoded,
  int i,
  Quarantine aside,
) {
  final record = decoded.values[i];
  if (record is! Map<String, Object?>) {
    aside.record(
      row.shelf,
      row.id,
      QuarantineReason.unreadable,
      detail: switch (decoded.failures[i]) {
        null => 'not a JSON object',
        numberTooLarge => numberTooLarge,
        _ => 'not JSON',
      },
    );
    return null;
  }
  switch (versionOf(record)) {
    case null:
      aside.record(
        row.shelf,
        row.id,
        QuarantineReason.invalid,
        detail: '_v is not a version',
      );
      return null;
    case final version when version > recordVersion:
      aside.record(row.shelf, row.id, QuarantineReason.newer, version: version);
      return null;
    case _:
      return upgradeRecord(row.shelf, record);
  }
}

/// How a category on a loop of parents is told, set aside as the book
/// opens and refused in a backup.
const parentLoopProblem = 'parent loop';

/// The categories of [categories] on a loop of parents (`namesOnLoops`).
List<Category> categoriesOnLoops(List<Category> categories) {
  final looped = namesOnLoops({for (final c in categories) c.name: c.parent});
  return [
    for (final c in categories)
      if (looped.contains(c.name)) c,
  ];
}
