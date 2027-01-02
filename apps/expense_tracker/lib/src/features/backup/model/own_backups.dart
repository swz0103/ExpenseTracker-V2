import 'dart:io';

import '../../../core/diagnostics/error_log.dart';
import '../../../core/diagnostics/error_steps.dart';
import '../../../core/platform/startup_state.dart' show BackupFacts;
import 'backup_keeping.dart' show KeptBackup;

/// What each of [files], the app's own backups, says it holds and when it
/// was taken, read by [headerOf]; those of another book than [ledger], as
/// of one started or restored in its place, are left out. One that cannot
/// be read, noted, holds no revision: no backup to wait for, and never let
/// go.
Future<List<KeptBackup<File>>> readBackups(
  List<File> files,
  Future<BackupFacts> Function(File file) headerOf, {
  required String ledger,
}) async {
  final read = <KeptBackup<File>>[];
  for (final file in files) {
    try {
      final header = await headerOf(file);
      if (header.keyring.id != ledger) continue;
      read.add((
        item: file,
        revision: header.revision,
        at: header.createdAt,
        lineage: header.lineage,
      ));
    } on Object catch (error, stack) {
      ErrorLog.instance.record(ErrorSteps.backupHeader, error, stack);
      read.add((
        item: file,
        revision: null,
        at: file.lastModifiedSync(),
        lineage: null,
      ));
    }
  }
  return read;
}

/// How many files of [folders] (each a folder and the end of the names
/// of the files counted in it) there are, and their size in bytes, read
/// without holding up the screen; a folder not there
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
