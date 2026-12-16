import 'package:design/recovery_code.dart';
import 'package:flutter/widgets.dart';

/// Shows [code], a recovery code just made in place of the one before
/// (`BackupManager.newRecoveryCode`), saying [why] (the panel's own reason
/// when null). The old code no longer opens the ledger, so the new one is
/// kept sealed until the person has put the panel away (存好了), told by
/// [seen] with the code, which lets it go only while the ledger stays
/// open, and only that code, not one made since (review 143 LOW-2); a
/// lock that takes the panel away, or a screen gone before it was shown,
/// leaves it for the next unlock to show (review 141 MED-1).
Future<void> showNewRecoveryCode(
  BuildContext context,
  String code, {
  required Future<void> Function(String code) seen,
  String? why,
}) async {
  if (!context.mounted) return;
  await showRecoveryCode(context, code, why: why);
  await seen(code);
}
