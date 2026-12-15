import 'package:flutter/foundation.dart' show Listenable;

import '../diagnostics/app_fault.dart';

/// A change of the keys refused, with [message] to tell the person: the
/// current password wrong, or a new one against the password rule.
final class KeyRefused implements AppFault {
  const KeyRefused(this.message);

  final String message;

  @override
  String toString() => 'KeyRefused';
}

/// The ledger's password, recovery code, backup passphrase and
/// fingerprint, as 安全 changes them: the part of the backup feature's
/// `BackupManager` the lock feature uses, kept here so that lock imports
/// no other feature (rule A2).
abstract interface class LedgerKeys {
  /// False for a ledger that opens without a password.
  bool get hasPassword;

  /// Told when the keys change: a password set, changed or the keys
  /// reset, so what reads [hasPassword] reads it again (R136-5).
  Listenable get keysChanged;

  /// Whether the password last typed to open the ledger is shorter or
  /// simpler than one set today may be: it keeps working, and the
  /// settings suggest changing it.
  bool get passwordBelowRule;

  /// The password rule, said under the fields where one is set.
  String get passwordRule;

  /// Why [password] cannot be set as the password, or null when it can:
  /// the vault's rule.
  String? refusePassword(String password);

  /// The backup passphrase rule, said under the field where it is set:
  /// stricter than [passwordRule], as anyone holding a backup can guess
  /// it offline.
  String get passphraseRule;

  /// Why [passphrase] cannot be set as the backup passphrase, or null
  /// when it can: the vault's passphrase rule.
  String? refusePassphrase(String passphrase);

  /// Gives a ledger without a password the password [next]. Throws
  /// [KeyRefused] for one against the rule.
  Future<void> setPassword(String next);

  /// Replaces the password; [current] must open the ledger. Throws
  /// [KeyRefused] for a wrong [current] or a [next] against the rule.
  /// Backups already taken keep opening as they did.
  Future<void> changePassword(String current, String next);

  /// Replaces the recovery code and returns the new one, to show once.
  /// It opens the ledger and the backups from now on; backups already
  /// taken still open with the old one. It is kept sealed, and shown
  /// again at the next unlock, until [recoverySeen] (review 141 MED-1).
  Future<String> newRecoveryCode();

  /// The person put away [code], which [newRecoveryCode] gave (存好了),
  /// while this opening of the ledger stayed open: it is not shown again.
  /// A code made since stays until it is put away too (review 143 LOW-2).
  Future<void> recoverySeen(String code);

  /// Whether backups open with a backup passphrase as well as the
  /// recovery code.
  bool get hasBackupPassphrase;

  /// Sets the backup passphrase, held to the passphrase rule.
  Future<void> setBackupPassphrase(String passphrase);

  /// Backups from now on open with the recovery code alone.
  Future<void> removeBackupPassphrase();

  /// Replaces every key of the ledger; [currentPassword] (null for a
  /// ledger without one) must open it. The app then opens the ledger
  /// afresh and shows the new recovery code.
  Future<void> resetKeys(String? currentPassword);

  /// Whether this phone can confirm a fingerprint or face, and the ledger
  /// has a password for it to stand in for.
  bool get canUseFingerprint;

  /// Whether the fingerprint opens the ledger.
  bool get fingerprintOn;

  /// Turns opening with the fingerprint [on] (the phone asks for it once)
  /// or off. False when the person turned the phone's prompt down:
  /// nothing changed and nothing is wrong.
  Future<bool> turnFingerprint({required bool on});

  /// Whether a recovery code has been shown on this phone, so exporting
  /// a backup need not replace it.
  bool get recoveryGiven;

  /// Closes the ledger once pending changes are kept, and returns to the
  /// lock screen.
  Future<void> lock();
}
