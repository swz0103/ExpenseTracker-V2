import 'dart:async';
import 'dart:ffi';
import 'dart:io' show sleep;
import 'dart:isolate';

import 'package:ffi/ffi.dart' show calloc;
import 'package:meta/meta.dart' show visibleForTesting;
import 'package:sqlite3/sqlite3.dart';

import 'encrypted_database.dart' show EncryptedDatabase, StoredRow;

/// How many records a paged read ([EncryptedDatabase.readPaged]) reads
/// at a time. 250, not 1,000 (WP12-B, review 160 R160-1): a save on the
/// screen's isolate waits for the page being read on the same
/// connection, and a page a save lands in is read again; at 250 the
/// saves' tail beside a backup's read is about half as long, the read
/// itself as quick alone and quicker beside saves, its memory the same
/// (`test/paged_read_save_bench_test.dart`; the figures in
/// apps/expense_tracker/test/perf/thresholds.md, "Saves beside a
/// backup's paged read").
const pagedReadPage = 250;

/// How many records a paged read keeps aside as they were when they are
/// changed while it reads ([EncryptedDatabase.readPaged]), before it
/// gives the attempt up (every attempt but the last, which keeps aside
/// as many as are changed): what a large change made meanwhile (an
/// import, a restore) may cost it in memory.
const pagedReadAside = 2000;

/// The places of paged reads ([PagedStart.at]) made on this isolate and
/// not yet freed (tests only: each is freed once, and only once no row
/// says where it is; review 157 R157-1).
@visibleForTesting
int get pagedPlacesHeld => _placesHeld;
int _placesHeld = 0;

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
  /// are read as they were: [PagedStart]). Gone through once: a second
  /// time throws a [StateError] (the read has moved on, and the store may
  /// be let go: review 153 R153-7).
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
/// the last place in the order kept ([top]) any of its records hold, and
/// the address of the place its worker has read up to ([at]: native
/// memory, never SQL; [reachPagedReads]).
///
/// It is registered (`paged_read`) in the same turn as the facts are
/// read, with nothing else using the connection: from then on a change
/// of a record it is to read keeps the record as it was aside
/// (`paged_before`, the triggers of [startPagedRead]), and a record
/// put at a place it is to read is noted (`paged_since`), so its pages
/// are of the state it started at although the store is never held
/// (review 149 R149-1).
typedef PagedStart = ({
  int read,
  int revision,
  int? book,
  int layout,
  int top,
  int at,
});

/// Makes the tables paged reads are registered in and keep records aside
/// in, on the connection itself (`temp`: in memory, never in the file),
/// once, as the store opens: every write looks there for where the reads
/// are ([reachPagedReads]). Tables only: the triggers that keep records
/// aside are there only while a read is ([startPagedRead]). To be run
/// with nothing else using the connection.
void preparePagedReads(Database db) {
  db.execute('''
    CREATE TEMP TABLE IF NOT EXISTS paged_read (
      read INTEGER PRIMARY KEY,
      top INTEGER NOT NULL,
      at INTEGER NOT NULL,
      reached INTEGER NOT NULL DEFAULT 0,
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
}

/// The triggers on `rows` that keep a record aside for the paged reads
/// under way ([_watchRows]).
const _triggers = ['paged_update', 'paged_delete', 'paged_insert'];

/// Makes the triggers that keep records aside for paged reads, unless
/// they are there. Made as a read starts and dropped once none is
/// registered ([endPagedReads]): SQLite builds a table's triggers into
/// every statement that changes it as the statement is prepared (about
/// 70 µs where 4.5 µs does without), whether a read is under way or not,
/// so a store with no read keeps none (review 156 R156-1). A statement
/// prepared before is prepared again as the triggers come or go (SQLite
/// expires it): never run without them while a read is registered.
void _watchRows(Database db) {
  // A record a read is still to read, as it was when the read started:
  // kept aside the first time it is changed or dropped; one put at a
  // place the read is still to read (an undo, D119) is noted, never
  // read. A place the read has gone past (`reached`, its pages read,
  // brought in by the write itself: [reachPagedReads]) is no longer its
  // concern: a change there is neither kept nor counted (review 151
  // R151-2, review 154 R154-1). Past the most a read keeps aside,
  // nothing more is kept and the read is lost.
  for (final (name, timing, row) in [
    (_triggers[0], 'BEFORE UPDATE', 'old'),
    (_triggers[1], 'BEFORE DELETE', 'old'),
    (_triggers[2], 'AFTER INSERT', 'new'),
  ]) {
    final fresh =
        '$row.seq > p.reached AND $row.seq <= p.top '
        'AND NOT EXISTS (SELECT 1 FROM paged_since s '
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

/// Drops the triggers of [_watchRows] once no paged read is registered:
/// none is reading then (a read is forgotten only once its worker is done
/// with the records), so none needs them.
void _unwatchRowsIdle(Database db) {
  if (db.select('SELECT 1 FROM paged_read LIMIT 1').isNotEmpty) return;
  for (final name in _triggers) {
    db.execute('DROP TRIGGER IF EXISTS temp.$name');
  }
}

/// Starts paged read number [read] on the caller's isolate: reads the
/// facts of the book, makes the triggers ([_watchRows]) and registers it,
/// in one turn, with nothing else using the connection ([PagedStart]).
/// [most]: how many records it keeps aside at most ([pagedReadAside]);
/// null, as many as are changed.
///
/// The place its worker has read up to is kept in native memory made
/// here ([PagedStart.at]), its address beside the read in `paged_read`:
/// freed by [endPagedReads] once the read is forgotten. All or nothing:
/// the facts are read before anything is made, and should the triggers
/// or the registration fail, the place is freed and the triggers dropped
/// again, so a read that never started holds nothing until the store
/// closes (review 156 R156-3).
PagedStart startPagedRead(Database db, int read, {required int? most}) {
  int? kept(String key) {
    final found = db.select('SELECT value FROM meta WHERE key = ?', [key]);
    return found.isEmpty ? null : found.single['value'] as int;
  }

  // Nothing writes in this turn: read first or last, the same state.
  final revision = kept('revision') ?? 0;
  final book = kept(EncryptedDatabase.bookVersionKey);
  final layout = db.userVersion;
  final top =
      db.select('SELECT max(seq) AS top FROM rows').single['top'] as int? ?? 0;
  final at = calloc<Int64>();
  _placesHeld++;
  try {
    _watchRows(db);
    db.execute(
      'INSERT INTO paged_read (read, top, at, most) VALUES (?, ?, ?, ?)',
      [read, top, at.address, most],
    );
  } catch (_) {
    calloc.free(at);
    _placesHeld--;
    try {
      _unwatchRowsIdle(db);
    } on SqliteException {
      // Kept until the next read ends: slower writes, nothing wrong.
    }
    rethrow;
  }
  return (
    read: read,
    revision: revision,
    book: book,
    layout: layout,
    top: top,
    at: at.address,
  );
}

/// Forgets the paged reads [reads], and what they kept aside, and frees
/// the place each had read up to ([PagedStart.at]): its worker is done
/// with it (it said so, or ended). The triggers go once none is left
/// ([_unwatchRowsIdle]). To be run with nothing else using the
/// connection, so no write is looking at the place as it goes.
void endPagedReads(Database db, Iterable<int> reads) {
  for (final read in reads) {
    final at = db.select('SELECT at FROM paged_read WHERE read = ?', [read]);
    db.execute('DELETE FROM paged_read WHERE read = ?', [read]);
    db.execute('DELETE FROM paged_before WHERE read = ?', [read]);
    db.execute('DELETE FROM paged_since WHERE read = ?', [read]);
    // Only once no row says where it is.
    for (final row in at) {
      calloc.free(Pointer<Int64>.fromAddress(row['at'] as int));
      _placesHeld--;
    }
  }
  _unwatchRowsIdle(db);
}

/// Tells every paged read to stop at its next page (the store closes).
/// To be run with nothing else using the connection.
void stopPagedReads(Database db) =>
    db.execute('UPDATE paged_read SET stopped = 1');

/// Tells the triggers how far each paged read has read (its pages read
/// whole, as its worker keeps in native memory: [PagedStart.at]): a
/// change there is no longer kept aside, nor counted against what it
/// keeps (review 151 R151-2). Run by a write itself, in its own
/// transaction, before it changes a record ([RowWriter]), on whichever
/// isolate writes (a work apart too: review 154 R154-1).
///
/// So nothing but a write that changes records anyway writes to note
/// where a read is: the worker only reads (review 153 R153-1, R153-4),
/// and nothing moves what the connection has changed while it reads with
/// nothing written beside it (no page read twice: R154-2). A write rolled
/// back takes this back with it, and with it what the triggers kept: the
/// next write brings the place in again. A worker only says a place once
/// its page is read whole and found of the book as committed, and reads
/// only past it from then: a write that reads the place a moment old
/// keeps more aside, never less. Only ever raised.
void reachPagedReads(Database db) {
  for (final read in db.select('SELECT read, at, reached FROM paged_read')) {
    final to = Pointer<Int64>.fromAddress(read['at'] as int).value;
    if (to <= (read['reached'] as int)) continue;
    db.execute('UPDATE paged_read SET reached = ? WHERE read = ?', [
      to,
      read['read'],
    ]);
  }
}

/// How long a page read again because a write came in the middle of it
/// waits before it reads again, at most, in ms; and how many times it
/// reads a page again before it gives the book up as changing without
/// end (about half a minute). A page waits for a transaction open beside
/// it apart from these: as long as it stays open, up to
/// [pagedOpenWaitMost].
const _raceWaitMost = 32;
const _racesMost = 1000;

/// How long a page waits, at most, for transactions open beside it
/// before the read fails: far past any the app holds (a restore, the
/// journal posted afresh), so only one never ended (a fault) is given up
/// on, the backup failing rather than waiting for ever with the file
/// held (review 153 R153-3).
const pagedOpenWaitMost = Duration(minutes: 10);

/// Where a paged read's worker is, told to [PagedHooks.steps] (tests
/// only: what lets a test write, or roll a write back, at the point it
/// names): [page], about to read a page; [rows], the records of the page
/// read, those kept aside and put since still to read (each time the
/// page is read); [state], about to look whether the read was lost or
/// stopped meanwhile.
enum PagedStep { page, rows, state }

/// What a test sets a paged read going with (`readPagedWith`): never the
/// app's, and not exported (review 153 R153-5). [steps] runs on the
/// worker as it reaches each [PagedStep]; [openWaitMost] stands for
/// [pagedOpenWaitMost].
final class PagedHooks {
  const PagedHooks({this.steps, this.openWaitMost = pagedOpenWaitMost});

  final void Function(PagedStep step)? steps;
  final Duration openWaitMost;
}

/// Reads the book a page at a time on a worker isolate, through the
/// connection at [address] (`EncryptedDatabase.readPaged`), as paged
/// read [start] found it, and runs [then] there with it
/// ([PagedSnapshot]).
///
/// [read] is told once the last page is read (`null`), so the store may
/// close while [then] goes on with the rest (photos). The place each
/// page reached goes into native memory ([PagedStart.at]), for the next
/// write to bring in ([reachPagedReads]): the worker only reads (review
/// 153 R153-1), every statement it runs checked so ([pagedSelect]).
/// The store is never held: a page is three reads (the records, those
/// kept aside, those put since), each of the book as it is committed,
/// never of a write still open beside it ([_PagedReader._quietly]).
/// What is written between pages is kept aside ([PagedStart]). The
/// attempt ends as [PagedAttempt.changed] when more was changed than it
/// keeps aside, or the store was closed. [hooks]: tests only
/// ([PagedHooks]).
Future<PagedAttempt<T>> pagedApart<T>(
  int address,
  SendPort read, {
  required PagedStart start,
  required int page,
  required Future<T> Function(PagedSnapshot snapshot) then,
  PagedHooks hooks = const PagedHooks(),
}) => Isolate.run(() async {
  // A view of the connection the store opened: not closed here.
  final db = sqlite3.fromPointer(Pointer.fromAddress(address), borrowed: true);
  final reader = _PagedReader(
    db,
    start: start,
    page: page,
    read: read,
    hooks: hooks,
  );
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
    required this.hooks,
  });

  final Database _db;
  final PagedStart start;
  final int page;
  final SendPort read;
  final PagedHooks hooks;

  /// Where the worker has read up to, for writes to see ([reachPagedReads]).
  late final Pointer<Int64> _reached = Pointer.fromAddress(start.at);

  ResultSet _select(String sql, [List<Object?> parameters = const []]) =>
      pagedSelect(_db, sql, parameters);

  int _total() => _select('SELECT total_changes()').single.values.single as int;

  /// Runs [reading] with no transaction open beside it and no write in
  /// the middle of it, then checks the read was neither lost nor stopped
  /// meanwhile: what it found is the book as committed (review 151
  /// R151-1).
  ///
  /// Every statement of this one connection (the file is held
  /// EXCLUSIVE) that changes a row adds to `total_changes()` as it ends,
  /// within the one call that runs it, whether its transaction is later
  /// committed or rolled back; a rollback adds nothing, and takes back
  /// with it what the triggers kept aside (`temp` is of the same
  /// transaction), and a read under way is not stopped by it. So the
  /// count is taken first, then the connection must be in autocommit
  /// (no transaction open), or the page waits and starts again:
  /// - a transaction open as the count is taken (its changes, made
  ///   before, uncommitted and in the count) is still open at the check:
  ///   waited for, never read;
  /// - one that starts after the check must change a row before a
  ///   rollback can take anything back, and that change moves the count:
  ///   read again, whether it then commits or rolls back;
  /// - one that starts between the count and the check is open at the
  ///   check: waited for;
  /// - one that starts and ends with no change takes nothing back;
  /// - a statement of its own (autocommit) is made and kept, or undone,
  ///   within the one call: never seen half made.
  /// The check reads the flag without the connection's mutex, but after
  /// taking the count through it: a transaction begun before then is
  /// seen as open. In the wrong order (check, then count) a transaction
  /// begun and changed in between would be in the count, read, then
  /// rolled back unseen.
  R _quietly<R>(R Function() reading) {
    final waited = Stopwatch();
    for (var races = 0; ;) {
      final before = _total();
      if (!_db.autocommit) {
        // A write (or a read apart) is open beside it: what it changed is
        // not yet the book's, and might never be.
        _waitOpen(waited);
        continue;
      }
      final R found;
      final ResultSet state;
      try {
        found = reading();
        hooks.steps?.call(PagedStep.state);
        state = _select('SELECT lost, stopped FROM paged_read WHERE read = ?', [
          start.read,
        ]);
      } on SqliteException catch (error) {
        // A rollback of a transaction that changed the schema (the
        // journal's indexes, dropped to be filled again) stops a read
        // under way (SQLITE_ABORT_ROLLBACK), the look at the read's state
        // too: read again, as after any write in the middle of it
        // (review 154 R154-3).
        if (_total() == before && error.resultCode != _abort) rethrow;
        _wait(races++);
        continue;
      }
      if (_total() != before) {
        _wait(races++);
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

  /// SQLITE_ABORT, of which SQLITE_ABORT_ROLLBACK is one.
  static const _abort = 4;

  void _wait(int races) {
    if (races >= _racesMost) {
      throw StateError('The book kept changing while it was read.');
    }
    sleep(Duration(milliseconds: races < 5 ? 1 << races : _raceWaitMost));
  }

  /// Waits a moment for a transaction open beside it to end: for as long
  /// as it takes (a restore, the journal posted afresh), up to
  /// [PagedHooks.openWaitMost] in all for one page, [waited] so far.
  /// Looked at again each millisecond, a flag read without SQL: the
  /// moment between two writes apart is enough to read a page in. Stops
  /// as soon as the store says so (it closes), whatever is open (review
  /// 153 R153-3).
  void _waitOpen(Stopwatch waited) {
    if (waited.elapsed > hooks.openWaitMost) {
      throw StateError('A write stayed open beside the paged read.');
    }
    waited.start();
    if (_stopped()) throw const _GivenUp();
    sleep(const Duration(milliseconds: 1));
    waited.stop();
  }

  /// Whether the store said the read is to stop (it closes), or forgot
  /// it. Should the look fail, not yet: looked at again in a moment, and
  /// once the page is read ([_quietly]).
  bool _stopped() {
    try {
      final state = _select('SELECT stopped FROM paged_read WHERE read = ?', [
        start.read,
      ]);
      return state.isEmpty || state.single['stopped'] != 0;
    } on SqliteException {
      return false;
    }
  }

  /// The facts of the book as the read started; the count of records
  /// those it reads, kept aside or not.
  PagedSnapshot snapshot() {
    final count = _quietly(
      () => _select(_countQuery, [start.top, start.read]).single['n'] as int,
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

  /// Whether [_pages] was gone through.
  bool _walked = false;

  Iterable<List<StoredRow>> _pages() sync* {
    if (_walked) {
      throw StateError('The pages of a paged read are gone through once.');
    }
    _walked = true;
    var after = 0;
    while (true) {
      hooks.steps?.call(PagedStep.page);
      final (rows, to, last) = _quietly(() => _page(after));
      if (last) {
        if (rows.isNotEmpty) yield rows;
        break;
      }
      // Before the page goes: what is after it alone is kept from the
      // next write on (the worker writes nothing: [reachPagedReads]).
      // Never once told: the place may be freed then.
      if (!_told) _reached.value = to;
      if (rows.isNotEmpty) yield rows;
      after = to;
    }
    end();
  }

  /// The records after [after] as the read started, up to a page of the
  /// file's: those there now, less those changed or put since, with those
  /// kept aside in their places. The place it reached, and whether it is
  /// the last page.
  (List<StoredRow>, int, bool) _page(int after) {
    final there = _select(pagedRowsQuery, [after, start.top, page]);
    final last = there.length < page;
    final to = last ? start.top : there.last['seq'] as int;
    hooks.steps?.call(PagedStep.rows);
    final aside = {
      for (final r in _select(
        'SELECT seq, shelf, id, body FROM paged_before '
        'WHERE read = ? AND seq > ? AND seq <= ?',
        [start.read, after, to],
      ))
        r['seq'] as int: _stored(r),
    };
    final since = {
      for (final r in _select(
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

  /// Says the store may be let go (once, `null`): the work after the
  /// last page (photos) needs the store no more, nor the place it read up
  /// to ([_reached], never written from now on).
  void end() {
    if (_told) return;
    _told = true;
    read.send(null);
  }
}

/// Runs [sql] on a paged read's worker: only a query (`SELECT`, or
/// `WITH` before one, past any comments) that changes nothing
/// (`sqlite3_stmt_readonly`), or a [StateError] before it runs. SQLite
/// counts as read-only what writes no page but changes the connection
/// all the others use: `BEGIN` and `SAVEPOINT` (a write of another
/// thread, or the store forgetting a read, would fall into its
/// transaction), `ATTACH`, a `PRAGMA` that sets (`synchronous = OFF`):
/// none of them a query (review 156 R156-2). The worker only reads
/// (review 153 R153-1, R153-4; review 154 R154-4).
ResultSet pagedSelect(
  Database db,
  String sql, [
  List<Object?> parameters = const [],
]) {
  if (!_query.hasMatch(sql)) throw StateError('A paged read only reads.');
  final statement = db.prepare(sql, checkNoTail: true);
  try {
    if (!statement.isReadOnly) {
      throw StateError('A paged read only reads.');
    }
    return statement.select(parameters);
  } finally {
    statement.close();
  }
}

/// A statement that is a query: `SELECT` or `WITH` first, past blanks and
/// comments.
final _query = RegExp(
  r'^(?:\s+|--[^\n]*(?:\n|$)|/\*[\s\S]*?\*/)*(?:SELECT|WITH)\b',
  caseSensitive: false,
);
