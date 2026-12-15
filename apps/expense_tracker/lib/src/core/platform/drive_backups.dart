/// The backups on Google Drive as the lock screen and the settings see
/// them: a file there, why a request failed and what the person is told,
/// and the listing and download the lock screen restores from. Drive's
/// own client (`DriveBackup`) is the backup feature's; these sit here so
/// that lock imports no other feature (rule A2).
library;

import 'dart:io';

import '../diagnostics/app_fault.dart';
import '../messages/backup_messages.dart';
import '../messages/problem_messages.dart';

/// A backup kept on Google Drive.
final class DriveFile {
  const DriveFile(
    this.id,
    this.name,
    this.modified,
    this.size, {
    this.epoch,
    this.lineage,
  });

  final String id;
  final String name;
  final DateTime modified;

  /// Bytes; 0 when Google did not say.
  final int size;

  /// The backup key epoch it was sealed with, as marked when it went up
  /// (its digits, as Drive keeps them); null for one sent before backups
  /// were so marked.
  final String? epoch;

  /// The history of the book it holds, as marked when it went up
  /// (`DriveBackup.lineageProperty`); null for one sent before.
  final String? lineage;
}

/// Why talking to Google Drive stopped.
enum DriveProblem {
  /// The person closed Google's sign-in or did not allow access.
  notAllowed,

  /// Google did not answer, or the phone is offline.
  offline,

  /// Google's sign-in gave no answer at all within `DriveBackup.signInWait`
  /// (its screen closed without a word, or Android paused the app).
  noAnswer,

  /// Drive refused or failed the request.
  refused,
}

/// A Drive request that failed: [problem] says how, for the words a
/// screen shows (`driveNote`); [detail] is what the app can say of it for
/// the error log, never shown: Drive's status and its reason's code, a
/// field missing, the type of what failed; never Drive's own sentence,
/// which can name the account or a file.
final class DriveException implements AppFault {
  const DriveException(this.problem, [this.detail, this.status]);

  final DriveProblem problem;
  final String? detail;

  /// Drive's HTTP status, when it answered.
  final int? status;

  @override
  // Exception to error data: [detail] is what the app says of the
  // failure (see above), never Drive's own sentence.
  String toString() =>
      'DriveException(${problem.name}${detail == null ? '' : ', $detail'})';
}

/// The backups on Google Drive, as a backup is restored from them:
/// `DriveBackup`, through Google's sign-in.
abstract interface class DriveBackups {
  /// The backups in the folder, newest first.
  Future<List<DriveFile>> list();

  /// Downloads the backup [id] into [into]; [size], as the listing gives
  /// it, bounds what is taken.
  Future<void> download(String id, File into, {int? size});
}

/// What the person is told of [error], a Drive request that did not go
/// through, here or as a backup is restored: what to do, or that Drive
/// refused, its answer kept for the diagnostics rather than said (D84).
String driveNote(DriveException error) => switch (error.problem) {
  DriveProblem.notAllowed => BackupWords.driveNotAllowed,
  DriveProblem.offline => BackupWords.driveOffline,
  DriveProblem.noAnswer => BackupWords.driveNoAnswer,
  DriveProblem.refused => failureNote(BackupWords.driveRefused),
};
