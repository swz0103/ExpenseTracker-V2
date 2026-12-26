import 'dart:io';

import 'package:design/dialogs.dart' show confirm;
import 'package:flutter/widgets.dart' show BuildContext;

import '../../../core/diagnostics/error_log.dart';
import '../../../core/diagnostics/error_steps.dart';
import '../../../core/messages/key_failures.dart';
import '../../../core/messages/key_messages.dart';
import '../../../core/messages/lock_messages.dart';
import '../../../core/platform/app_files.dart';
import '../../../core/platform/ledger_folder.dart';
import '../../../core/platform/startup_state.dart';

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

/// Asks before [backup] takes the place of [current], this phone's own
/// ledger, when it holds less; both are shown.
Future<bool> replaceWithOlder(
  BuildContext context,
  BackupFacts backup,
  BackupFacts current,
) => confirm(
  context,
  KeyWords.olderBackup,
  KeyWords.restoreAnyway,
  danger: true,
  body: olderBackupWarning,
  facts: backupsCompared(backup, current),
);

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
