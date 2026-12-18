import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

/// Asks the disk to keep what [folder] lists (fsync on the folder), so a
/// file renamed into it a moment ago is still there after a power cut:
/// flushing a file keeps its bytes, but on ext4 or f2fs the new name is
/// the folder's, and without this the folder may come back from before
/// the rename, the old file in place. Best effort: false where the
/// platform offers no way (Windows, or a libc without these calls) or the
/// folder will not open or sync; the caller goes on either way, as the
/// rename itself has happened.
bool syncFolder(Directory folder) {
  final calls = _calls;
  if (calls == null) return false;
  return using((arena) {
    final fd = calls.open(folder.path.toNativeUtf8(allocator: arena), 0);
    if (fd < 0) return false;
    try {
      return calls.fsync(fd) == 0;
    } finally {
      calls.close(fd);
    }
  });
}

/// libc's `open`, `fsync` and `close`, looked up once; null where there
/// are none to use.
final _calls = _lookUp();

typedef _Calls = ({
  int Function(Pointer<Utf8> path, int flags) open,
  int Function(int fd) fsync,
  int Function(int fd) close,
});

_Calls? _lookUp() {
  if (!(Platform.isAndroid || Platform.isLinux || Platform.isMacOS)) {
    return null;
  }
  try {
    final libc = DynamicLibrary.process();
    return (
      // Read only (0 on all three): a folder opens only so.
      open: libc
          .lookupFunction<
            Int32 Function(Pointer<Utf8>, Int32),
            int Function(Pointer<Utf8>, int)
          >('open'),
      fsync: libc.lookupFunction<Int32 Function(Int32), int Function(int)>(
        'fsync',
      ),
      close: libc.lookupFunction<Int32 Function(Int32), int Function(int)>(
        'close',
      ),
    );
  } on ArgumentError {
    // A libc without them: folders are not synced, as on Windows.
    return null;
  }
}
