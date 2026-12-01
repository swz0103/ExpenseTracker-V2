import 'dart:io';

import 'package:flutter/services.dart' show PlatformException;
import 'package:vault/ledger_backup.dart'
    show BackupException, BackupProblem, LedgerBackup;

import '../../core/platform/errands.dart';
import 'platform_channel.dart';

/// The app's private folder on Android, which no other app can read.
Future<Directory> androidFilesDirectory() async {
  final path = await platformChannel.invokeMethod<String>('filesDir');
  if (path == null) throw StateError('No files folder.');
  return Directory(path);
}

/// The app's cache folder on Android, where the camera, the photo picker
/// and the file picker leave their copies.
Future<Directory> androidCacheDirectory() async {
  final path = await platformChannel.invokeMethod<String>('cacheDir');
  if (path == null) throw StateError('No cache folder.');
  return Directory(path);
}

/// Lets the person save a copy of the file at [path], named [name],
/// wherever they choose (Downloads, Google Drive, ...). False when they
/// cancel.
Future<bool> androidExportFile(String path, String name) async {
  // The save dialog is a trip out of the app.
  final saved = await Errands.run(
    () => platformChannel.invokeMethod<bool>('exportFile', {
      'path': path,
      'name': name,
    }),
  );
  return saved ?? false;
}

/// Hides the app from screenshots, recordings and the recent-apps preview
/// while [on] (Android's `FLAG_SECURE`).
Future<void> androidSecureScreen(bool on) =>
    platformChannel.invokeMethod<void>('secureScreen', {'on': on});

/// Whether the phone itself keeps the app's screen out of the recent
/// apps list (Android 13 and later), so the app needs no cover of its own.
Future<bool> androidHidesRecents() async =>
    await platformChannel.invokeMethod<bool>('hidesRecents') ?? false;

/// The most bytes of a chosen file copied for the app to read: the
/// largest backup it takes. A larger one is refused before it fills the
/// phone (review 56).
const pickFileMaxBytes = LedgerBackup.maxBackupBytes;

/// Lets the person choose a file and returns a copy the app can read, or
/// null when they cancel. A file over [pickFileMaxBytes] is not copied:
/// [BackupException] with [BackupProblem.tooLarge], which
/// `describeUnlockFailure` words.
Future<String?> androidPickFile() async {
  try {
    // The file chooser is a trip out of the app.
    return await Errands.run(
      () => platformChannel.invokeMethod<String>('pickFile', {
        'maxBytes': pickFileMaxBytes,
      }),
    );
  } on PlatformException catch (e) {
    if (e.code == 'too-large') {
      throw const BackupException(BackupProblem.tooLarge);
    }
    rethrow;
  }
}
