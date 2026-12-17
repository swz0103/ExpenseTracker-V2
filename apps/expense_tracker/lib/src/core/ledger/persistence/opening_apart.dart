import 'dart:async' show FutureOr;
import 'dart:io' show Platform;
import 'dart:isolate';

import 'package:storage/storage.dart';

import '../journal/replay.dart' show ReplayReport;
import 'book_opening.dart';
import 'journal_rebuild.dart';

/// A book read and decoded on a worker ([openBookApart]): the book, how
/// long the worker took to read it, and what posting it found (null when
/// nothing was posted).
typedef BookReadApart = ({
  DecodedBook book,
  OpeningWorked worked,
  Future<ReplayReport?>? posting,
});

/// Reads and decodes the book in [store] on a worker isolate, which drops
/// what has expired ([DecodedBook.expired]) and hands the book here as
/// soon as it is read; when the journal is kept, it then posts the whole
/// book afresh there unless the journal is the records' own (decision
/// D51: the book decoded once, for the screens and the journal).
///
/// The worker is taken in the turn [whenQuiet] finds the store free;
/// [rules] are the posting rules to post the book by, asked then (null:
/// nothing posted). [keepsJournal]: whether the journal is kept beside
/// the records. `SqlLedgerDataSource.load` reads a large book so
/// (ARC-03, ADR-0015).
Future<BookReadApart> openBookApart(
  EncryptedDatabase store, {
  required Future<void> Function(FutureOr<void> Function() then) whenQuiet,
  required DateTime today,
  required TrashExpiry expiry,
  required int? Function() rules,
  required bool keepsJournal,
}) async {
  final books = ReceivePort();
  try {
    // Taken in the turn the store is found free; the work itself runs on.
    late final Future<OpenedBook> work;
    await whenQuiet(() {
      work = store.workApart(
        openingWork(
          books: books.sendPort,
          today: today,
          expiry: expiry,
          rules: rules(),
          // A second worker only where there is a core beside the
          // worker's: the screen's isolate only waits for the book
          // meanwhile.
          split: Platform.numberOfProcessors > 1,
        ),
      );
    });
    // The book comes back whole when nothing is posted; else it is sent
    // as soon as it is read, and posted on. A fault before either is the
    // opening's.
    final first = await Future.any<Object?>([books.first, work]);
    return switch (first) {
      (book: final DecodedBook book, :final OpeningWorked worked) => (
        book: book,
        worked: worked,
        // Its fault (a full phone, PRF-06) is the journal's, taken up
        // once the store is free: never left unheard meanwhile.
        posting: work.then((opened) => opened.posted)..ignore(),
      ),
      (book: final DecodedBook book, posted: _, :final OpeningWorked worked) =>
        (
          book: book,
          worked: worked,
          posting: keepsJournal ? Future<ReplayReport?>.value() : null,
        ),
      _ => throw StateError('the book was not read'),
    };
  } finally {
    books.close();
  }
}
