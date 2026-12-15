import 'package:domain/data_exchange.dart' show FileText;
import 'package:flutter/foundation.dart' show ChangeNotifier, Listenable;

import '../../../core/diagnostics/app_fault.dart';

/// A change of the keys refused, with [message] to tell the person: the
/// current password wrong, or a new one against the password rule.
final class KeyRefused implements AppFault {
  const KeyRefused(this.message);

  final String message;

  @override
  String toString() => 'KeyRefused';
}

/// The ledger's keys and backups, for the settings screen. Only the
/// encrypted ledger has one; the preview has none.
abstract interface class BackupManager {
  /// Writes a backup and lets the person keep a copy outside the app, such
  /// as in Downloads or on Google Drive. False when they cancel.
  Future<bool> exportBackup();

  /// Saves [text] as a file named [name] outside the app, as
  /// [exportBackup] does. False when the person cancels.
  Future<bool> exportFile(String name, String text);

  /// When the copy Android's own backup takes to the person's Google
  /// account was last written; null before the first.
  DateTime? get cloudCopyAt;

  /// When Android last took that copy to the person's Google account
  /// (LedgerBackupAgent.kt writes it down); null before the first. Android
  /// does it about once a day, while the phone charges on Wi-Fi, and only
  /// with backup turned on in the phone's settings.
  DateTime? get googleTakenAt;

  /// Saves [bytes] as a file named [name] outside the app, as
  /// [exportFile] does. False when the person cancels.
  Future<bool> exportBytes(String name, List<int> bytes);

  /// Lets the person choose a text file, such as a CSV to import, and
  /// returns its text as `readFileText` reads it (UTF-8 or Big5), or that
  /// it cannot be read; null when they cancel or there is no file picker.
  Future<FileText?> readFile();

  /// When a backup was last handed over by hand ([exportBackup]); null
  /// before the first.
  DateTime? get exportedAt;

  /// How many backups the app keeps on the phone, and their size in
  /// bytes: each lineage's latest is never let go, so they grow with
  /// each restore (review 134 #5); null where there are none to count,
  /// or they cannot be (review 137 #5).
  Future<({int count, int bytes})?> ownBackups();

  /// Told once a backup the app keeps on the phone was written and those
  /// it no longer keeps let go (the weekly one, made as a book is opened
  /// or unlocked again), so what shows [ownBackups] counts again (review
  /// 142 LOW-7).
  Listenable get ownBackupsChanged;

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

  /// Keeps a backup of this ledger with its photos in the app's backup
  /// folder, then closes it and opens the lock screen on restoring
  /// another backup in its place. Returns where the backup was kept.
  Future<String> restoreAnother();
}

/// A [BackupManager] that saves no file, as the preview's: 匯入與匯出 is
/// then given no files ([filesOf]).
abstract interface class KeepsNoFiles implements BackupManager {}

/// Where 匯入與匯出 reads and saves files with [manager]: none for one
/// that keeps no file, so an export is copied and an import pasted,
/// rather than an export that silently does nothing (review 105, R105-4).
BackupManager? filesOf(BackupManager? manager) =>
    manager is KeepsNoFiles ? null : manager;

/// A [BackupManager.keysChanged]: told by its manager once a change of
/// the keys is done.
final class KeysChanged extends ChangeNotifier {
  void changed() => notifyListeners();
}

/// A [BackupManager.ownBackupsChanged]: told by its manager once its own
/// backups changed.
final class BackupsChanged extends ChangeNotifier {
  void changed() => notifyListeners();
}
