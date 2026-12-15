import 'package:design/recovery_code.dart';
import 'package:flutter/widgets.dart';

/// Shows [code], a recovery code just made in place of the one before
/// (`BackupManager.newRecoveryCode`), saying [why] (the panel's own reason
/// when null). The old code no longer opens the ledger, so the new one is
/// kept sealed until the person has put the panel away (存好了), told by
/// [seen], which lets it go only while the ledger stays open; a lock that
/// takes the panel away, or a screen gone before it was shown, leaves it
/// for the next unlock to show (review 141 MED-1).
Future<void> showNewRecoveryCode(
  BuildContext context,
  String code, {
  required Future<void> Function() seen,
  String? why,
}) async {
  if (!context.mounted) return;
  await (why == null
      ? showRecoveryCode(context, code)
      : showRecoveryCode(context, code, why: why));
  await seen();
}
