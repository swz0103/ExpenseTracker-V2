/// Files replaced whole: written beside under a new name, flushed to the
/// disk, then renamed over, so a reader never sees half of one; and the
/// copies a stop part way leaves, cleared at the next start. For the app
/// and the vault alike, with no database (dart:ffi only for libc's
/// `fsync` of a folder, [syncFolder]).
library;

export 'src/replace_file.dart';
export 'src/sync_folder.dart';
