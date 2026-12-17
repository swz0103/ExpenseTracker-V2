import 'dart:async';
import 'dart:ffi' show Pointer;
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:kernel/kernel.dart' show FreshPostingStore, JournalMark;
import 'package:meta/meta.dart' show visibleForTesting;
import 'package:sqlite3/sqlite3.dart';

import 'journal_store.dart';
import 'layout.dart';
import 'paged_read.dart';
import 'storage_problem.dart';

/// A 256-bit database key. Its bytes never appear in [toString].
final class StorageKey {
  StorageKey(List<int> bytes) : _bytes = Uint8List.fromList(bytes) {
    if (_bytes.length != 32) {
      throw ArgumentError('Storage key must contain 32 bytes.');
    }
  }

  factory StorageKey.random() {
    final random = Random.secure();
    return StorageKey(List.generate(32, (_) => random.nextInt(256)));
  }

  factory StorageKey.fromHex(String hex) {
    if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(hex)) {
      throw ArgumentError('Storage key must be 64 lowercase hex digits.');
    }
    return StorageKey([
      for (var i = 0; i < 64; i += 2)
        int.parse(hex.substring(i, i + 2), radix: 16),
    ]);
  }

  final Uint8List _bytes;

  String get hex =>
      _bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();

  @override
  String toString() => 'StorageKey(redacted)';
}

/// One kept record: its [shelf] (such as `entry`), its [id] there and its
/// [body], the record as the app writes it. [seq] is the order it was
/// first kept in; changing a record keeps its place.
final class StoredRow {
  const StoredRow(this.seq, this.shelf, this.id, this.body);

  final int seq;
  final String shelf;
  final String id;
  final String body;
}

/// The book as one read found it ([EncryptedDatabase.readApart]): every
/// record in the order first kept, the revision they stand at, the book's
/// version and the file's layout.
final class StoreSnapshot {
  const StoreSnapshot._(this.rows, this.revision, this.book, this.layout);

  final List<StoredRow> rows;
  final int revision;

  /// What is kept under [EncryptedDatabase.bookVersionKey]; null when
  /// nothing is.
  final int? book;

  /// The file's layout version ([EncryptedDatabase.schema] once open).
  final int layout;
}

/// One change of a write done off the caller's isolate
/// ([EncryptedDatabase.writeApart]): a record put in place, moved from
/// another shelf, or dropped. Plain text only, so it can be sent to
/// another isolate.
final class RowChange {
  /// Keeps [body] as the record [id] on [shelf], in place of any before.
  const RowChange.put(this.shelf, this.id, String this.body)
    : from = null,
      seq = null;

  /// Keeps [body] as the record [id] on [shelf], moved there from [from]
  /// so it keeps its place ([RowWriter.move]).
  const RowChange.move(String this.from, this.shelf, this.id, String this.body)
    : seq = null;

  /// Keeps [body] as the record [id] on [shelf] at the place [seq] in
  /// the order kept ([RowWriter.putAt]).
  const RowChange.putAt(this.shelf, this.id, String this.body, int this.seq)
    : from = null;

  /// Forgets the record [id] on [shelf]; nothing when there is none.
  const RowChange.drop(this.shelf, this.id)
    : body = null,
      from = null,
      seq = null;

  final String shelf;
  final String id;

  /// The record kept; null when it is dropped.
  final String? body;

  /// The shelf the record is moved from; null when it is not moved.
  final String? from;

  /// The place in the order kept the record is put at; null when it is
  /// not put at one.
  final int? seq;
}

/// The changes of one write, applied together.
///
/// Each statement it runs is prepared once a write, the first time it is
/// asked for, and kept until the write ends ([_finish]): a write of a
/// hundred thousand records prepares a handful, not one a record (review
/// 156 R156-1). Its statements are its own: made, run and let go on the
/// one isolate that writes, within the one transaction.
final class RowWriter {
  RowWriter._(this._db);

  final Database _db;
  bool _open = true;

  /// The statements prepared so far, by their SQL.
  final Map<String, PreparedStatement> _statements = {};

  /// How many statements this write prepared (tests only): one for each
  /// that it ran, however often.
  @visibleForTesting
  int get prepared => _statements.length;

  PreparedStatement _sql(String sql) =>
      _statements[sql] ??= _db.prepare(sql, persistent: true);

  /// Lets the statements go, once the transaction has ended.
  void _finish() {
    _open = false;
    for (final statement in _statements.values) {
      statement.close();
    }
    _statements.clear();
  }

  /// Whether the places the paged reads under way have read up to were
  /// brought in ([reachPagedReads]): once, before the first record this
  /// write changes, within its transaction (review 154 R154-1).
  bool _reached = false;

  /// Readies a change of records: [_requireOpen], then [_reached].
  void _changing() {
    _requireOpen();
    if (_reached) return;
    reachPagedReads(_db);
    _reached = true;
  }

  /// Keeps [body] as the record [id] on [shelf], in place of any before.
  void put(String shelf, String id, String body) {
    _changing();
    _sql(
      'INSERT INTO rows (shelf, id, body) VALUES (?, ?, ?) '
      'ON CONFLICT (shelf, id) DO UPDATE SET body = excluded.body',
    ).execute([shelf, id, body]);
  }

  /// Keeps [body] as the record [id] on [shelf] at the place [seq] in the
  /// order kept ([StoredRow.seq]): where a record taken away stood, put
  /// back there, as an undo does (D119). A record [id] already on [shelf]
  /// keeps its own place, as [put] keeps it; with [seq] held by another
  /// record, it is put in place as new, last.
  void putAt(String shelf, String id, String body, int seq) {
    _changing();
    final taken = _sql(
      'SELECT 1 FROM rows WHERE (shelf = ? AND id = ?) OR seq = ?',
    ).select([shelf, id, seq]);
    if (taken.isNotEmpty) return put(shelf, id, body);
    _sql('INSERT INTO rows (seq, shelf, id, body) VALUES (?, ?, ?, ?)')
        .execute([seq, shelf, id, body]);
  }

  /// Keeps [body] as the record [id] on [to], taken off [from] where it
  /// stood: the same place in the order kept ([StoredRow.seq]), as when an
  /// entry goes to the trash and comes back. Put in place as new when
  /// [from] holds no such record.
  ///
  /// Whether [from] holds it is asked, never read off the connection's
  /// count of rows the statement before changed (`sqlite3_changes()`):
  /// that is one for the whole connection, and another thread using it
  /// (a paged read, a worker) may have run a statement in between, so
  /// the record was kept on neither shelf (review 153 R153-1).
  void move(String from, String to, String id, String body) {
    _changing();
    _sql(_dropRow).execute([to, id]);
    final there = _sql('SELECT 1 FROM rows WHERE shelf = ? AND id = ?')
        .select([from, id]);
    if (there.isEmpty) return put(to, id, body);
    _sql('UPDATE rows SET shelf = ?, body = ? WHERE shelf = ? AND id = ?')
        .execute([to, body, from, id]);
  }

  /// Makes [change].
  void apply(RowChange change) {
    final body = change.body;
    final from = change.from;
    final seq = change.seq;
    if (body == null) {
      drop(change.shelf, change.id);
    } else if (seq != null) {
      putAt(change.shelf, change.id, body, seq);
    } else if (from != null) {
      move(from, change.shelf, change.id, body);
    } else {
      put(change.shelf, change.id, body);
    }
  }

  /// Forgets the record [id] on [shelf]; nothing when there is none.
  void drop(String shelf, String id) {
    _changing();
    _sql(_dropRow).execute([shelf, id]);
  }

  static const _dropRow = 'DELETE FROM rows WHERE shelf = ? AND id = ?';

  /// Notes that this change keeps the record [id] of [shelf] (puts it in
  /// place or takes it away), under the revision the change moves the
  /// records to: what the journal of postings lacks until its mark moves
  /// past it (`SqlPostingStore.owed`, PRF-08). A change that notes
  /// nothing leaves the journal to be posted afresh should it fall
  /// behind; one that does not count notes nothing. An empty [shelf] and
  /// [id] note that the change kept nothing the journal reads.
  void owe(String shelf, String id) {
    _requireOpen();
    _sql(
      'INSERT OR IGNORE INTO journal_owed (revision, shelf, id) '
      "SELECT value + 1, ?, ? FROM meta WHERE key = 'revision'",
    ).execute([shelf, id]);
  }

  /// Keeps [value] under [key] beside the records, such as the version
  /// the app last brought the book up to ([EncryptedDatabase.meta]).
  void setMeta(String key, int value) {
    _requireOpen();
    if (key == EncryptedDatabase._revision) {
      throw ArgumentError.value(key, 'key', 'kept by the store itself');
    }
    _sql(
      'INSERT INTO meta (key, value) VALUES (?, ?) '
      'ON CONFLICT (key) DO UPDATE SET value = excluded.value',
    ).execute([key, value]);
  }

  /// Puts the [EncryptedDatabase.revision] of a copy of a ledger made
  /// again (its keys reset, its journal salvaged) at [revision], where the
  /// ledger stood, so it counts on from there: restarting from 1 would let
  /// a backup or a delivery of the ledger as it was pass for one of the
  /// copy once the count came round to the same number. A write that
  /// counts moves it on by one more, as ever.
  void continueRevision(int revision) {
    _requireOpen();
    if (revision < 0) {
      throw ArgumentError.value(revision, 'revision', 'never below 0');
    }
    _sql("UPDATE meta SET value = ? WHERE key = 'revision'")
        .execute([revision]);
  }

  void _requireOpen() {
    if (!_open) throw StateError('Write already finished.');
  }
}

/// The records of a store as work across them reads and writes them, on
/// the caller's isolate ([EncryptedDatabase]) or on a worker
/// ([ApartStore]): what brings a book kept by an earlier version up runs
/// on either.
abstract interface class RowStore {
  /// Every record, in the order first kept; with [shelf], only that
  /// shelf's.
  List<StoredRow> rows({String? shelf});

  /// The record [id] on [shelf], or null when there is none.
  StoredRow? row(String shelf, String id);

  /// The number kept under [key] beside the records, or null when none
  /// is ([RowWriter.setMeta]).
  int? meta(String key);

  /// The journal of postings kept beside the records.
  SqlPostingStore get journal;

  /// Applies [changes] in one transaction: all of them, or none when it
  /// throws. One that [counts] moves the revision on.
  void writeWith(void Function(RowWriter writer) changes, {bool counts = true});
}

/// The ledger's one encrypted SQLite file: every record the app keeps,
/// each a row of JSON on its shelf.
///
/// SQLite owns crash recovery: an interrupted write is rolled back by
/// SQLite itself on the next open. Each [write] is one transaction.
final class EncryptedDatabase implements RowStore {
  EncryptedDatabase._(this._db, this._written, this._writtenFailed);

  /// Opens or creates [file], in SQLite's serialized threading mode
  /// (SQLITE_OPEN_FULLMUTEX): [writeApart] and [readApart] use this one
  /// connection from a worker isolate while this one may still read. A
  /// SQLite built without threads ([serialized] false) fails here in a
  /// debug build and in tests; a release build goes on, and the app
  /// keeps a note of it.
  ///
  /// A file that is not a whole ledger is [StorageProblem.damaged]
  /// (D94), never opened as a new, empty one: one of no bytes with no
  /// write-ahead log beside it, or one whose length is not whole pages
  /// (cut short), or one SQLite finds corrupt as it is read. SQLCipher
  /// refuses the first page alike for a wrong key and for a damaged one
  /// (its HMAC fails either way: SQLITE_NOTADB), so that alone cannot be
  /// told apart from the file. With [keyVouched], the key comes from a
  /// keyring whose authenticated unwrap succeeded, so it is the ledger's
  /// own and a refused first page is damage; without it, as for a key
  /// typed or taken from elsewhere, it stays [StorageProblem.wrongKey].
  /// The one case this misnames: a ledger.db of another ledger put beside
  /// a keyring by hand reads as damaged, which only sets it aside.
  ///
  /// [written] is told once, after the first write of records through
  /// this connection is kept ([write], [writeApart]): what notes outside
  /// the file that records were ever kept in it (D102). The write is kept
  /// whatever [written] does: should it throw (a disk full), the write
  /// still stands, the error goes to [writtenFailed], and [written] is
  /// told again after the next write.
  ///
  /// [pageLimit] caps the file, once its tables are made, at that many
  /// pages (`max_page_count`), or at what it holds if more: a write past
  /// it is refused as on a full device (SQLITE_FULL). Tests use it to
  /// fill a database; the app leaves it null.
  factory EncryptedDatabase.open(
    File file,
    StorageKey key, {
    bool keyVouched = false,
    void Function()? written,
    void Function(Object error, StackTrace stack)? writtenFailed,
    int? pageLimit,
  }) {
    assert(_layout.length == schema, 'schema is the number of layout steps');
    assert(serialized, 'SQLite is built without threads: no work apart');
    if (cutShort(file)) throw const StorageUnavailable(StorageProblem.damaged);
    final db = sqlite3.open(file.path, mutex: true);
    try {
      _configure(db, key, keyVouched: keyVouched);
      _guarded(() => _create(db));
      // Here, with nothing else using the connection: every write brings
      // in where the paged reads are ([RowWriter]), so the tables are
      // there before the first. Their triggers come with the first read
      // and go with the last (review 156 R156-1).
      _guarded(() => preparePagedReads(db));
      // Never below what the file already holds (SQLite's own rule).
      if (pageLimit != null) {
        db.execute('PRAGMA max_page_count = $pageLimit');
      }
      return EncryptedDatabase._(db, written, writtenFailed);
    } catch (_) {
      db.close();
      rethrow;
    }
  }

  /// The size of a page of the file, SQLCipher's (cipher_page_size): a
  /// whole file is whole pages. Set on every connection as it opens, so
  /// [cutShort] and the file agree whatever the library's default.
  static const pageSize = 4096;

  /// Whether [file] is there but cannot be a whole ledger: no bytes with
  /// no write-ahead log to hold its pages (a new file's pages may wait
  /// there before they reach it), or a length that is not whole pages.
  static bool cutShort(File file) {
    if (!file.existsSync()) return false;
    final length = file.lengthSync();
    if (length == 0) {
      final log = File('${file.path}-wal');
      return !log.existsSync() || log.lengthSync() == 0;
    }
    return length % pageSize != 0;
  }

  /// Whether [error] says the file is damaged: SQLITE_CORRUPT ("database
  /// disk image is malformed") or SQLITE_NOTADB past the first page.
  static bool isDamage(SqliteException error) =>
      error.resultCode == _corrupt || error.resultCode == _notADatabase;

  /// Whether [error], thrown by any read or write of the file, says a page
  /// of it is damaged: as told ([StorageProblem.damaged]) or as SQLite's
  /// own error ([isDamage]), as the journal's tables throw it.
  static bool damageIn(Object error) => switch (error) {
    StorageUnavailable(problem: StorageProblem.damaged) => true,
    final SqliteException e => isDamage(e),
    _ => false,
  };

  /// Runs [read], a read or write of the file, with a page found damaged
  /// told as [StorageProblem.damaged] rather than SQLite's own error.
  static T _guarded<T>(T Function() read) {
    try {
      return read();
    } on SqliteException catch (error) {
      if (isDamage(error)) {
        throw const StorageUnavailable(StorageProblem.damaged);
      }
      rethrow;
    }
  }

  /// As [_guarded], for work done apart on a worker isolate.
  static Future<T> _guardedApart<T>(Future<T> Function() work) async {
    try {
      return await work();
    } on SqliteException catch (error) {
      if (isDamage(error)) {
        throw const StorageUnavailable(StorageProblem.damaged);
      }
      rethrow;
    }
  }

  /// Whether the SQLite (SQLCipher) library lets a connection opened in
  /// serialized mode be used from two isolates at once: built with
  /// threads (`THREADSAFE` 1 or 2; 0 has no mutexes at all).
  static bool get serialized => threadSafe(sqlite3.compileOptions);

  /// Whether the compile [options] of a SQLite library include threads.
  static bool threadSafe(Iterable<String> options) =>
      options.any((o) => o == 'THREADSAFE=1' || o == 'THREADSAFE=2');

  /// The layout this build writes: the tables, not what their rows hold.
  /// It is the number of steps in [_layout].
  static const schema = 1;

  /// The steps that bring a file's layout up, one version at a time:
  /// `_layout[n]` takes a file at version n to n + 1. A file is brought
  /// up by every step it lacks, all in one transaction, as it opens; a
  /// new file is at version 0. A change of layout adds a step here and
  /// raises [schema].
  ///
  /// The journal's tables are not a step: they are derived, and an older
  /// version, which knows nothing of them, must still open the file
  /// (decision D49). They are made beside the ladder ([_create]).
  static const List<void Function(Database db)> _layout = [_createTables];

  /// The [meta] key the store keeps its [revision] under.
  static const _revision = 'revision';

  /// The [meta] key the app keeps its book's version under: how far its
  /// records were brought up (the app's book_migrations.dart). A backup
  /// carries it, so a book restored is not brought up again.
  static const bookVersionKey = 'book';

  final Database _db;
  bool _closed = false;

  /// The journal of postings kept beside the records, in this file and
  /// derived from them ([createJournalTables]). Used as the records are:
  /// never while a write runs apart, never once closed.
  @override
  late final SqlPostingStore journal = SqlPostingStore(_db, _requireOpen);

  /// A write ([writeApart]) or a read ([readApart]) running on another
  /// isolate through this connection; done when it is.
  Completer<void>? _apart;

  /// The [revision] as it stood when that work began.
  int _revisionBefore = 0;

  /// Closed while work ran apart: closed once it is done.
  bool _closeAfter = false;

  /// Whether the work apart is a read ([readApart]): the store may still
  /// be read here meanwhile, never written.
  bool _readingApart = false;

  /// Whether another isolate is using this connection ([writeApart],
  /// [readApart]): the store may not be written until [idle].
  bool get busyApart => _apart != null;

  /// Done once no other isolate uses this connection.
  Future<void> get idle => _apart?.future ?? Future<void>.value();

  String get journalMode =>
      '${_db.select('PRAGMA journal_mode').single.values.single}';

  /// How many changes this file has had; a write that does not count
  /// (see [write]) leaves it.
  int get revision {
    if (_apart != null && !_closed) return _revisionBefore;
    _requireOpen();
    final rows = _guarded(
      () => _db.select("SELECT value FROM meta WHERE key = 'revision'"),
    );
    return rows.isEmpty ? 0 : rows.single['value'] as int;
  }

  @override
  int? meta(String key) {
    _requireReadable();
    return _guarded(() => _meta(_db, key));
  }

  /// The number kept under [key] in [db], wherever it runs.
  static int? _meta(Database db, String key) {
    final rows = db.select('SELECT value FROM meta WHERE key = ?', [key]);
    return rows.isEmpty ? null : rows.single['value'] as int;
  }

  /// How many records are kept.
  int get count {
    _requireReadable();
    return _guarded(() => _db.select('SELECT count(*) AS n FROM rows'))
            .single['n']
        as int;
  }

  /// `ok` when SQLite and SQLCipher find no damage.
  String integrityCheck() {
    _requireReadable();
    return _guarded(() => _integrity(_db));
  }

  /// [integrityCheck] of [db], wherever it runs.
  static String _integrity(Database db) {
    final rows = db.select('PRAGMA integrity_check');
    final cipher = db.select('PRAGMA cipher_integrity_check');
    final result = rows.map((row) => '${row.values.single}').join('\n');
    return cipher.isEmpty ? result : 'cipher integrity failure';
  }

  @override
  List<StoredRow> rows({String? shelf}) {
    _requireReadable();
    return _guarded(() => _rows(_db, shelf));
  }

  /// [rows] of [db], wherever it runs.
  static List<StoredRow> _rows(Database db, String? shelf) {
    final found = shelf == null
        ? db.select('SELECT * FROM rows ORDER BY seq')
        : db.select('SELECT * FROM rows WHERE shelf = ? ORDER BY seq', [shelf]);
    return [for (final row in found) _stored(row)];
  }

  @override
  StoredRow? row(String shelf, String id) {
    _requireReadable();
    return _guarded(() => _row(_db, shelf, id));
  }

  /// [row] of [db], wherever it runs.
  static StoredRow? _row(Database db, String shelf, String id) {
    final found = db.select('SELECT * FROM rows WHERE shelf = ? AND id = ?', [
      shelf,
      id,
    ]);
    return found.isEmpty ? null : _stored(found.single);
  }

  static StoredRow _stored(Row row) => StoredRow(
    row['seq'] as int,
    row['shelf'] as String,
    row['id'] as String,
    row['body'] as String,
  );

  /// At most [limit] records kept after the one numbered [after], in the
  /// order first kept: a large book read a page at a time, so the app can
  /// draw between pages rather than wait for the whole book at once. Pass
  /// the last page's last [StoredRow.seq] for the next. [limit] is the
  /// caller's page (the app's `readPage`), never a second one kept here
  /// (review 152 R152-5).
  List<StoredRow> rowsAfter(int after, {required int limit}) {
    _requireReadable();
    return [
      for (final row in _guarded(
        () => _db.select(
          'SELECT * FROM rows WHERE seq > ? ORDER BY seq LIMIT ?',
          [after, limit],
        ),
      ))
        _stored(row),
    ];
  }

  /// Applies [changes] in one transaction: all of them, or none when it
  /// throws. A write that [counts] moves [revision] on; one that does not,
  /// such as fetched prices, leaves it, so a backup is not taken for it.
  void write(void Function(RowWriter writer) changes, {bool counts = true}) {
    _requireOpen();
    _requireUnfrozen();
    try {
      _guarded(() => _transaction(_db, changes, counts: counts));
    } finally {
      // What was put off while its transaction was open (review 157
      // R157-1): never inside it, where a rollback would undo it.
      _settlePaged();
      if (_closeAfter) _stopPaging();
    }
    _noteWritten();
  }

  /// [write], as a [RowStore] writes.
  @override
  void writeWith(
    void Function(RowWriter writer) changes, {
    bool counts = true,
  }) => write(changes, counts: counts);

  /// Told once, after the first write kept ([EncryptedDatabase.open]'s
  /// `written`).
  void Function()? _written;

  /// Told what [_written] threw, the write it followed kept all the same.
  final void Function(Object error, StackTrace stack)? _writtenFailed;

  void _noteWritten() {
    final written = _written;
    if (written == null) return;
    try {
      written();
      _written = null;
    } on Object catch (error, stack) {
      // The write is kept: never told as failed. Told again at the next.
      try {
        _writtenFailed?.call(error, stack);
      } on Object {
        // Nothing more to tell it to.
      }
    }
  }

  static void _transaction(
    Database db,
    void Function(RowWriter writer) changes, {
    required bool counts,
  }) {
    final writer = RowWriter._(db);
    db.execute('BEGIN IMMEDIATE');
    try {
      changes(writer);
      if (counts) {
        db.execute("UPDATE meta SET value = value + 1 WHERE key = 'revision'");
      }
      db.execute('COMMIT');
    } catch (_) {
      // Its statements let go first: none is left half run as it rolls
      // back.
      writer._finish();
      if (!db.autocommit) db.execute('ROLLBACK');
      rethrow;
    } finally {
      writer._finish();
    }
  }

  /// Whether its records are being copied elsewhere ([freeze]).
  bool get frozen => _frozen;
  bool _frozen = false;

  /// The records were read to be copied into another file (a reset of
  /// the keys, `LedgerVault.resetKeys`): until [thaw], or [close], a
  /// write of records ([write], [writeApart], [writingApart], or one in
  /// any [workApart]) throws a
  /// [StateError] here rather than land where the copy no longer looks,
  /// and be lost without a word (review 147 MED-2). Reads go on.
  void freeze() => _frozen = true;

  /// The copy [freeze] was for did not go in: writes are taken again.
  void thaw() => _frozen = false;

  void _requireUnfrozen() {
    if (_frozen) throw StateError('Store is frozen while it is copied.');
  }

  /// Whether the file can still be read and written: not [close]d, nor
  /// to be closed once a write apart is done.
  bool get isOpen => !_closed && !_closeAfter;

  /// Applies [changes] in one transaction, as [write] does, on a worker
  /// isolate through this same connection, so a large batch (a merchant
  /// renamed on every entry, an import, a restore) never holds the
  /// caller's isolate, and with it the screen, still. Until it is done
  /// ([idle]) nothing else may use the store: [revision] answers the
  /// revision as it stood before, any other read or write throws a
  /// [StateError], and [close] waits for it. All of [changes], or none
  /// when it throws.
  Future<void> writeApart(List<RowChange> changes, {bool counts = true}) async {
    await writingApart(_writing(changes, counts));
  }

  /// [workApart] for [work] that writes the records ([ApartStore.write],
  /// [ApartStore.writeWith]), such as a book brought up by an earlier
  /// version's steps: `written` ([EncryptedDatabase.open]) is told once
  /// it is done, as after [write].
  Future<T> writingApart<T>(Future<T> Function(ApartStore store) work) async {
    _requireUnfrozen();
    final done = await workApart(work);
    _noteWritten();
    return done;
  }

  /// Kept apart from the instance, so the closure sent to the worker
  /// carries the changes, never `this`.
  static Future<void> Function(ApartStore) _writing(
    List<RowChange> changes,
    bool counts,
  ) =>
      (store) async => store.write(changes, counts: counts);

  /// Posts the whole journal afresh on a worker isolate through this same
  /// connection, as [writeApart] writes records. [work] is given the
  /// records kept, to read shelf by shelf as it needs them
  /// ([ApartStore.kept]: shelf, id, place, body, in the order kept, a
  /// page at a time) and posts them in memory, in parts it hands to `add`
  /// as each is done, written there and then while the rest is posted; it
  /// answers the account tree with its result. All of it is one
  /// transaction, [mark] last in it ([SqlPostingStore.begin]), so a
  /// journal posted only in part is never taken for the records' own.
  /// Until it is done nothing else uses the store, as with [writeApart].
  /// [work] must be sendable to an isolate: it carries what it needs,
  /// never this store.
  Future<T> postApart<T>(
    Future<PostedApart<T>> Function(
      ReadKept rows,
      void Function(FreshPostingStore part) add,
    )
    work, {
    required JournalMark mark,
  }) => workApart(_posting(work, mark));

  /// Kept apart from the instance, so the closure sent to the worker
  /// carries [work] and [mark], never `this`.
  static Future<T> Function(ApartStore) _posting<T>(
    Future<PostedApart<T>> Function(
      ReadKept rows,
      void Function(FreshPostingStore part) add,
    )
    work,
    JournalMark mark,
  ) =>
      (store) => store.post((add) => work(store.kept, add), mark: mark);

  /// Runs [work] on a worker isolate with this same connection
  /// ([ApartStore]): what it reads, writes and posts there, in as many
  /// transactions as it makes, never holds the caller's isolate, and with
  /// it the screen, still. Until it is done ([idle]) nothing else may use
  /// the store, as with [writeApart]: one worker at a time, whichever of
  /// [writeApart], [readApart], [postApart] or this asks (the others
  /// throw a [StateError] meanwhile). [work] is sent to the worker, so it
  /// must carry only what can be sent: plain values, ports, never this
  /// store.
  ///
  /// Records it writes there ([ApartStore.writeWith], [ApartStore.write])
  /// keep the rules of a [write] here, whatever work it is (review 160
  /// R160-3: the opening drops what expired this way): refused with a
  /// [StateError] while the store is [frozen], and `written`
  /// ([EncryptedDatabase.open]) told once one is kept, even when the work
  /// fails after it. A work that writes none tells nothing.
  Future<T> workApart<T>(Future<T> Function(ApartStore store) work) async {
    _requireOpen();
    _revisionBefore = revision;
    final done = _apart = Completer<void>();
    var wrote = false;
    try {
      final worked = await _guardedApart(() async {
        try {
          return await _workApartWriting(_db.handle.address, _frozen, work);
        } on _WroteThenFailed catch (failed) {
          wrote = true;
          Error.throwWithStackTrace(failed.error, failed.stack);
        }
      });
      wrote = worked.wrote;
      return worked.value;
    } finally {
      _apart = null;
      done.complete();
      _settlePaged();
      if (wrote) _noteWritten();
      if (_closeAfter) close();
    }
  }

  /// [_workApart] for [workApart]: the worker's store [frozen] as this
  /// one is, and whether [work] kept a write of records there answered
  /// with its value, or with its fault ([_WroteThenFailed]).
  static Future<({T value, bool wrote})> _workApartWriting<T>(
    int address,
    bool frozen,
    Future<T> Function(ApartStore store) work,
  ) => _workApart(address, frozen: frozen, (store) async {
    try {
      return (value: await work(store), wrote: store._wrote);
    } catch (error, stack) {
      if (!store._wrote) rethrow;
      throw _WroteThenFailed(error, stack);
    }
  });

  /// Kept apart from the instance, so the closure sent to the worker
  /// carries the connection's address and [work], never `this`.
  static Future<T> _workApart<T>(
    int address,
    Future<T> Function(ApartStore store) work, {
    bool frozen = false,
  }) => Isolate.run(() async {
    // A view of the connection this isolate opened: not closed here.
    final db = sqlite3.fromPointer(
      Pointer.fromAddress(address),
      borrowed: true,
    );
    final store = ApartStore._(db, frozen);
    try {
      return await work(store);
    } finally {
      store.journal.close();
      db.close();
    }
  });

  /// Whether this file keeps anything of a journal of postings
  /// ([journalKept]): what [letGoJournalApart] has to do. A row looked for
  /// in each of its tables, cheap whatever the book's size.
  bool get holdsJournal {
    _requireOpen();
    return _guarded(() => journalKept(_db));
  }

  /// Lets go of the journal of postings kept in this file and gives its
  /// room back ([letGoJournal]), on a worker isolate through this same
  /// connection, as [workApart]: the screen is never held, and nothing
  /// else uses the store meanwhile. The file is compacted only with no
  /// paged read under way ([readPaged]: a backup reading) and while it is
  /// not [frozen] (being copied): else that is left, noted, to the next
  /// call. [beforeCompacting]: tests only ([letGoJournal]).
  Future<JournalLetGo> letGoJournalApart({
    void Function() beforeCompacting = _nothing,
  }) => workApart(_lettingGo(_paging == 0 && !_frozen, beforeCompacting));

  static void _nothing() {}

  /// Kept apart from the instance, so the closure sent to the worker
  /// carries [compact] and [before], never `this`.
  static Future<JournalLetGo> Function(ApartStore) _lettingGo(
    bool compact,
    void Function() before,
  ) =>
      (store) async =>
          letGoJournal(store._db, compact: compact, beforeCompacting: before);

  /// Reads every record and the [revision] in one read transaction on a
  /// worker isolate, through this same connection, then runs [then] on
  /// that worker with what was read: a backup of a large book is read,
  /// compressed and sealed without holding the caller's isolate, and with
  /// it the screen, still; the records never come back to it.
  ///
  /// What [then] sees is one state of the book: from the call until the
  /// read is done ([idle]) the store may be read here but not written (a
  /// write waits for [idle], or throws a [StateError]); it is free again
  /// as soon as the records are read, while [then] still runs. [then] is
  /// sent to the worker, so it must carry only what can be sent: plain
  /// values, never this store.
  Future<T> readApart<T>(Future<T> Function(StoreSnapshot snapshot) then) =>
      _holdingToRead((address, read) => _readApart(address, read, then));

  /// Runs [work] on a worker with the store held for it, as [readApart]
  /// holds it: until [work] says through its port that its read is done
  /// (or ends), the store may be read here but not written.
  Future<T> _holdingToRead<T>(
    Future<T> Function(int address, SendPort read) work,
  ) async {
    _requireOpen();
    _revisionBefore = revision;
    final done = _apart = Completer<void>();
    _readingApart = true;
    void release() {
      if (!identical(_apart, done)) return;
      _apart = null;
      _readingApart = false;
      done.complete();
      _settlePaged();
      if (_closeAfter) close();
    }

    // The worker says when the read is done, before it goes on.
    final read = RawReceivePort((_) => release());
    try {
      return await _guardedApart(() => work(_db.handle.address, read.sendPort));
    } finally {
      // Also when the read threw before it could say so.
      read.close();
      release();
    }
  }

  /// Paged reads ([readPaged]) running on workers, the store not held.
  int _paging = 0;

  /// The number the next paged read is registered under.
  int _pagedNext = 1;

  /// Paged reads done whose registration is still to be forgotten: done
  /// only with nothing else using the connection ([_settlePaged]).
  final List<int> _pagedDone = [];

  /// Whether the paged reads were told to stop ([_stopPaging]).
  bool _pagingStopped = false;

  /// Reads the book a page at a time on a worker isolate, through this
  /// same connection, and runs [then] on that worker with it
  /// ([PagedSnapshot]): a backup of a large book keeps only a page of
  /// its records alive at once, never the whole book (review 144
  /// R144-3, PRF-05), and the records never come back to the caller's
  /// isolate.
  ///
  /// The store is never held: a save goes in at once, while it reads and
  /// after (review 149 R149-1). What [then] sees is still one state of
  /// the book, the one the read started at: a record changed or dropped
  /// meanwhile, by any write of this connection, is kept aside as it was
  /// first and read so ([PagedStart]); a record put since is not read. A
  /// read that would keep more aside than [aside] (a large change made
  /// meanwhile: an import, a restore) is given up, and made again, [then]
  /// with it from the start, once any work apart writing now is done, up
  /// to [tries] times in all; the last keeps aside as many as are
  /// changed. [then] must be able to start again: what an attempt given
  /// up wrote it writes over. A store closed meanwhile has the read stop
  /// at its next page, is closed then, and an attempt still to be made
  /// throws a [StateError]. [then] is sent to the worker, so it must
  /// carry only what can be sent.
  ///
  /// Nothing it reads is of a write still open: a page waits while a
  /// transaction is open beside it, and is read again when one starts
  /// and changes anything in the middle of it, so a write rolled back
  /// (a restore that fails on a full disk) is never sealed (review 151
  /// R151-1). A record changed in a page already read is neither kept
  /// aside nor counted against [aside] (R151-2), whichever isolate writes
  /// it (review 154 R154-1). The worker only reads (review 153 R153-1):
  /// where it has read up to it keeps in native memory, and each write
  /// brings it in ([reachPagedReads]), so with nothing written beside it
  /// no page is read twice (R154-2).
  ///
  /// A statement that drops a table or an index (the journal posted
  /// afresh) is refused while a page is being read
  /// (SQLITE_LOCKED); [SqlPostingStore.begin] waits for the page
  /// (review 153 R153-2).
  Future<T> readPaged<T>(
    Future<T> Function(PagedSnapshot snapshot) then, {
    int page = pagedReadPage,
    int tries = 3,
    int aside = pagedReadAside,
  }) => _readPaged(then, page: page, tries: tries, aside: aside);

  Future<T> _readPaged<T>(
    Future<T> Function(PagedSnapshot snapshot) then, {
    required int page,
    required int tries,
    required int aside,
    PagedHooks hooks = const PagedHooks(),
  }) async {
    for (var attempt = 1; ; attempt++) {
      // Registered in the very turn it is found quiet: a work apart
      // started after the look and before the start (by the caller, in
      // the same turn, or by work queued before) would otherwise have it
      // registered inside its transaction, the records it changed before
      // then read new and the rest as they were.
      final start = await _untilQuiet(hooks.openWaitMost, () {
        // Nothing else writes in this turn: no work apart, no
        // transaction open, and a paged read's worker only reads.
        _settlePaged();
        return _guarded(
          () => startPagedRead(
            _db,
            _pagedNext++,
            most: attempt < tries ? aside : null,
          ),
        );
      });
      _paging++;
      var reading = true;
      void release() {
        if (!reading) return;
        reading = false;
        _paging--;
        _pagedDone.add(start.read);
        _settlePaged();
        // Closed once the last is done; the others told again to stop.
        if (_closeAfter && _apart == null) close();
      }

      // The worker says when its last page is read, before the photos.
      final read = RawReceivePort((_) => release());
      try {
        final tried = await _guardedApart(
          () => pagedApart(
            _db.handle.address,
            read.sendPort,
            start: start,
            page: page,
            then: then,
            hooks: hooks,
          ),
        );
        if (!tried.changed) return tried.value as T;
      } finally {
        read.close();
        release();
      }
    }
  }

  /// Waits until no work apart writes (it would change the book) and no
  /// transaction is open on this connection: one of this isolate, a
  /// write whose callback started the read, or the journal posted afresh
  /// here ([SqlPostingStore.begin]); then runs [start] in that same turn,
  /// before anything else can start a work apart or a transaction.
  /// Started inside one, the registration and the triggers would fall
  /// into that transaction: what it changed before read new, the rest
  /// as it was, under the revision before it; and a rollback would take
  /// them back with it, the read going on with nothing kept aside and
  /// its place never freed (review 157 R157-1). As a page waits for one
  /// open beside it, at most [most] ([pagedOpenWaitMost]): one never
  /// ended fails the read.
  Future<R> _untilQuiet<R>(Duration most, R Function() start) async {
    final waited = Stopwatch()..start();
    while (true) {
      while (busyApart) {
        await idle;
      }
      _requireOpen();
      if (_db.autocommit) return start();
      if (waited.elapsed > most) {
        throw StateError('A write stayed open beside the paged read.');
      }
      await Future<void>.delayed(const Duration(milliseconds: 2));
    }
  }

  /// Forgets the paged reads done, once nothing else writes on the
  /// connection (no work apart: a statement here might otherwise fall
  /// into its transaction and be rolled back with it, and a write there
  /// may be looking at where a read is: [endPagedReads]), and no
  /// transaction is open on this isolate (a write's callback): a place
  /// freed there and its row brought back by a rollback would be read,
  /// and freed again (review 157 R157-1); [write] settles once it is
  /// done. Tried again next time should it fail: never in the way of
  /// the work it follows.
  void _settlePaged() {
    if (_closed || _apart != null || !_db.autocommit) return;
    if (_pagedDone.isEmpty) return;
    try {
      endPagedReads(_db, _pagedDone);
      _pagedDone.clear();
    } on SqliteException {
      // A file found damaged is told by the work that reads it next.
    }
  }

  /// Kept apart from the instance, so the closure sent to the worker
  /// carries the connection's address, the port and [then], never `this`.
  static Future<T> _readApart<T>(
    int address,
    SendPort read,
    Future<T> Function(StoreSnapshot snapshot) then,
  ) => Isolate.run(() {
    final db = sqlite3.fromPointer(
      Pointer.fromAddress(address),
      borrowed: true,
    );
    final StoreSnapshot snapshot;
    try {
      snapshot = _snapshot(db);
    } finally {
      db.close();
    }
    read.send(null);
    return then(snapshot);
  });

  /// Every record, the revision, the book's version and the layout, in
  /// one read transaction.
  static StoreSnapshot _snapshot(Database db) {
    db.execute('BEGIN');
    try {
      int? kept(String key) {
        final found = db.select('SELECT value FROM meta WHERE key = ?', [key]);
        return found.isEmpty ? null : found.single['value'] as int;
      }

      return StoreSnapshot._(
        [
          for (final row in db.select('SELECT * FROM rows ORDER BY seq'))
            _stored(row),
        ],
        kept(_revision) ?? 0,
        kept(bookVersionKey),
        db.userVersion,
      );
    } finally {
      db.execute('COMMIT');
    }
  }

  /// Closes the store; while a write runs apart, or a paged read
  /// ([readPaged]), once it is done. A paged read is told to stop at its
  /// next page ([_stopPaging]), as soon as no work apart uses the
  /// connection: the file is let go of then, not once a large book's
  /// backup is sealed, so the next unlock finds it free.
  void close() {
    if (_closed) return;
    if (_apart != null || _paging > 0) {
      _closeAfter = true;
      _stopPaging();
      return;
    }
    _closed = true;
    journal.close();
    _db.close();
  }

  /// Marks every paged read as stopped: its worker sees it at its next
  /// page and gives up the attempt. Only with no work apart using the
  /// connection (a statement here might otherwise fall into its
  /// transaction and be rolled back with it); work apart done asks again
  /// through [close] (review 149 R149-2). With a transaction open here
  /// (a write closing the store from its callback, the journal posted
  /// afresh) the workers see the mark at once, through the one
  /// connection, but a rollback would take it back: asked again once a
  /// write is done ([write]), or when a read ends (review 157 R157-1).
  void _stopPaging() {
    if (_pagingStopped || _paging == 0 || _apart != null) return;
    _guarded(() => stopPagedReads(_db));
    if (_db.autocommit) _pagingStopped = true;
  }

  void _requireOpen() {
    // Closed once a paged read is done: nothing more is kept meanwhile.
    if (_closed || (_closeAfter && _apart == null)) {
      throw StateError('Store is closed.');
    }
    if (_apart != null) {
      throw StateError('Store is busy with work apart.');
    }
  }

  /// As [_requireOpen], but a read apart ([readApart]) does not stop a
  /// read: SQLite serializes the two on the one connection, and nothing
  /// writes meanwhile.
  void _requireReadable() {
    if (_readingApart && !_closed) return;
    _requireOpen();
  }

  static void _create(Database db) {
    final journal = db.select(
      "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'events'",
    );
    if (journal.isNotEmpty) {
      throw const StorageUnavailable(StorageProblem.oldFormat);
    }
    bringUpLayout(db, _layout);
    createJournalTables(db);
  }

  /// Version 0 to 1: the records' table and the store's own.
  static void _createTables(Database db) {
    db.execute('''
      CREATE TABLE rows (
        seq INTEGER PRIMARY KEY AUTOINCREMENT,
        shelf TEXT NOT NULL,
        id TEXT NOT NULL,
        body TEXT NOT NULL,
        UNIQUE (shelf, id)
      ) STRICT
    ''');
    db.execute('''
      CREATE TABLE meta (
        key TEXT PRIMARY KEY,
        value INTEGER NOT NULL
      ) STRICT, WITHOUT ROWID
    ''');
    db.execute("INSERT INTO meta VALUES ('$_revision', 0)");
  }

  static void _configure(
    Database db,
    StorageKey key, {
    required bool keyVouched,
  }) {
    // A plain SQLite build reports no cipher_version and would silently
    // write plaintext, so this is a runtime check, not an assert.
    final version = db.select('PRAGMA cipher_version');
    if (version.isEmpty || '${version.single.values.single}'.isEmpty) {
      throw const StorageUnavailable(StorageProblem.notEncrypted);
    }
    try {
      // hex is exactly 64 hex digits; no user text reaches this statement.
      db.execute('PRAGMA key = "x\'${key.hex}\'"');
      // Named, not left to the library's default: [cutShort] counts in it.
      db.execute('PRAGMA cipher_page_size = $pageSize');
      db.select('SELECT count(*) FROM sqlite_master');
    } on SqliteException catch (error) {
      // Never rethrow: the original error may quote the key statement.
      if (error.resultCode == _busy) {
        throw const StorageUnavailable(StorageProblem.inUse);
      }
      // A key the keyring vouches for is the ledger's own: a first page
      // it does not open is damaged. SQLITE_CORRUPT is damage whatever
      // the key.
      if (error.resultCode == _corrupt ||
          (keyVouched && error.resultCode == _notADatabase)) {
        throw const StorageUnavailable(StorageProblem.damaged);
      }
      throw const StorageUnavailable(StorageProblem.wrongKey);
    } catch (_) {
      throw const StorageUnavailable(StorageProblem.wrongKey);
    }
    _guarded(() => db.select('PRAGMA journal_mode = WAL'));
    // FULL: a save has reached the disk once it returns, so not even a
    // power cut in the moment after it loses it (NORMAL could lose that
    // last save). Measured on the emulator (bench_test.dart): a save takes
    // 0.45-1.1 ms, the slowest twentieth 1.0-1.3 ms (NORMAL: 0.15 and
    // about 1), far under a 16.7 ms frame.
    db.execute('PRAGMA synchronous = FULL');
    db.execute('PRAGMA temp_store = MEMORY');
    // Hold the file for as long as this connection is open, so a second
    // isolate or process cannot write past this one.
    try {
      db.execute('PRAGMA locking_mode = EXCLUSIVE');
      db.execute('BEGIN EXCLUSIVE');
      db.execute('COMMIT');
    } on SqliteException catch (error) {
      if (error.resultCode == _busy) {
        throw const StorageUnavailable(StorageProblem.inUse);
      }
      rethrow;
    }
  }

  /// SQLITE_BUSY.
  static const _busy = 5;

  /// SQLITE_CORRUPT: "database disk image is malformed".
  static const _corrupt = 11;

  /// SQLITE_NOTADB: "file is not a database".
  static const _notADatabase = 26;
}

/// [EncryptedDatabase.readPaged] with [hooks] ([PagedHooks]): tests only,
/// never exported (`storage.dart` hides it; review 153 R153-5), and
/// flagged by the analyzer anywhere but a test (review 154 R154-4).
@visibleForTesting
Future<T> readPagedWith<T>(
  EncryptedDatabase store,
  Future<T> Function(PagedSnapshot snapshot) then, {
  int page = pagedReadPage,
  int tries = 3,
  int aside = pagedReadAside,
  required PagedHooks hooks,
}) => store._readPaged(
  then,
  page: page,
  tries: tries,
  aside: aside,
  hooks: hooks,
);

/// Settles [store]'s paged reads done, as it does after each ([readPaged]),
/// and says how many are still to be forgotten (tests only: one is put
/// off while a transaction is open; review 157 R157-1).
@visibleForTesting
int settlePagedOf(EncryptedDatabase store) {
  store._settlePaged();
  return store._pagedDone.length;
}

/// [store]'s connection (tests only).
@visibleForTesting
Database connectionOf(EncryptedDatabase store) => store._db;

/// The triggers on the records of [store]'s connection (tests only): none
/// while no paged read is registered (review 156 R156-1).
@visibleForTesting
List<String> triggersOf(EncryptedDatabase store) => [
  for (final row in store._db.select(
    "SELECT name FROM sqlite_temp_master WHERE type = 'trigger' ORDER BY name",
  ))
    row['name'] as String,
];

/// How the work of posting afresh reads the records kept
/// ([ApartStore.kept]): those on the shelves it names, in the order kept;
/// [few] for shelves of few records, each read whole by its shelf.
typedef ReadKept = Iterable<KeptRow> Function(List<String> shelves, {bool few});

/// How many rows [ApartStore.kept] reads at a time.
const keptPage = 1000;

/// How [ApartStore.kept] reads a page of the records on [shelves] shelves:
/// through the order kept (the primary key) from the last place read.
/// `+shelf` keeps the index of `UNIQUE (shelf, id)` out of it: through
/// that index each page listed the whole shelf and sorted it to take its
/// first [keptPage], 100 pages of 100,000 rows for 100,000 entries
/// (review 144 R144-1: 4.2 s, 0.5 s through the primary key).
String keptPagedQuery(int shelves) =>
    'SELECT shelf, id, seq, body FROM rows WHERE +shelf IN '
    '(${List.filled(shelves, '?').join(', ')}) AND seq > ? '
    'ORDER BY seq LIMIT ?';

/// How [ApartStore.kept] reads a shelf of few records whole: by its
/// shelf, through the index of `UNIQUE (shelf, id)`, rather than through
/// every record in the order kept, which a large book's entries fill
/// (review 36 #2).
const keptShelfQuery = 'SELECT shelf, id, seq, body FROM rows WHERE shelf = ?';

/// How [ApartStore.rowsBut] reads every record but a shelf's: as the two
/// ranges of the index of `UNIQUE (shelf, id)` on either side of it,
/// only the records it finds sorted into the order kept. `shelf <> ?`
/// read every row of the table, the entries' bodies with them, to find
/// the few hundred others (review 152 R152-1: 100,197 rows tested and
/// 88 ms on SQLCipher at 100,000 entries; about 200 and 0.8 ms so).
/// `+seq` keeps the order from choosing the plan: ordered by `seq`
/// itself, the planner reads the table in that order, whole, again.
const rowsButQuery =
    'SELECT * FROM rows WHERE shelf < ?1 OR shelf > ?1 ORDER BY +seq';

/// How [ApartStore.ends] finds the first place in the order kept: at the
/// start of the primary key, one row read. Where the last of a shelf's
/// records begin was found by walking back over them from the end, half
/// of a large book's entries (review 152 R152-1: 50,010 rows and 38 ms).
const firstPlaceQuery = 'SELECT min(seq) AS seq FROM rows';

/// How [ApartStore.ends] finds the last place in the order kept, as
/// [firstPlaceQuery] finds the first.
const lastPlaceQuery = 'SELECT max(seq) AS seq FROM rows';

/// The store as work apart ([EncryptedDatabase.workApart]) has it, on its
/// worker: the same connection, and nothing else using it meanwhile.
final class ApartStore implements RowStore {
  ApartStore._(this._db, [this._frozen = false]);

  final Database _db;

  /// The store this works for was [EncryptedDatabase.frozen] as it
  /// began: records are not written here.
  final bool _frozen;

  /// Whether a write of records was kept here, for `written`
  /// ([EncryptedDatabase.workApart]).
  bool _wrote = false;

  void _writing(void Function(RowWriter writer) changes, bool counts) {
    if (_frozen) throw StateError('Store is frozen while it is copied.');
    EncryptedDatabase._transaction(_db, changes, counts: counts);
    _wrote = true;
  }

  /// The journal of postings, through this connection.
  @override
  late final SqlPostingStore journal = SqlPostingStore(_db);

  @override
  List<StoredRow> rows({String? shelf}) => EncryptedDatabase._rows(_db, shelf);

  @override
  StoredRow? row(String shelf, String id) =>
      EncryptedDatabase._row(_db, shelf, id);

  @override
  int? meta(String key) => EncryptedDatabase._meta(_db, key);

  @override
  void writeWith(
    void Function(RowWriter writer) changes, {
    bool counts = true,
  }) => _writing(changes, counts);

  /// Every record, the revision, the book's version and the layout, as
  /// one read finds them.
  StoreSnapshot read() => EncryptedDatabase._snapshot(_db);

  /// The records on [shelves], in the order kept, read [page] rows at a
  /// time as they are gone through: what reads each body as it comes and
  /// lets it go keeps only a page of them alive. Read all at once, the
  /// bodies of 100,000 entries were all kept alive while they were read,
  /// and each collection of the worker's young objects (shared with the
  /// screen's isolate, one isolate group) copied them, holding the screen
  /// still. Gone through within one transaction ([post]), every page is
  /// of the same records. Shelves of [few] records, such as the accounts
  /// and categories, are each read whole by their shelf instead
  /// ([keptShelfQuery]): paged through the order kept, each page went
  /// through the entries between them.
  Iterable<KeptRow> kept(
    List<String> shelves, {
    int page = keptPage,
    bool few = false,
  }) sync* {
    if (few) {
      final rows = [
        for (final shelf in shelves)
          for (final r in _db.select(keptShelfQuery, [shelf]))
            (
              shelf: r['shelf'] as String,
              id: r['id'] as String,
              seq: r['seq'] as int,
              body: r['body'] as String,
            ),
      ]..sort((a, b) => a.seq.compareTo(b.seq));
      yield* rows;
      return;
    }
    final query = keptPagedQuery(shelves.length);
    // Every place is above 0 (AUTOINCREMENT, and a row put back takes a
    // place one had).
    for (var after = 0; ;) {
      final rows = _db.select(query, [...shelves, after, page]);
      for (final r in rows) {
        yield (
          shelf: r['shelf'] as String,
          id: r['id'] as String,
          seq: r['seq'] as int,
          body: r['body'] as String,
        );
      }
      if (rows.length < page) return;
      after = rows.last['seq'] as int;
    }
  }

  /// Every record but those on [shelf], in the order kept: the shelves
  /// of few records, read whole, as a book opens, its entries read a
  /// page at a time beside them ([pagedOn]). Read through the index of
  /// `UNIQUE (shelf, id)` ([rowsButQuery]).
  List<StoredRow> rowsBut(String shelf) => [
    for (final r in _db.select(rowsButQuery, [shelf]))
      EncryptedDatabase._stored(r),
  ];

  /// How many records [shelf] holds.
  int countOn(String shelf) =>
      _db.select('SELECT count(*) AS n FROM rows WHERE shelf = ?', [
            shelf,
          ]).single['n']
          as int;

  /// The first and the last place in the order kept of any record, each
  /// found at its end of the primary key ([firstPlaceQuery],
  /// [lastPlaceQuery]); null when the store holds none.
  ({int first, int last})? ends() {
    final first = _db.select(firstPlaceQuery).single['seq'] as int?;
    if (first == null) return null;
    return (
      first: first,
      last: _db.select(lastPlaceQuery).single['seq'] as int,
    );
  }

  /// The records of [shelf] at places from [from] and before [before],
  /// in the order kept, read [page] at a time as they are gone through
  /// (through the primary key, as [kept]): what lets each go once read
  /// keeps only a page of them alive (WP4-L10, PRF-04).
  Iterable<StoredRow> pagedOn(
    String shelf, {
    int from = 0,
    int? before,
    int page = keptPage,
  }) sync* {
    for (var after = from - 1; ;) {
      final rows = _db.select(
        'SELECT * FROM rows WHERE +shelf = ? AND seq > ? AND seq < ? '
        'ORDER BY seq LIMIT ?',
        [shelf, after, before ?? _noPlace, page],
      );
      for (final r in rows) {
        yield EncryptedDatabase._stored(r);
      }
      if (rows.length < page) return;
      after = rows.last['seq'] as int;
    }
  }

  /// Above every place a record can have.
  static const _noPlace = 0x7FFFFFFFFFFFFFFF;

  /// Runs [work] on another worker isolate with this same connection,
  /// beside the work apart that asks: to read only, while that work
  /// writes nothing (SQLite serializes the two on the one connection).
  /// [work] must be sendable, as for [EncryptedDatabase.workApart].
  Future<T> beside<T>(Future<T> Function(ApartStore store) work) =>
      EncryptedDatabase._workApart(_db.handle.address, work, frozen: _frozen);

  /// `ok` when SQLite and SQLCipher find no damage, as
  /// [EncryptedDatabase.integrityCheck], read on the worker.
  String integrityCheck() => EncryptedDatabase._integrity(_db);

  /// The revision now.
  int get revision {
    final rows = _db.select('SELECT value FROM meta WHERE key = ?', [
      EncryptedDatabase._revision,
    ]);
    return rows.isEmpty ? 0 : rows.single['value'] as int;
  }

  /// Applies [changes] in one transaction, as [EncryptedDatabase.write].
  void write(List<RowChange> changes, {bool counts = true}) =>
      _writing((w) => changes.forEach(w.apply), counts);

  /// Posts the whole journal afresh in one transaction
  /// ([SqlPostingStore.begin]): [work] posts, handing each part to `add`
  /// as it is done, and answers the account tree with its result; [mark]
  /// is kept last. Nothing is changed when it throws.
  Future<T> post<T>(
    Future<PostedApart<T>> Function(void Function(FreshPostingStore) add)
    work, {
    required JournalMark mark,
  }) async {
    final fill = journal.begin();
    try {
      final posted = await work(fill.add);
      fill.finish(accounts: posted.accounts, mark: mark);
      return posted.result;
    } finally {
      fill.abandon();
    }
  }
}

/// What a work apart threw after a write of records it kept there
/// ([EncryptedDatabase.workApart]): [error] is thrown on as it was, once
/// the write is told.
final class _WroteThenFailed implements Exception {
  const _WroteThenFailed(this.error, this.stack);

  final Object error;
  final StackTrace stack;
}
