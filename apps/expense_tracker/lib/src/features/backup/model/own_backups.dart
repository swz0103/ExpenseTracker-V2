import 'dart:io';

import '../../../core/diagnostics/error_log.dart';
import '../../../core/diagnostics/error_steps.dart';

/// How many files of [folders] (each a folder and the end of the names
/// of the files counted in it) there are, and their size in bytes, read
/// without holding up the screen (review 137 #5); a folder not there
/// counts none. Null when a folder cannot be read, noted.
Future<({int count, int bytes})?> countFiles(
  List<(Directory, String)> folders,
) async {
  var count = 0;
  var bytes = 0;
  try {
    for (final (folder, end) in folders) {
      if (!await folder.exists()) continue;
      await for (final entity in folder.list()) {
        if (entity is! File || !entity.path.endsWith(end)) continue;
        try {
          bytes += await entity.length();
          count++;
        } on FileSystemException catch (error, stack) {
          // Gone since it was listed, or unreadable: not counted.
          ErrorLog.instance.record(ErrorSteps.backupHeader, error, stack);
        }
      }
    }
  } on Object catch (error, stack) {
    ErrorLog.instance.record(ErrorSteps.backupHeader, error, stack);
    return null;
  }
  return (count: count, bytes: bytes);
}
