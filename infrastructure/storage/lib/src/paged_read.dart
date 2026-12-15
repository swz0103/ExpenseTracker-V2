import 'dart:async';
import 'dart:ffi' show Pointer;
import 'dart:io' show sleep;
import 'dart:isolate';

import 'package:sqlite3/sqlite3.dart';

import 'encrypted_database.dart' show EncryptedDatabase, StoredRow;

/// How many records a paged read ([EncryptedDatabase.readPaged]) reads
/// at a time.
const pagedReadPage = 1000;

/// How many records a paged read keeps aside as they were when they are
/// changed while it reads ([EncryptedDatabase.readPaged]), before it
/// gives the attempt up (every attempt but the last, which keeps aside
/// as many as are changed): what a large change made meanwhile (an
/// import, a restore) may cost it in memory.
const pagedReadAside = 2000;

/// The records in the order first kept from the place after [StoredRow.seq]
/// given, up to the last the read started with, at most as many as given:
/// through the primary key, never the index of `UNIQUE (shelf, id)`
/// (review 144 R144-1).
const pagedRowsQuery =
    'SELECT seq, shelf, id, body FROM rows WHERE seq > ? AND seq <= ? '
    'ORDER BY seq LIMIT ?';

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
  /// at, whatever is written meanwhile (records changed or dropped since
  /// are read as they were: [PagedStart]). To be gone through once.
  Iterable<List<StoredRow>> get pages => _read();
}

/// Thrown by a page read when the attempt is given up: more records were
/// changed meanwhile than it keeps aside, or the store was closed.
final class _GivenUp implements Exception {
  const _GivenUp();
}

/// What one paged read on its worker came to: [value] what the work
/// answered, or [changed] when it was given up (too much changed under
/// it, or the store closed) and it is to be made again, or not at all.
typedef PagedAttempt<T> = ({bool changed, T? value});

/// A paged read as it starts on the caller's isolate
/// ([EncryptedDatabase.readPaged]): its number, the facts of the book,
/// and the last place in the order kept ([top]) any of its records hold.
///
/// It is registered (`paged_read`) in the same turn as the facts are
/// read, with nothing else using the connection: from then on a change
/// of a record it is to read keeps the record as it was aside
/// (`paged_before`, the triggers of [preparePagedReads]), and a record
/// put at a place it is to read is noted (`paged_since`), so its pages
/// are of the state it started at although the store is never held
/// (review 149 R149-1).
typedef PagedStart = ({int read, int revision, int? book, int layout, int top});

/// Makes the tables and triggers paged reads keep records aside with, on
/// the connection itself (`temp`: in memory, never in the file), once.
/// To be run with nothing else using the connection.
void preparePagedReads(Database db) {
  db.execute('''
    CREATE TEMP TABLE IF NOT EXISTS paged_read (
      read INTEGER PRIMARY KEY,
      top INTEGER NOT NULL,
      most INTEGER,
      kept INTEGER NOT NULL DEFAULT 0,
      lost INTEGER NOT NULL DEFAULT 0,
      stopped INTEGER NOT NULL DEFAULT 0
    )''');
  db.execute('''
    CREATE TEMP TABLE IF NOT EXISTS paged_before (
      read INTEGER NOT NULL,
      seq INTEGER NOT NULL,
      shelf TEXT NOT NULL,
      id TEXT NOT NULL,
      body TEXT NOT NULL,
      PRIMARY KEY (read, seq)
    ) WITHOUT ROWID''');
  db.execute('''
    CREATE TEMP TABLE IF NOT EXISTS paged_since (
      read INTEGER NOT NULL,
      seq INTEGER NOT NULL,
      PRIMARY KEY (read, seq)
    ) WITHOUT ROWID''');
  // A record a read is to read, as it was when the read started: kept
  // aside the first time it is changed or dropped; one put at a place
  // the read is to read (an undo, D119) is noted, never read. Past the
  // most a read keeps aside, nothing more is kept and the read is lost.
  for (final (name, timing, row) in [
    ('paged_update', 'BEFORE UPDATE', 'old'),
    ('paged_delete', 'BEFORE DELETE', 'old'),
    ('paged_insert', 'AFTER INSERT', 'new'),
  ]) {
    final fresh =
        '$row.seq <= p.top AND NOT EXISTS (SELECT 1 FROM paged_since s '
        'WHERE s.read = p.read AND s.seq = $row.seq)'
        '${row == 'old' ? ' AND NOT EXISTS (SELECT 1 FROM paged_before b '
                  'WHERE b.read = p.read AND b.seq = old.seq)' : ''}';
    final keep = row == 'old'
        ? 'INSERT OR IGNORE INTO paged_before '
              'SELECT p.read, old.seq, old.shelf, old.id, old.body '
              'FROM paged_read p WHERE p.lost = 0 AND $fresh;'
        : 'INSERT OR IGNORE INTO paged_since '
              'SELECT p.read, new.seq FROM paged_read p '
              'WHERE p.lost = 0 AND $fresh;';
    db.execute('''
      CREATE TEMP TRIGGER IF NOT EXISTS $name $timing ON main.rows
      WHEN EXISTS (SELECT 1 FROM paged_read)
      BEGIN
        UPDATE paged_read SET lost = 1 WHERE read IN (SELECT p.read
          FROM paged_read p WHERE p.most IS NOT NULL AND p.kept >= p.most
          AND $fresh);
        UPDATE paged_read SET kept = kept + 1 WHERE read IN (SELECT p.read
          FROM paged_read p WHERE p.lost = 0 AND $fresh);
        $keep
      END''');
  }
}

/// Starts paged read number [read] on the caller's isolate: registers it
/// and reads the facts of the book, in one turn, with nothing else using
/// the connection ([PagedStart]). [most]: how many records it keeps
/// aside at most ([pagedReadAside]); null, as many as are changed.
PagedStart startPagedRead(Database db, int read, {required int? most}) {
  int? kept(String key) {
    final found = db.select('SELECT value FROM meta WHERE key = ?', [key]);
    return found.isEmpty ? null : found.single['value'] as int;
  }

  final top =
      db.select('SELECT max(seq) AS top FROM rows').single['top'] as int? ?? 0;
  db.execute('INSERT INTO paged_read (read, top, most) VALUES (?, ?, ?)', [
    read,
    top,
    most,
  ]);
  return (
    read: read,
    revision: kept('revision') ?? 0,
    book: kept(EncryptedDatabase.bookVersionKey),
    layout: db.userVersion,
    top: top,
  );
}

/// Forgets the paged reads [reads], and what they kept aside. To be run
/// with nothing else using the connection.
void endPagedReads(Database db, Iterable<int> reads) {
  for (final read in reads) {
    db.execute('DELETE FROM paged_read WHERE read = ?', [read]);
    db.execute('DELETE FROM paged_before WHERE read = ?', [read]);
    db.execute('DELETE FROM paged_since WHERE read = ?', [read]);
  }
}

/// Tells every paged read to stop at its next page (the store closes).
/// To be run with nothing else using the connection.
void stopPagedReads(Database db) =>
    db.execute('UPDATE paged_read SET stopped = 1');

/// How long a page read again because a write came in the middle of it
/// waits before it reads again, at most, in ms; and how many times it
/// reads a page again before it gives the book up as changing without
/// end (about half a minute).
const _raceWaitMost = 32;
const _racesMost = 1000;

/// Reads the book a page at a time on a worker isolate, through the
/// connection at [address] (`EncryptedDatabase.readPaged`), as paged
/// read [start] found it, and runs [then] there with it
/// ([PagedSnapshot]).
///
/// [read] is told once the last page is read, so the store may close
/// while [then] goes on with the rest (photos). The store is never held:
/// a page is three reads (the records, those kept aside, those put
/// since), and a write made in the middle of them (`total_changes()`,
/// every write of this one connection, the file being held EXCLUSIVE)
/// has the page read again. What is written between pages is kept aside
/// ([PagedStart]). The attempt ends as [PagedAttempt.changed] when more
/// was changed than it keeps aside, or the store was closed.
Future<PagedAttempt<T>> pagedApart<T>(
  int address,
  SendPort read, {
  required PagedStart start,
  required int page,
  required Future<T> Function(PagedSnapshot snapshot) then,
}) => Isolate.run(() async {
  // A view of the connection the store opened: not closed here.
  final db = sqlite3.fromPointer(Pointer.fromAddress(address), borrowed: true);
  final reader = _PagedReader(db, start: start, page: page, read: read);
  try {
    final snapshot = reader.snapshot();
    return (changed: false, value: await then(snapshot));
  } on _GivenUp {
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
    required this.start,
    required this.page,
    required this.read,
  });

  final Database _db;
  final PagedStart start;
  final int page;
  final SendPort read;

  int _total() =>
      _db.select('SELECT total_changes()').single.values.single as int;

  /// Runs [reading] until no write comes in the middle of it, then checks
  /// the read was neither lost nor stopped meanwhile.
  R _quietly<R>(R Function() reading) {
    for (var races = 0; ; races++) {
      final before = _total();
      final R found;
      try {
        found = reading();
      } on SqliteException {
        // A rollback beside it aborts the read: read again.
        if (_total() == before) rethrow;
        _wait(races);
        continue;
      }
      final state = _db.select(
        'SELECT lost, stopped FROM paged_read WHERE read = ?',
        [start.read],
      );
      if (_total() != before) {
        _wait(races);
        continue;
      }
      if (state.isEmpty ||
          state.single['lost'] != 0 ||
          state.single['stopped'] != 0) {
        throw const _GivenUp();
      }
      return found;
    }
  }

  void _wait(int races) {
    if (races >= _racesMost) {
      throw StateError('The book kept changing while it was read.');
    }
    sleep(Duration(milliseconds: races < 5 ? 1 << races : _raceWaitMost));
  }

  /// The facts of the book as the read started; the count of records
  /// those it reads, kept aside or not.
  PagedSnapshot snapshot() {
    final count = _quietly(
      () => _db.select(_countQuery, [start.top, start.read]).single['n'] as int,
    );
    return PagedSnapshot._(
      start.revision,
      start.book,
      start.layout,
      count,
      _pages,
    );
  }

  /// How many records the read started with: those there now (counted
  /// through the smaller index, as quickly as a count of the file goes),
  /// less those put past its last place (?1) or at a place it reads
  /// since, less those kept aside that are there, and those kept aside.
  static const _countQuery =
      'SELECT (SELECT count(*) FROM rows) '
      '- (SELECT count(*) FROM rows WHERE seq > ?1) '
      '- (SELECT count(*) FROM paged_since s WHERE s.read = ?2 '
      'AND EXISTS (SELECT 1 FROM rows r WHERE r.seq = s.seq)) '
      '- (SELECT count(*) FROM paged_before b WHERE b.read = ?2 '
      'AND EXISTS (SELECT 1 FROM rows r WHERE r.seq = b.seq) '
      'AND NOT EXISTS (SELECT 1 FROM paged_since s '
      'WHERE s.read = ?2 AND s.seq = b.seq)) '
      '+ (SELECT count(*) FROM paged_before WHERE read = ?2) AS n';

  Iterable<List<StoredRow>> _pages() sync* {
    var after = 0;
    while (true) {
      final (rows, to, last) = _quietly(() => _page(after));
      if (rows.isNotEmpty) yield rows;
      if (last) break;
      after = to;
    }
    end();
  }

  /// The records after [after] as the read started, up to a page of the
  /// file's: those there now, less those changed or put since, with those
  /// kept aside in their places. The place it reached, and whether it is
  /// the last page.
  (List<StoredRow>, int, bool) _page(int after) {
    final there = _db.select(pagedRowsQuery, [after, start.top, page]);
    final last = there.length < page;
    final to = last ? start.top : there.last['seq'] as int;
    final aside = {
      for (final r in _db.select(
        'SELECT seq, shelf, id, body FROM paged_before '
        'WHERE read = ? AND seq > ? AND seq <= ?',
        [start.read, after, to],
      ))
        r['seq'] as int: _stored(r),
    };
    final since = {
      for (final r in _db.select(
        'SELECT seq FROM paged_since WHERE read = ? AND seq > ? AND seq <= ?',
        [start.read, after, to],
      ))
        r['seq'] as int,
    };
    final rows = [
      for (final r in there)
        if (!aside.containsKey(r['seq']) && !since.contains(r['seq']))
          _stored(r),
      ...aside.values,
    ];
    if (aside.isNotEmpty) rows.sort((a, b) => a.seq.compareTo(b.seq));
    return (rows, to, last);
  }

  static StoredRow _stored(Row r) => StoredRow(
    r['seq'] as int,
    r['shelf'] as String,
    r['id'] as String,
    r['body'] as String,
  );

  /// Whether [read] was told.
  bool _told = false;

  /// Says the store may be let go (once): the work after the last page
  /// (photos) needs the store no more.
  void end() {
    if (_told) return;
    _told = true;
    read.send(null);
  }
}
