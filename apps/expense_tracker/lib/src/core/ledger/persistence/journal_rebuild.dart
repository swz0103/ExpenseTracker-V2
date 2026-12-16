import 'dart:isolate';

import 'package:kernel/kernel.dart';
import 'package:storage/storage.dart';

import '../journal/book_mapping.dart';
import '../journal/old_shapes.dart';
import '../journal/replay.dart';
import '../models/models.dart';
import '../../diagnostics/error_log.dart';
import 'book_opening.dart';
import 'codec/row_decoding.dart' show readableRecord;
import 'market_rows.dart';
import 'quarantine.dart' show QuarantinedRow;
import 'write_batch.dart';

/// How many records are posted and written at a time when the whole book
/// is posted afresh. Each part is let go once written, so the worker
/// keeps little alive: the screen's isolate shares its collections of
/// garbage (one isolate group), and what survives each is what holds the
/// screen (D51).
const journalApartChunk = 1000;

/// What posting the whole book afresh answers (the storage package's
/// `PostedApart`): the report, and the account tree.
typedef PostedBook = ({ReplayReport result, List<LedgerAccount> accounts});

/// Where each part posted goes, as soon as it is (written into the file
/// while the rest is still posted).
typedef AddPart = void Function(FreshPostingStore part);

/// The work of opening the book on a worker isolate beside the records
/// (`EncryptedDatabase.workApart`), decision D51: every row decoded once
/// ([decodeBook]); what has expired dropped ([DecodedBook.expired],
/// [expiry]); the holdings replayed as of [today]. When the journal is
/// kept by [rules] and is not the records' own, nor behind them by
/// changes noted as they were kept ([catchesUp]), the book is sent to
/// [books] for the screens and posted afresh from the same entries
/// ([postBook]), the mark of the records' revision kept last; otherwise
/// it is answered.
///
/// The entries are read a page at a time (WP4-L10, PRF-04): each row's
/// body let go once decoded, so the bodies of a large book are never all
/// alive at once, beside what is decoded from them; the shelves of few
/// records are read whole.
///
/// With [split], when the phone has a core beside this worker's, a book
/// of [splitFrom] entries or more has the last half of its entries
/// decoded by [decodeApart] (on a second worker, reading its own pages
/// through the same connection) while this one decodes the first. That
/// second worker only saves time: one that cannot be started, or fails,
/// has its half decoded here after all, and a real fault in those rows
/// then throws here as it would have. Made here, at the top level, so the
/// closure carries only what it is given; [decodeApart] is a top-level
/// function for the same reason.
Future<OpenedBook> Function(ApartStore) openingWork({
  required SendPort books,
  required DateTime today,
  required TrashExpiry expiry,
  required int? rules,
  bool split = false,
  int splitFrom = splitOpeningFrom,
  DecodeApart decodeApart = decodedApart,
}) => (store) async {
  final watch = Stopwatch()..start();
  final entry = Collection.entry.name;
  final shelves = shelvesOf(store.rowsBut(entry));
  final count = split ? store.countOn(entry) : 0;
  final halves = split && count >= splitFrom
      ? await _decodedInHalves(store, decodeApart)
      : null;
  final book = decodeBook(
    shelves,
    expiry: expiry,
    today: today,
    entryTail: halves?.records,
    entryRows: halves?.rows ?? store.pagedOn(entry),
  );
  if (book.expired.isNotEmpty) {
    store.writeWith((w) {
      book.expired.forEach(w.apply);
      // What expires is in the trash, out of the journal already: noted
      // as keeping nothing it reads, so a journal kept is caught up, not
      // posted afresh, for it (review 126 LOW-4).
      if (rules != null && book.expiredCounts) w.owe('', '');
    }, counts: book.expiredCounts);
  }
  final worked = (
    us: watch.elapsedMicroseconds,
    split: halves?.apart ?? false,
    helperFault: halves?.fault,
  );
  final mark = rules == null ? null : (rules: rules, revision: store.revision);
  final kept = store.journal.mark;
  if (mark == null ||
      kept == mark ||
      // Behind by changes noted as they were kept: those alone are
      // posted once the book is open (`JournalKeeper`, PRF-08).
      (kept?.rules == rules &&
          catchesUp(
            store.journal.owed(after: kept!.revision, upTo: mark.revision),
          ))) {
    // Nothing to post here: the book goes back whole as the worker ends,
    // handed over, never copied (a copy left for the screen's isolate to
    // collect held it at the next large change).
    return (book: book, posted: null, worked: worked);
  }
  // Sent now, a copy, so the screens open while the book is posted.
  books.send((book: book, worked: worked));
  final start = holdingsOf(readMarket(book.market, history: false));
  final posted = await store.post(
    (add) async => postBook(book, add, start),
    mark: mark,
  );
  return (book: null, posted: posted, worked: worked);
};

/// How many entries a book has from which [openingWork] decodes half of
/// them on a second worker: below it, starting one costs about what it
/// saves.
const splitOpeningFrom = 20000;

/// Where the last half of a split opening starts: the middle of the
/// places in the order kept, from the store's first to its last ([ends],
/// `ApartStore.ends`). Each half is read by its places (`before:` /
/// `from:`), so any place splits the entries into two with none in both
/// and none left out; this one only shares the work between the two
/// workers, about evenly while the entries fill the places between the
/// few other records. Found by the last half's entries counted back from
/// the end, it walked half the book's rows before either worker started
/// (review 152 R152-1: 50,010 rows, 38 ms at 100,000 entries); the
/// middle is two rows read.
int splitPlace(({int first, int last}) ends) =>
    ends.first + (ends.last - ends.first + 1) ~/ 2;

/// Entry rows decoded ([decodeRows]), a page at a time, each row kept
/// without its body once decoded: the rows in the order kept, and their
/// records.
typedef _DecodedPages = ({List<StoredRow> rows, DecodedRecords decoded});

/// Decodes the entries of [store] from [from], its place in the order
/// kept, to the end, on a worker beside the one that asks, a page at a
/// time, each row kept without its body once decoded: what [openingWork]
/// hands the last half of a large book's entries to.
typedef DecodeApart =
    Future<({List<StoredRow> rows, DecodedRecords decoded})> Function(
      ApartStore store,
      int from,
    );

/// The entries of a store from a place decoded ([_decodePages]) on a
/// worker of their own reading through the same connection
/// ([ApartStore.beside]), handed back whole.
const DecodeApart decodedApart = _decodedApart;

/// [decodedApart]: at the top level, so the closure carries [from] alone.
Future<_DecodedPages> _decodedApart(ApartStore store, int from) =>
    store.beside(_tailFrom(from));

Future<_DecodedPages> Function(ApartStore) _tailFrom(int from) =>
    (store) async =>
        _decodePages(store.pagedOn(Collection.entry.name, from: from));

/// [rows] decoded a page of [page] at a time ([decodeRows]), each row
/// kept without its body once its page is decoded.
_DecodedPages _decodePages(Iterable<StoredRow> rows, {int page = keptPage}) {
  final kept = <StoredRow>[];
  final records = <Map<String, Object?>?>[];
  final aside = <QuarantinedRow>[];
  var part = <StoredRow>[];
  void decode() {
    final decoded = decodeRows(part);
    records.addAll(decoded.records);
    aside.addAll(decoded.aside);
    for (final r in part) {
      kept.add(StoredRow(r.seq, r.shelf, r.id, ''));
    }
    part = [];
  }

  for (final row in rows) {
    part.add(row);
    if (part.length == page) decode();
  }
  if (part.isNotEmpty) decode();
  return (rows: kept, decoded: (records: records, aside: aside));
}

/// The entries of [store] decoded in two halves at once: the first
/// here, the last by [decodeApart], each read a page at a time.
/// Should that one not start, or fail, its half is decoded here after
/// the first, and what it threw is told with the book (`helperFault`);
/// one still running when the first half throws is let go of, its
/// outcome never left unhandled. The rows (without their bodies) and
/// records of both, in row order, whether the last half was decoded
/// apart, and what it threw.
Future<
  ({List<StoredRow> rows, DecodedRecords records, bool apart, String? fault})
>
_decodedInHalves(ApartStore store, DecodeApart decodeApart) async {
  final entry = Collection.entry.name;
  // Where the last half starts: the first half is every entry before it.
  final from = splitPlace(store.ends()!);
  // Started first, so both halves are decoded at once; a start that
  // throws at once is a failure like any other.
  final tail = Future.sync(() => decodeApart(store, from))..ignore();
  final head = _decodePages(store.pagedOn(entry, before: from));
  String? fault;
  // Told as text: what was thrown need not be sendable to the screen's
  // isolate, which records it (`SqlLedgerDataSource`).
  // Exception to error words: recorded in the ErrorLog, never shown.
  void report(Object error) => fault = ErrorLog.describe(error);
  _DecodedPages rest;
  try {
    rest = await tail;
  } on Object catch (error) {
    // Only the time saved is lost: told with the book and recorded on
    // the screen's isolate, the half decoded here; a fault in its rows
    // themselves throws now as it would have.
    report(error);
    rest = _decodePages(store.pagedOn(entry, from: from));
  }
  return (
    rows: [...head.rows, ...rest.rows],
    records: (
      records: [...head.decoded.records, ...rest.decoded.records],
      aside: [...head.decoded.aside, ...rest.decoded.aside],
    ),
    apart: fault == null,
    fault: fault,
  );
}

/// How reading the book on its worker went: how long it took, in
/// microseconds, from the first row read until it was ready to hand
/// over; whether the last half of its entries was decoded on a second
/// worker meanwhile ([openingWork]); and what that worker threw when it
/// could not be started or failed, its half then decoded on this one.
typedef OpeningWorked = ({int us, bool split, String? helperFault});

/// What opening the book on its worker answers: the book itself when
/// nothing was posted (else it was sent as soon as it was read, as a
/// [ReadBook]), what posting afresh found, and how reading the book went
/// there.
typedef OpenedBook = ({
  DecodedBook? book,
  ReplayReport? posted,
  OpeningWorked worked,
});

/// The book read on its worker, and how reading it went there.
typedef ReadBook = ({DecodedBook book, OpeningWorked worked});

/// The work of posting the whole book afresh, to run on a worker isolate
/// beside the records (`EncryptedDatabase.postApart`): it reads the
/// accounts, categories and entries from the rows as the book opens them
/// ([decodeBook]), leaves out those set aside as it opened ([aside],
/// `shelf/id`), and posts them with [start], the stocks held from the
/// start ([postBook]). The entries are read a page at a time and each
/// decoded as it comes, its row let go (`ApartStore.kept`): read whole
/// first, the bodies and JSON of a large book stayed alive while the
/// rest was read, and the collections copying them held the screen.
/// Made here, at the top level, so the closure carries only what it is
/// given.
Future<PostedBook> Function(ReadKept, AddPart) postingWork({
  required Set<String> aside,
  required List<Holding> start,
}) => (rows, add) async {
  Iterable<StoredRow> kept(List<String> shelves, {bool few = false}) =>
      rows(shelves, few: few)
          .where((r) => !aside.contains('${r.shelf}/${r.id}'))
          .map((r) => StoredRow(r.seq, r.shelf, r.id, r.body));
  return postBook(
    decodeBook(
      shelvesOf(
        kept([Collection.account.name, Collection.category.name], few: true),
      ),
      // Gone through once, as they are decoded.
      entryRows: kept([Collection.entry.name]),
    ),
    add,
    start,
  );
};

/// Posts the entries of [book] with [start], the stocks held from the
/// start, into parts handed to [add] as each is done: those in no stream
/// [journalApartChunk] at a time, as they come; those in a stream, whose
/// postings read the ones before, after them, in book order. The report
/// and the account tree.
PostedBook postBook(DecodedBook book, AddPart add, List<Holding> start) {
  final byId = {for (final e in book.entries) e.id: e};
  final refunds = <String, List<Entry>>{};
  for (final e in book.entries) {
    if (e.refundOf case final of?) (refunds[of] ??= []).add(e);
  }
  final mapping = BookMapping(
    accounts: book.accounts,
    categories: book.categories,
    start: start,
    entryById: (id) => byId[id],
    refundsOf: (id) => refunds[id] ?? const [],
  );
  final tree = AccountTree(mapping.tree);
  final report = ReplayReport();
  final entries = book.entries;
  final places = book.entryPlaces;
  final streamed = <(LedgerIntent, Entry, Set<OldShape>)>[];
  for (var at = 0; at < entries.length; at += journalApartChunk) {
    final part = FreshPostingStore();
    final journal = Journal(
      registry: registryFor(() => mapping),
      accounts: tree,
      store: part,
      source: (_) => null,
    );
    final alone = <LedgerIntent>[];
    final records = <IntentId, (Entry, Set<OldShape>)>{};
    for (var i = at; i < _min(at + journalApartChunk, entries.length); i++) {
      final entry = entries[i];
      final mapped = mapping.map(entry, places[i]);
      mapped.accounts.forEach(tree.put);
      if (journal.streamsOf(mapped.intent).isEmpty) {
        alone.add(mapped.intent);
        records[mapped.intent.id] = (entry, mapped.shapes);
      } else {
        streamed.add((mapped.intent, entry, mapped.shapes));
      }
    }
    postIntents(journal, alone, report, records, mapping: mapping);
    add(part);
  }
  streamed.sort((a, b) {
    final byPlace = comparePositions(a.$1.position, b.$1.position);
    return byPlace != 0 ? byPlace : a.$1.id.value.compareTo(b.$1.id.value);
  });
  final main = FreshPostingStore();
  final journal = Journal(
    registry: registryFor(() => mapping),
    accounts: tree,
    store: main,
    source: (_) => null,
  );
  postIntents(journal, mapping.openings, report, const {});
  for (var at = 0; at < streamed.length; at += journalApartChunk) {
    final chunk = streamed.sublist(
      at,
      _min(at + journalApartChunk, streamed.length),
    );
    postIntents(
      journal,
      [for (final (intent, _, _) in chunk) intent],
      report,
      {for (final (intent, entry, shapes) in chunk) intent.id: (entry, shapes)},
      mapping: mapping,
    );
  }
  add(main);
  return (result: report, accounts: tree.all.toList());
}

int _min(int a, int b) => a < b ? a : b;

/// The most records a journal behind its records is brought up to date
/// with as the book opens (PRF-08): more, and it is posted afresh on the
/// worker, as before.
const catchUpMost = 2000;

/// A record a change kept, as the journal is owed it
/// (`SqlPostingStore.owed`).
typedef Owed = ({String shelf, String id});

/// Notes in [w], the change's own transaction, what [batch] keeps that
/// the journal of postings must follow (PRF-08): its entries put in
/// place or taken away, and the purchase each of them refunds, as it
/// was kept before ([kept]) and as it is now, whose other refunds are
/// posted again with it. A change of the accounts or categories is noted
/// as the whole book (`book`): the journal is posted afresh should it be
/// left behind by one. Noted always, with nothing else when nothing else
/// counts: the change is then known to keep nothing the journal reads.
void oweJournal(
  RowWriter w,
  WriteBatch batch,
  StoredRow? Function(String shelf, String id) kept,
) {
  w.owe('', '');
  final entry = Collection.entry.name;
  final book =
      batch.accounts.isNotEmpty ||
      batch.categories.isNotEmpty ||
      batch.dropped.any(
        (d) => d.$1 == Collection.account || d.$1 == Collection.category,
      );
  if (book) w.owe('book', '');
  final ids = {
    for (final e in batch.entries) e.id,
    for (final (collection, key) in batch.dropped)
      if (collection == Collection.entry) key,
  };
  for (final id in ids) {
    w.owe(entry, id);
    final was = switch (kept(entry, id)) {
      final row? => readableRecord(row.body)?['refundOf'],
      null => null,
    };
    if (was is String) w.owe(entry, was);
  }
  for (final e in batch.entries) {
    if (e.refundOf case final of?) w.owe(entry, of);
  }
}

/// Whether a journal owed [owed] since its mark is brought up to date
/// with them alone, not posted afresh: every change since was noted
/// ([oweJournal]), none of them of the accounts or categories, and they
/// are few enough.
bool catchesUp(List<Owed>? owed) =>
    owed != null &&
    owed.length <= catchUpMost &&
    owed.every((o) => o.shelf == '' || o.shelf == Collection.entry.name);

/// The change that brings a journal up to date with [owed]
/// ([catchesUp]): each entry still kept ([entryOf]) posted again, each
/// one gone taken away.
WriteBatch owedBatch(List<Owed> owed, Entry? Function(String id) entryOf) {
  final entries = <Entry>[];
  final dropped = <(Collection, String)>[];
  for (final o in owed) {
    if (o.shelf != Collection.entry.name) continue;
    switch (entryOf(o.id)) {
      case final e?:
        entries.add(e);
      case null:
        dropped.add((Collection.entry, o.id));
    }
  }
  return WriteBatch(entries: entries, dropped: dropped);
}
