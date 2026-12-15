import 'dart:async';
import 'dart:ffi' show Pointer;
import 'dart:isolate';

import 'package:sqlite3/sqlite3.dart';

import 'encrypted_database.dart' show EncryptedDatabase, StoredRow;

/// How many records a paged read ([EncryptedDatabase.readPaged]) reads
/// at a time.
const pagedReadPage = 1000;

/// The records in the order first kept from the place after [StoredRow.seq]
/// given, at most as many as given: through the primary key, never the
/// index of `UNIQUE (shelf, id)` (review 144 R144-1).
const pagedRowsQuery =
    'SELECT seq, shelf, id, body FROM rows WHERE seq > ? ORDER BY seq LIMIT ?';

/// The book as a paged read finds it as it starts
/// ([EncryptedDatabase.readPaged]): the revision, the book's version,
/// the layout and how many records there are, all of one state of the
/// book, and the records themselves a page at a time ([pages]).
final class PagedSnapshot {
  PagedSnapshot._(
    this.revision,
    this.book,
    this.layout,
    this.count,
    this._read,
  );

  /// The store's revision ([EncryptedDatabase.revision]).
  final int revision;

  /// What is kept under [EncryptedDatabase.bookVersionKey]; null when
  /// nothing is.
  final int? book;

  /// The file's layout version ([EncryptedDatabase.schema] once open).
  final int layout;

  /// How many records there are: as many as [pages] holds.
  final int count;

  final Iterable<List<StoredRow>> Function() _read;

  /// The records in the order first kept, a page at a time, each read
  /// only as it is asked for: what lets each page go before the next
  /// keeps only a page alive. Every page is of the state the read started
  /// at; should the book change meanwhile, going on throws, and the read
  /// is made again (or, in the end, with the store held). To be gone
  /// through once.
  Iterable<List<StoredRow>> get pages => _read();
}

/// Thrown by a page read optimistically ([pagedApart]) when the book has
/// changed since the read started: the read is made again.
final class _Changed implements Exception {
  const _Changed();
}

/// What one paged read on its worker came to: [value] what the work
/// answered, or [changed] when the book changed under it and it is to be
/// made again.
typedef PagedAttempt<T> = ({bool changed, T? value});

/// How long an optimistic read waits for a transaction it finds open on
/// the connection to end before it takes the book as changed.
const _openTransactionWaits = 200;

/// Reads the book a page at a time on a worker isolate, through the
/// connection at [address] (`EncryptedDatabase.readPaged`), and runs
/// [then] there with it ([PagedSnapshot]).
///
/// [read] is told once the last page is read, so the store is let go
/// (and may close) while [then] goes on with the rest (photos).
/// [locked]: the store is held by the caller (nothing else writes): the
/// pages are read in one read transaction. Otherwise optimistic (review 144 R144-3): no
/// transaction is held, so a save is never kept waiting; the count of
/// changes the connection has made (`total_changes()`, every write of
/// this one connection, the file being held EXCLUSIVE, those that do not
/// count for the revision among them) is taken as the read starts and
/// asked again after each page: any change since, and the attempt ends
/// as [PagedAttempt.changed].
Future<PagedAttempt<T>> pagedApart<T>(
  int address,
  SendPort read, {
  required bool locked,
  required int page,
  required Future<T> Function(PagedSnapshot snapshot) then,
}) => Isolate.run(() async {
  // A view of the connection the store opened: not closed here.
  final db = sqlite3.fromPointer(Pointer.fromAddress(address), borrowed: true);
  final reader = _PagedReader(db, locked: locked, page: page, read: read);
  try {
    final snapshot = await reader.start();
    if (snapshot == null) return (changed: true, value: null);
    final value = await then(snapshot);
    // Work that left pages unread is checked here, as the last page is.
    if (!reader.done && !locked && reader.changed()) {
      return (changed: true, value: null);
    }
    return (changed: false, value: value);
  } on _Changed {
    return (changed: true, value: null);
  } finally {
    reader.end();
    db.close();
  }
});

/// The reading of [pagedApart], on its worker.
final class _PagedReader {
  _PagedReader(
    this._db, {
    required this.locked,
    required this.page,
    required this.read,
  });

  final Database _db;
  final bool locked;
  final int page;
  final SendPort read;

  /// The changes the connection had made as the read started.
  int _changes = 0;

  /// Whether the read transaction of a [locked] read is open.
  bool _open = false;

  /// Whether every page was read.
  bool done = false;

  int _total() =>
      _db.select('SELECT total_changes()').single.values.single as int;

  /// Whether the book may have changed since the read started.
  bool changed() => _total() != _changes;

  /// The facts of the book as the read starts, or null when it could not
  /// start on a state of its own (a transaction stayed open).
  Future<PagedSnapshot?> start() async {
    if (locked) {
      _db.execute('BEGIN');
      _open = true;
    } else {
      // A transaction open now may yet be rolled back: what it changed
      // must not be read as kept. Its changes are counted once each is
      // made, so one that began later is seen by the count.
      var waits = 0;
      while (true) {
        _changes = _total();
        if (_db.autocommit) break;
        if (++waits > _openTransactionWaits) return null;
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
    }
    int? kept(String key) {
      final found = _db.select('SELECT value FROM meta WHERE key = ?', [key]);
      return found.isEmpty ? null : found.single['value'] as int;
    }

    final snapshot = PagedSnapshot._(
      kept('revision') ?? 0,
      kept(EncryptedDatabase.bookVersionKey),
      _db.userVersion,
      _db.select('SELECT count(*) AS n FROM rows').single['n'] as int,
      _pages,
    );
    if (!locked && changed()) throw const _Changed();
    return snapshot;
  }

  Iterable<List<StoredRow>> _pages() sync* {
    var after = 0;
    while (true) {
      final List<StoredRow> rows;
      try {
        rows = [
          for (final r in _db.select(pagedRowsQuery, [after, page]))
            StoredRow(
              r['seq'] as int,
              r['shelf'] as String,
              r['id'] as String,
              r['body'] as String,
            ),
        ];
      } on SqliteException {
        // A rollback beside it aborts the read: the book changed.
        if (!locked && changed()) throw const _Changed();
        rethrow;
      }
      // Each page is checked before it is handed on: every page handed
      // on is of the state the read started at.
      if (!locked && changed()) throw const _Changed();
      if (rows.isNotEmpty) yield rows;
      if (rows.length < page) break;
      after = rows.last.seq;
    }
    done = true;
    end();
  }

  /// Whether [read] was told.
  bool _told = false;

  /// Ends the read transaction of a [locked] read, and says the store
  /// may be let go (once): the work after the last page (photos) needs
  /// the store no more, held or not.
  void end() {
    if (_open) {
      _open = false;
      if (!_db.autocommit) _db.execute('COMMIT');
    }
    if (_told) return;
    _told = true;
    read.send(null);
  }
}
