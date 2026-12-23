import 'package:vault/ledger_backup.dart' show LedgerBackup;

import '../../features/backup/model/drive_backup.dart';
import 'google_adapter.dart';

/// An access token for the app's own files on Google Drive; null when the
/// person did not allow it, or, without [interactive], has not yet.
Future<String?> androidDriveToken({required bool interactive}) =>
    androidGoogleToken('driveToken', interactive: interactive);

/// Backups on Google Drive through the phone's Google account.
DriveBackup androidDrive() => DriveBackup(
  const IoDriveHttp(saveLimit: LedgerBackup.maxBackupBytes),
  token: androidDriveToken,
  forget: androidClearGoogleToken,
);
