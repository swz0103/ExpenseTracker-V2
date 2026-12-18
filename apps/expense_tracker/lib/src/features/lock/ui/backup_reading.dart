import 'dart:io';

import '../../../core/diagnostics/error_log.dart';
import '../../../core/diagnostics/error_steps.dart';
import '../../../core/messages/key_failures.dart';
import '../../../core/messages/lock_messages.dart';
import '../../../core/platform/app_files.dart';
import '../../../core/platform/ledger_folder.dart';
import '../../../core/platform/startup_state.dart';

import 'package:design/display/amount.dart' show megabytes;
import 'package:design/display/date.dart';

/// What the lock screen reads of a backup chosen to restore, apart from
/// the screen itself: what the file says of itself, and a backup on
/// Google Drive brought into the cache.

/// When the backup at [path] was taken, how many records it holds and
/// what opens it (`about`), and its header (`facts`), before any key. A
/// file that is not a backup is said so, with no facts, and kept for the
/// log; a path typed where no file is says nothing here, the restore
/// saying it is not found.
Future<({String? about, BackupFacts? facts})> readBackupAbout(
  LedgerFolder folder,
  String path,
) async {
  if (!await File(path).exists()) return (about: null, facts: null);
  try {
    final header = await folder.peek(path);
    return (about: describeBackup(header), facts: header);
  } on Object catch (error, stack) {
    ErrorLog.instance.record(ErrorSteps.backupHeader, error, stack);
    return (about: LockWords.notABackup, facts: null);
  }
}

/// A backup on Drive as the chooser names it: when it was [modified],
/// and its [size] when known.
String driveBackupLabel(DateTime modified, int size) => [
  formatYMdHm(modified.toLocal()),
  if (size > 0) megabytes(size),
].join(' · ');

/// Has [write] write the restore copy into [cache] (a backup downloaded
/// from Drive), and returns where it is.
Future<String> writeRestoreCopy(
  Directory cache,
  Future<void> Function(File into) write,
) async {
  final into = File('${cache.path}/${AppFiles.restoreCopy}');
  await write(into);
  return into.path;
}
