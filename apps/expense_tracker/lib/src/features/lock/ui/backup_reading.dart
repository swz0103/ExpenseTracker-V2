import 'dart:io';

import '../../backup/model/drive_backup.dart';
import '../../../core/diagnostics/error_log.dart';
import '../../../core/diagnostics/error_steps.dart';
import '../../../core/messages/key_failures.dart';
import '../../../core/platform/app_files.dart';
import '../../../core/platform/ledger_folder.dart';
import '../../../core/platform/startup_state.dart';
import '../../../../design_system/display/amount.dart' show megabytes;
import '../../../../design_system/display/date.dart';

/// What the lock screen reads of a backup chosen to restore, apart from
/// the screen itself: what the file says of itself, and a backup on
/// Google Drive brought into the cache.

/// When the backup at [path] was taken, how many records it holds and
/// what opens it (`about`), and its header (`facts`), before any key. A
/// file that is not a backup is said so, with no facts, and kept for the
/// log.
Future<({String about, BackupFacts? facts})> readBackupAbout(
  LedgerFolder folder,
  String path,
) async {
  try {
    final header = await folder.peek(path);
    return (about: describeBackup(header), facts: header);
  } on Object catch (error) {
    ErrorLog.instance.record(ErrorSteps.backupHeader, error);
    return (about: '這個檔案不是記帳本的備份', facts: null);
  }
}

/// A backup on Drive as the chooser names it: when saved, and its size.
String driveBackupLabel(DriveFile file) => [
  formatYMdHm(file.modified.toLocal()),
  if (file.size > 0) megabytes(file.size),
].join(' · ');

/// Downloads [chosen] from [drive] into [cache] as the restore copy, and
/// returns where it is.
Future<String> downloadDriveBackup(
  DriveBackup drive,
  DriveFile chosen,
  Directory cache,
) async {
  final into = File('${cache.path}/${AppFiles.restoreCopy}');
  await drive.download(chosen.id, into, size: chosen.size);
  return into.path;
}
