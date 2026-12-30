import 'dart:io';

import '../../../core/diagnostics/error_log.dart';
import '../../../core/diagnostics/error_steps.dart';
import 'backup_names.dart' show BackupLeft, BackupPlace;
import 'outbox.dart';

/// What leaving the app writes its backups through
/// (`EncryptedBackupManager`).
abstract interface class LeavingCopies {
  /// Where a file to hand over is written until it is.
  Directory get exports;

  /// Whether the copy for Android's own backup is behind the ledger.
  Future<bool> cloudCopyDue();

  /// A backup into each of [places], from one read of the book, the
  /// photos where asked only named in it.
  Future<List<BackupLeft>> writeInto(List<BackupPlace> places);

  /// Takes [file], written without the photos in [exports], as the copy
  /// for Android's own backup.
  Future<void> placeCloudCopy(File file);

  /// Writes the copy for Android's own backup on its own, when due; true
  /// when it was written.
  Future<bool> keepCloudCopy();
}

/// What leaving the app keeps (`LifecycleServices.left`): the copy for
/// Android's own backup, with [cloud], when it is behind the ledger
/// ([LeavingCopies.cloudCopyDue]), and the backups [outbox]
/// leaves for the background job ([Outbox.prepare]), all from one read
/// of the book. Each was a read of its own before,
/// and the outbox's copy for Drive without the photos a third, the same
/// as the copy for Android's: for a large book, more than leaving waits
/// for. [beforeOutbox] runs before the outbox asks for its backups (the
/// settings the job is handed are written first).
///
/// A failure of either is recorded under its own step, and does not
/// keep the other from being written; true when one failed.
Future<bool> keepOnLeaving(
  LeavingCopies backups, {
  required bool cloud,
  Outbox? outbox,
  Future<void> Function()? beforeOutbox,
}) async {
  var failed = false;
  var due = false;
  try {
    due = cloud && await backups.cloudCopyDue();
  } on Object catch (error, stack) {
    ErrorLog.instance.record(ErrorSteps.cloudCopy, error, stack);
    failed = true;
  }
  if (outbox != null) {
    try {
      await beforeOutbox?.call();
      await outbox.prepare(
        write: (places) async {
          final withCopy = due;
          final files = await backups.writeInto([
            ...places,
            if (withCopy) (folder: backups.exports, withPhotos: false),
          ]);
          if (withCopy) {
            due = false;
            try {
              await backups.placeCloudCopy(files.last.file);
            } on Object catch (error, stack) {
              ErrorLog.instance.record(ErrorSteps.cloudCopy, error, stack);
              failed = true;
            }
          }
          return files.sublist(0, places.length);
        },
      );
    } on Object catch (error, stack) {
      ErrorLog.instance.record(ErrorSteps.backgroundBackup, error, stack);
      failed = true;
    }
  }
  // Nothing for the outbox to write, or its write failed: on its own.
  if (!due) return failed;
  try {
    await backups.keepCloudCopy();
  } on Object catch (error, stack) {
    ErrorLog.instance.record(ErrorSteps.cloudCopy, error, stack);
    failed = true;
  }
  return failed;
}
