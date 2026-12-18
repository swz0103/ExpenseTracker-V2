// Where there is no dart:ffi (the web preview), folders are not synced.
export 'sync_folder_none.dart' if (dart.library.ffi) 'sync_folder_ffi.dart';
