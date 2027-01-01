import 'dart:io';

import 'package:flutter/services.dart' show PlatformException;
import 'package:vault/ledger_backup.dart'
    show BackupException, BackupProblem, LedgerBackup;

import '../../core/platform/errands.dart';
import '../../core/platform/picked_file.dart';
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

/// The most bytes of a chosen backup copied in to be restored: the
/// largest backup the app takes. A larger one is refused before it fills
/// the phone.
const restorePickMaxBytes = LedgerBackup.maxBackupBytes;

/// The most bytes of a chosen file copied in to be imported. The import
/// reads the whole file into memory, so this is far below a backup's: a
/// year of bank or e-invoice CSV is well under 1 MB.
const importPickMaxBytes = 20 * 1024 * 1024;

/// Lets the person choose a backup to restore: [androidPickFile] with
/// [restorePickMaxBytes]. A larger file is [BackupException] with
/// [BackupProblem.tooLarge], which `describeUnlockFailure` words.
Future<String?> androidPickBackup() async {
  try {
    return await androidPickFile(maxBytes: restorePickMaxBytes);
  } on PickedFileTooLarge {
    throw const BackupException(BackupProblem.tooLarge);
  }
}

/// Lets the person choose a file to import: [androidPickFile] with
/// [importPickMaxBytes].
Future<String?> androidPickImportFile() =>
    androidPickFile(maxBytes: importPickMaxBytes);

/// Lets the person choose a file and returns a copy the app can read, or
/// null when they cancel. A file over [maxBytes] is not copied:
/// [PickedFileTooLarge].
Future<String?> androidPickFile({required int maxBytes}) =>
    _picked(maxBytes, () {
      return platformChannel.invokeMethod<String>('pickFile', {
        'maxBytes': maxBytes,
      });
    });

/// Lets the person choose several files at once, such as a year's
/// statements, and returns each one's name and a copy the app can read, or
/// null when they cancel. None is kept when one is over
/// [importPickMaxBytes]: [PickedFileTooLarge].
Future<List<PickedCopy>?> androidPickFiles() async {
  final chosen = await _picked(importPickMaxBytes, () {
    return platformChannel.invokeListMethod<Map<Object?, Object?>>(
      'pickFiles',
      {'maxBytes': importPickMaxBytes},
    );
  });
  return chosen == null
      ? null
      : [
          for (final file in chosen)
            (name: '${file['name'] ?? ''}', path: '${file['path']}'),
        ];
}

Future<T?> _picked<T>(int maxBytes, Future<T?> Function() ask) async {
  try {
    // The file chooser is a trip out of the app.
    return await Errands.run(ask);
  } on PlatformException catch (e) {
    if (e.code == 'too-large') throw PickedFileTooLarge(maxBytes);
    rethrow;
  }
}
