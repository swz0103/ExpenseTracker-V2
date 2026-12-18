/// Backup format v5 ([BackupHeader.current]): every record of the ledger
/// and the files kept beside it, chunked and sealed with the keyring's
/// backup key. Versions 3 to 5 are all read ([BackupHeader.readable]):
/// 3 carries the app password's slot, 4 leaves it out and splits a large
/// file over several chunks, and 5 adds the book's version and the
/// store's layout to the header.
library;

export 'src/ledger_backup/book_lineage.dart';
export 'src/ledger_backup/ledger_backup.dart';
export 'src/problems.dart' show BackupProblem, BackupException;
