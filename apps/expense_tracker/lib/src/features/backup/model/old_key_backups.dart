import 'dart:io';

import '../../../core/diagnostics/error_log.dart';
import '../../../core/diagnostics/error_steps.dart';
import 'drive_backup.dart';
import 'drive_sync.dart';
import 'encrypted_backup_manager.dart';
import 'phone_backup.dart';

/// The backups sealed with keys a reset has since replaced: their
/// headers carry the old keyring, which the old recovery code and
/// password still open. Found after a reset of the keys, listed with
/// their dates, and taken away only once the person confirms; in a place
/// only once it holds a backup sealed with the keys of now ([renew]).
final class OldKeyBackups {
  const OldKeyBackups({
    required this.epoch,
    required this.renew,
    required this.localBackups,
    this.driveFiles,
    this.trashOnDrive,
    this.folderBackups,
    this.deleteInFolder,
    this.keptDatabases,
    this.deleteDatabase,
  });

  /// The backups and kept databases sealed with the keys before a reset at
  /// [resetAt]: on Drive when linked, in the folder chosen on the phone
  /// (those written before the reset), those the app keeps, and the
  /// damaged or old-format copies beside the ledger.
  factory OldKeyBackups.before(
    DateTime? resetAt, {
    required EncryptedBackupManager backups,
    DriveSync? drive,
    PhoneBackup? phone,
  }) => OldKeyBackups(
    epoch: backups.backupEpoch,
    renew: (place) async => switch (place) {
      BackedUpTo.app => await backups.backUpIfDue(anyway: true) != null,
      BackedUpTo.folder => await phone?.backUpIfDue(anyway: true) ?? false,
      BackedUpTo.drive => await drive?.backUpIfDue(anyway: true) ?? false,
    },
    localBackups: backups.keptBackups,
    driveFiles: drive != null && drive.linked ? drive.backups : null,
    trashOnDrive: drive?.trash,
    folderBackups: phone != null && phone.on && resetAt != null
        ? () => phone.writtenBefore(
            resetAt,
            epoch: backups.backupEpoch,
            head: EncryptedBackupManager.head,
          )
        : null,
    deleteInFolder: phone?.remove,
    keptDatabases: backups.keptDatabases,
    deleteDatabase: backups.deleteKeptDatabase,
  );

  /// The backup key epoch backups are sealed with now: one of an earlier
  /// epoch was sealed before the reset.
  final int epoch;

  /// Writes a backup sealed with the keys of now to a place whose older
  /// ones are about to be offered, whether or not one is due: the day's or
  /// week's own may be days away, and until then the place would hold none
  /// at all. Whether it is there; without it nothing there is offered.
  final Future<bool> Function(BackedUpTo place) renew;

  /// The backups the app keeps on the phone (its weekly backups, the
  /// copies kept before a restore or an upgrade), each with the key epoch
  /// and the time its header names; one that cannot be read left out.
  final Future<List<(File, int epoch, DateTime at)>> Function() localBackups;

  /// This ledger's backups on Google Drive; none when Drive is not linked.
  final Future<List<DriveFile>> Function()? driveFiles;

  /// Moves a backup on Drive to its trash.
  final Future<void> Function(String id)? trashOnDrive;

  /// This ledger's backups in the folder chosen on the phone written
  /// before the reset (`PhoneBackup.writtenBefore`): the folder is the
  /// person's own, often copied by another app, so they are listed, never
  /// taken without asking. None when no folder is chosen.
  final Future<List<FolderFile>> Function()? folderBackups;

  /// Deletes a backup from the folder on the phone.
  final Future<void> Function(String id)? deleteInFolder;

  /// The databases kept beside the ledger, set aside as damaged or in the
  /// old format, with when each was last written: all made before the
  /// reset, so encrypted with the old keys.
  final List<(File, DateTime)> Function()? keptDatabases;

  /// Deletes one of [keptDatabases], with its log.
  final Future<void> Function(File file)? deleteDatabase;

  /// The old backups [listed] of [place], once that place holds one of the
  /// keys of now too (`renewed`, or one is written); none, and told so,
  /// while it does not. Listed again after one was written: it may have
  /// let older ones go.
  Future<({List<T> old, bool kept})> _renewed<T>(
    BackedUpTo place,
    Future<({List<T> old, bool renewed})> Function() listed,
  ) async {
    final there = await listed();
    if (there.old.isEmpty || there.renewed) {
      return (old: there.old, kept: false);
    }
    try {
      if (await renew(place)) return (old: (await listed()).old, kept: false);
    } on Object catch (error, stack) {
      ErrorLog.instance.record(ErrorSteps.oldKeyBackups, error, stack);
    }
    return (old: <T>[], kept: true);
  }

  /// The backups of earlier keys, on Drive and on the phone, in the places
  /// that hold a new one ([renew]). On Drive,
  /// every one not marked with the epoch of now ([DriveFile.epoch]): one
  /// sent before backups were marked was sent by an earlier version of
  /// the app, so before this reset; asked right after a reset, none is
  /// marked with a later epoch.
  /// Drive not answering leaves its list out ([OldKeyBackupsFound.driveUnreached]).
  Future<OldKeyBackupsFound> find() async {
    var drive = (old: const <DriveFile>[], kept: false);
    var unreached = false;
    if (driveFiles case final list?) {
      try {
        drive = await _renewed(BackedUpTo.drive, () async {
          final there = await list();
          // Drive keeps the mark as text: told by the one rule, as
          // the epoch of now or not marked with it.
          bool old(DriveFile file) =>
              sealedBefore(file.epoch == '$epoch' ? epoch : null, epoch);
          final found = [...there.where(old)];
          return (old: found, renewed: found.length < there.length);
        });
      } on Object catch (error, stack) {
        ErrorLog.instance.record(ErrorSteps.oldKeyBackups, error, stack);
        unreached = true;
      }
    }
    var folder = (old: const <FolderFile>[], kept: false);
    var folderUnreached = false;
    if (folderBackups case final list?) {
      try {
        folder = await _renewed(
          BackedUpTo.folder,
          () async => (old: await list(), renewed: false),
        );
      } on Object catch (error, stack) {
        ErrorLog.instance.record(ErrorSteps.oldKeyBackups, error, stack);
        folderUnreached = true;
      }
    }
    final local = await _renewed(BackedUpTo.app, () async {
      final there = await localBackups();
      final found = [
        for (final (file, sealed, at) in there)
          if (sealed < epoch) (file, at),
      ];
      return (old: found, renewed: found.length < there.length);
    });
    final databases = [...?keptDatabases?.call()]
      ..sort((a, b) => b.$2.compareTo(a.$2));
    return OldKeyBackupsFound(
      drive.old,
      local.old..sort((a, b) => b.$2.compareTo(a.$2)),
      folder: folder.old,
      databases: databases,
      driveUnreached: unreached,
      folderUnreached: folderUnreached,
      kept: {
        if (local.kept) BackedUpTo.app,
        if (folder.kept) BackedUpTo.folder,
        if (drive.kept) BackedUpTo.drive,
      },
    );
  }

  /// Takes [found] away: to the Drive trash, and off the phone. How many
  /// went; one that could not is noted and left.
  Future<int> remove(OldKeyBackupsFound found) async {
    var gone = 0;
    for (final file in found.drive) {
      try {
        await trashOnDrive?.call(file.id);
        gone++;
      } on Object catch (error, stack) {
        ErrorLog.instance.record(ErrorSteps.oldKeyBackups, error, stack);
      }
    }
    for (final (file, _) in found.local) {
      try {
        if (file.existsSync()) await file.delete();
        gone++;
      } on Object catch (error, stack) {
        ErrorLog.instance.record(ErrorSteps.oldKeyBackups, error, stack);
      }
    }
    for (final file in found.folder) {
      try {
        await deleteInFolder?.call(file.id);
        gone++;
      } on Object catch (error, stack) {
        ErrorLog.instance.record(ErrorSteps.oldKeyBackups, error, stack);
      }
    }
    for (final (file, _) in found.databases) {
      try {
        await deleteDatabase?.call(file);
        gone++;
      } on Object catch (error, stack) {
        ErrorLog.instance.record(ErrorSteps.oldKeyBackups, error, stack);
      }
    }
    return gone;
  }
}

/// A place backups of the book are kept in.
enum BackedUpTo {
  /// The app's own, on this phone.
  app,

  /// The folder chosen on the phone.
  folder,

  /// Google Drive.
  drive,
}

/// What [OldKeyBackups.find] found: newest first on each side.
final class OldKeyBackupsFound {
  const OldKeyBackupsFound(
    this.drive,
    this.local, {
    this.folder = const [],
    this.databases = const [],
    this.driveUnreached = false,
    this.folderUnreached = false,
    this.kept = const {},
  });

  final List<DriveFile> drive;

  /// The app's own backups on the phone.
  final List<(File, DateTime)> local;

  /// Backups in the folder chosen on the phone.
  final List<FolderFile> folder;

  /// Databases kept beside the ledger, damaged or in the old format.
  final List<(File, DateTime)> databases;

  /// Drive is linked but did not answer: its backups are not listed.
  final bool driveUnreached;

  /// The folder on the phone could not be read: its backups are not
  /// listed.
  final bool folderUnreached;

  /// The places whose old backups are not listed, as no backup sealed
  /// with the keys of now is there yet: they are the only ones.
  final Set<BackedUpTo> kept;

  bool get isEmpty =>
      drive.isEmpty && local.isEmpty && folder.isEmpty && databases.isEmpty;
}
