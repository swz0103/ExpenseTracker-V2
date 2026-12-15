import 'package:design/recovery_code.dart';
import 'package:flutter/widgets.dart';

import '../core/messages/key_messages.dart';
import '../core/platform/startup.dart';
import '../features/backup/model/encrypted_backup_manager.dart';
import '../features/backup/model/old_key_backups.dart';
import '../features/backup/ui/old_key_backups_offer.dart';
import 'lifecycle_services.dart';

/// Shows the recovery code an opening of the ledger was given
/// ([Startup.takeRecoveryCode]): one just made, or one not seen before the
/// ledger last locked. Its sealed copy goes only once the person has put
/// the panel away (存好了) while this opening is [still] open; a lock that
/// takes the panel away leaves it for the next unlock (review 135 MED-1).
///
/// After a reset of the keys ([reset]): the backup waiting for the
/// background job goes first (the app's own queue), and after the code
/// the backups and kept databases still sealed with the old keys are
/// offered to be taken away (D15).
Future<void> giveRecoveryCode(
  BuildContext context, {
  required String code,
  required bool reset,
  required Startup startup,
  required LifecycleServices services,
  required bool Function() still,
}) async {
  if (reset) await services.emptyOutbox();
  if (!context.mounted) return;
  await switch ((reset, startup.passwordless)) {
    (true, _) => showRecoveryCode(context, code, why: KeyWords.resetDone),
    (false, true) => showRecoveryCode(
      context,
      code,
      why: KeyWords.codeForNewPhone,
    ),
    (false, false) => showRecoveryCode(context, code),
  };
  if (!still()) return;
  await startup.recoverySeen(code);
  if (reset && context.mounted) {
    await offerToRemoveOldKeyBackups(
      context,
      _oldKeyBackups(services, startup.keysResetAt),
    );
  }
}

/// The backups and kept databases sealed with the keys before a reset at
/// [resetAt]: on Drive, on the phone, in the folder chosen for backups
/// (those written before the reset) and the damaged or old-format copies
/// beside the ledger.
OldKeyBackups _oldKeyBackups(LifecycleServices services, DateTime? resetAt) {
  final drive = services.drive;
  final phone = services.phone;
  final backups = services.backupManager;
  return OldKeyBackups(
    epoch: backups.backupEpoch,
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
}
