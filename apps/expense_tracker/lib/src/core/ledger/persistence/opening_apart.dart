import 'dart:async' show FutureOr;
import 'dart:io' show Platform;

import 'package:storage/storage.dart';

import '../../diagnostics/error_log.dart';
import 'book_opening.dart';
import 'quarantine.dart' show QuarantinedRow;
import 'renamed_starters.dart' show RenamedStarter, standingIn;
import 'write_batch.dart';

/// Reads and decodes the book in [store] on a worker isolate
/// ([openingWork]), which drops what has expired
/// ([DecodedBook.expired]) and hands the book back whole as it ends.
///
/// The worker is taken in the turn [whenQuiet] finds the store free.
/// `SqlLedgerDataSource.load` reads a large book so.
Future<ReadBook> openBookApart(
  EncryptedDatabase store, {
  required Future<void> Function(FutureOr<void> Function() then) whenQuiet,
  required DateTime today,
  required TrashExpiry expiry,
  List<RenamedStarter> renamed = const [],
}) async {
  // Taken in the turn the store is found free; the work itself runs on.
  late final Future<ReadBook> work;
  await whenQuiet(() {
    work = store.workApart(
      openingWork(
        today: today,
        expiry: expiry,
        renamed: renamed,
        // A second worker only where there is a core beside the worker's:
        // the screen's isolate only waits for the book meanwhile.
        split: Platform.numberOfProcessors > 1,
      ),
    );
  });
  return work;
}

/// The work of opening the book on a worker isolate beside the records
/// (`EncryptedDatabase.workApart`): every row decoded once
/// ([decodeBook]); what has expired dropped ([DecodedBook.expired],
/// [expiry]); the holdings replayed as of [today]; the categories found
/// [renamed] standing for their names ([standingIn]). The book goes back
/// whole as the worker ends, handed over, never copied (a copy left for
/// the screen's isolate to collect held it at the next large change).
///
/// The entries are read a page at a time: each row's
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
Future<ReadBook> Function(ApartStore) openingWork({
  required DateTime today,
  required TrashExpiry expiry,
  List<RenamedStarter> renamed = const [],
  bool split = false,
  int splitFrom = splitOpeningFrom,
  DecodeApart decodeApart = decodedApart,
}) => (store) async {
  final watch = Stopwatch()..start();
  final entry = Collection.entry.name;
  final shelves = standingIn(shelvesOf(store.rowsBut(entry)), renamed);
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
    store.writeWith(
      (w) => book.expired.forEach(w.apply),
      counts: book.expiredCounts,
    );
  }
  return (
    book: book,
    worked: (
      us: watch.elapsedMicroseconds,
      split: halves?.apart ?? false,
      helperFault: halves?.fault,
    ),
  );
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
/// (010 rows, 38 ms at 100,000 entries); the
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

/// The book read on its worker, and how reading it went there.
typedef ReadBook = ({DecodedBook book, OpeningWorked worked});
