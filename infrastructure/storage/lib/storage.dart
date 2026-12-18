/// The ledger's encrypted single-file store: records kept as rows of JSON
/// on shelves, written in transactions.
library;

// readPagedWith, triggersOf, settlePagedOf, connectionOf, keepOldJournal:
// tests only (review 153 R153-5; old_journal.dart).
export 'src/encrypted_database.dart'
    hide readPagedWith, triggersOf, settlePagedOf, connectionOf, keepOldJournal;
export 'src/no_space.dart';
export 'src/paged_read.dart' show PagedSnapshot, pagedReadAside, pagedReadPage;
export 'src/shelves_read.dart';
export 'src/storage_problem.dart';

// What a read or write of the file throws, as SQLite says it: told apart
// by [isNoSpace] and [EncryptedDatabase.damageIn].
export 'package:sqlite3/sqlite3.dart' show SqliteException;

export 'src/journal_let_go.dart' show JournalLetGo, journalDroppedKey;
