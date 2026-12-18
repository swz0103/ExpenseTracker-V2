import 'dart:io';
import 'dart:math';

import 'sync_folder.dart';

/// Writes [bytes] as [file], whole or not at all: written beside, as
/// `<name>.<n>.new` with a new random `n` each time (so two writers never
/// share a copy), flushed to the disk (fsync), renamed over, then the
/// folder flushed too where the platform allows ([syncFolder]). A stop
/// part way leaves the old file whole, never half a new one, and at worst
/// the copy beside, which [clearReplaceLeftovers] takes away. A write or
/// rename that fails takes its copy away and throws. The folder must be
/// there.
Future<void> replaceFile(File file, List<int> bytes) async {
  final next = File('${file.path}.${_random.nextInt(1 << 30)}.new');
  try {
    await next.writeAsBytes(bytes, flush: true);
    await next.rename(file.path);
  } on Object {
    try {
      if (await next.exists()) await next.delete();
    } on FileSystemException {
      // Left for the sweep at the next start.
    }
    rethrow;
  }
  // Whole either way: the old file or the new one after a power cut.
  syncFolder(file.parent);
}

final _random = Random.secure();

/// The names of the files [name] may be a copy beside of: none when it
/// is not one; else the name before `.new` (as the Android side's
/// fixed-name writers leave, InboxWriter.kt) and, when that ends in
/// `.<n>`, the name before that ([replaceFile]; BackupWorker.kt numbers
/// its copies by the time).
List<String> _replaced(String name) {
  if (!name.endsWith(_new)) return const [];
  final bare = name.substring(0, name.length - _new.length);
  final numbered = _numbered.firstMatch(bare)?.group(1);
  return [if (bare.isNotEmpty) bare, ?numbered];
}

const _new = '.new';
final _numbered = RegExp(r'^(.+)\.\d+$');

/// Deletes the files in [folder] a stop part way through a write beside
/// left: the copies beside a name that [kept] holds. With [olderThan],
/// only copies last written longer ago than that before [now] (the clock
/// by default), so the write of another process still under way, such as
/// a background job's, is left to finish. Folders are never touched, nor
/// anything else in [folder]. A folder that is not there has none. Every
/// failure goes to [failed] (an unreadable folder, a copy that would not
/// go); the rest are still cleared. Returns the names deleted.
Future<List<String>> clearReplaceLeftovers(
  Directory folder,
  bool Function(String kept) kept, {
  Duration? olderThan,
  DateTime? now,
  void Function(Object error, StackTrace stack)? failed,
}) async {
  final deleted = <String>[];
  final at = now ?? DateTime.now();
  try {
    if (!await folder.exists()) return deleted;
    await for (final entry in folder.list(followLinks: false)) {
      if (entry is! File) continue;
      final name = entry.uri.pathSegments.last;
      if (!_replaced(name).any(kept)) continue;
      try {
        if (olderThan != null &&
            at.difference((await entry.stat()).modified) <= olderThan) {
          continue;
        }
        await entry.delete();
        deleted.add(name);
      } on FileSystemException catch (error, stack) {
        // Gone already, or not ours to take: tried at the next start.
        failed?.call(error, stack);
      }
    }
  } on FileSystemException catch (error, stack) {
    failed?.call(error, stack);
  }
  return deleted;
}
