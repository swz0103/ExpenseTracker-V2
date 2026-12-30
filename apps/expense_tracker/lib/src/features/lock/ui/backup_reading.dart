import 'dart:io';

import 'package:design/dialogs.dart' show confirm;
import 'package:flutter/widgets.dart' show BuildContext;

import '../../../core/diagnostics/error_log.dart';
import '../../../core/diagnostics/error_steps.dart';
import '../../../core/messages/key_failures.dart';
import '../../../core/messages/key_messages.dart';
import '../../../core/messages/lock_messages.dart';
import '../../../core/messages/problem_messages.dart';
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

/// The backup [pick] has the person choose; without one, none chosen, or
/// why it could not be read (`problem`). A file over the largest backup is
/// said as too large; anything else is kept in the log, and said as a file
/// that could not be read.
Future<({String? path, String? problem})> pickBackupFile(
  Future<String?> Function() pick,
) async {
  try {
    return (path: await pick(), problem: null);
  } on Object catch (error, stack) {
    final words = describeUnlockFailure(error, recovery: false);
    const what = LockWords.notPicked;
    if (words == null) ErrorLog.instance.record(what, error, stack);
    return (path: null, problem: words ?? problemNote(what, error));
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

/// Has [restore] restore a backup; one [chosen] here that opens but is
/// damaged inside is restored without what is lost, once [ask] says so.
Future<void> restoreAskingForTheRest(
  Future<void> Function({required bool salvage}) restore, {
  required bool chosen,
  required Future<bool> Function() ask,
}) async {
  try {
    await restore(salvage: false);
  } on Object catch (error, stack) {
    if (!chosen || !isDamagedInside(error)) rethrow;
    ErrorLog.instance.record(ErrorSteps.restore, error, stack);
    if (!await ask()) rethrow;
    await restore(salvage: true);
  }
}

/// Asks whether to restore the rest of a damaged backup.
Future<bool> restoreTheRest(BuildContext context) => confirm(
  context,
  KeyWords.damagedBackup,
  KeyWords.restoreTheRest,
  body: KeyWords.damagedBackupBody,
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
