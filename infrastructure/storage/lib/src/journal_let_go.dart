import 'package:sqlite3/sqlite3.dart';

/// The tables of the journal of postings a version before D174 kept
/// beside the records, in the same file (decision D49, outside the
/// layout's version ladder). The app keeps no journal since (ADR-0014):
/// what one left is let go ([letGoJournal]). The postings first, the
/// account tree and the accounts' numbers last.
const oldJournalTables = [
  'posting',
  'intent_stream',
  'intent_index',
  'month_sum',
  'journal_owed',
  'account',
  'account_key',
];

/// The [meta] key noting that a journal was let go ([letGoJournal]) and
/// the room it took is still to be given back to the phone: kept until
/// the file is compacted, so a compaction that failed (a phone full, a
/// backup reading meanwhile) is tried again at the next opening.
const journalDroppedKey = 'journal.dropped';

/// The [meta] the journal kept: its mark (the rules and the records'
/// revision it was posted by), the last whole comparison, and
/// [journalDroppedKey].
const _journalMeta = "key LIKE 'journal.%'";

/// What [letGoJournal] did: whether it let a journal's rows or meta go
/// ([cleared]), and whether it gave the room back ([compacted]).
typedef JournalLetGo = ({bool cleared, bool compacted});

/// Whether [db] keeps anything of a journal of postings an earlier
/// version kept: any of its tables, even empty (a version before this one
/// made them at every opening), or any of its meta. Cheap whatever the
/// book's size.
bool journalKept(Database db) =>
    _tablesKept(db).isNotEmpty ||
    db.select('SELECT 1 FROM meta WHERE $_journalMeta LIMIT 1').isNotEmpty;

/// The journal's tables [db] has.
List<String> _tablesKept(Database db) {
  final names = {
    for (final r in db.select(
      "SELECT name FROM sqlite_master WHERE type = 'table'",
    ))
      r['name'] as String,
  };
  return [
    for (final table in oldJournalTables)
      if (names.contains(table)) table,
  ];
}

/// Lets go of the journal of postings an earlier version kept in [db], as
/// the app does since it keeps none (decision D174, ADR-0014).
///
/// First, in one transaction: every row of its tables and its meta, with
/// [journalDroppedKey] noted when there was any. Then, when [compact]
/// (no paged read under way, the file not being copied): its tables
/// dropped, and, when one was let go now or before, the file compacted
/// (`VACUUM`) and its write-ahead log cut back, so the phone gets the room
/// back, and the note let go. Nothing is done twice: run again, it finds
/// nothing.
///
/// A failure leaves the records as they were: a transaction is rolled
/// back whole, and a `VACUUM` that fails (SQLITE_FULL on a full phone)
/// changes nothing, the note kept for the next try. [beforeCompacting]
/// runs just before the `VACUUM`: tests make it throw as a full phone
/// would. Only with nothing else using the connection
/// (`EncryptedDatabase.letGoJournalApart`). An older version opening the
/// file after makes the tables again, empty and with no mark, and posts
/// the book afresh (D49), as it does with any file it opens.
JournalLetGo letGoJournal(
  Database db, {
  required bool compact,
  void Function() beforeCompacting = _nothingBefore,
}) {
  var tables = _tablesKept(db);
  final held =
      tables.any(
        (table) => db.select('SELECT 1 FROM $table LIMIT 1').isNotEmpty,
      ) ||
      db
          .select(
            'SELECT 1 FROM meta WHERE $_journalMeta '
            "AND key <> '$journalDroppedKey' LIMIT 1",
          )
          .isNotEmpty;
  if (held) {
    _inTransaction(db, () {
      for (final table in tables) {
        db.execute('DELETE FROM $table');
      }
      db.execute(
        'DELETE FROM meta WHERE $_journalMeta '
        "AND key <> '$journalDroppedKey'",
      );
      db.execute(
        "INSERT INTO meta (key, value) VALUES ('$journalDroppedKey', 1) "
        'ON CONFLICT (key) DO UPDATE SET value = excluded.value',
      );
    });
  }
  if (!compact) return (cleared: held, compacted: false);
  if (tables.isNotEmpty) {
    _inTransaction(db, () {
      for (final table in tables) {
        db.execute('DROP TABLE IF EXISTS $table');
      }
    });
    tables = const [];
  }
  final owed = db
      .select("SELECT 1 FROM meta WHERE key = '$journalDroppedKey'")
      .isNotEmpty;
  if (!owed) return (cleared: held, compacted: false);
  try {
    beforeCompacting();
    db.execute('VACUUM');
  } finally {
    // The log holds the whole file once compacted, or what a compaction
    // that failed wrote: cut back either way, as far as it can be.
    try {
      db.select('PRAGMA wal_checkpoint(TRUNCATE)');
    } on SqliteException {
      // Cut back at the next checkpoint.
    }
  }
  db.execute("DELETE FROM meta WHERE key = '$journalDroppedKey'");
  return (cleared: held, compacted: true);
}

/// Runs [work] on [db] in one transaction: all of it, or none when it
/// throws.
void _inTransaction(Database db, void Function() work) {
  db.execute('BEGIN IMMEDIATE');
  try {
    work();
    db.execute('COMMIT');
  } catch (_) {
    if (!db.autocommit) db.execute('ROLLBACK');
    rethrow;
  }
}

void _nothingBefore() {}
