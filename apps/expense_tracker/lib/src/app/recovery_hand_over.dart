import 'package:design/recovery_code.dart';
import 'package:flutter/widgets.dart';

import '../core/messages/key_messages.dart';
import '../core/platform/startup.dart';
import '../features/backup/model/old_key_backups.dart';
import '../features/backup/ui/old_key_backups_offer.dart';
import 'lifecycle_services.dart';

/// Shows the recovery code an opening of the ledger was given
/// ([Startup.takeRecoveryCode]): one just made, or one not seen before the
/// ledger last locked. Its sealed copy goes only once the person has put
/// the panel away (存好了) while this opening is [still] open; a lock that
/// takes the panel away leaves it for the next unlock.
///
/// After a reset of the keys ([reset]): the backup waiting for the
/// background job goes first (the app's own queue), and after the code
/// the backups and kept databases still sealed with the old keys are
/// offered to be taken away, in each place that has a new one by then.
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
      OldKeyBackups.before(
        startup.keysResetAt,
        backups: services.backupManager,
        drive: services.drive,
        phone: services.phone,
      ),
    );
  }
}
