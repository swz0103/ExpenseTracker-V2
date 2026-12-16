/// Why the ledger's store could not be opened, without the store itself:
/// for code that tells the problem but never opens a file (no dart:ffi).
library;

export 'src/storage_problem.dart';

// What a read or write of the file throws, for code that only tells it
// (the error log keeps its code): the platform-free library, no dart:ffi.
export 'package:sqlite3/common.dart' show SqliteException;
