import 'package:domain/data_exchange.dart' show FileText;
import 'package:flutter/foundation.dart' show ChangeNotifier, Listenable;

import '../../../core/platform/ledger_keys.dart';

export '../../../core/platform/ledger_keys.dart' show KeyRefused, LedgerKeys;

/// The ledger's keys ([LedgerKeys]) and backups, for the settings screen. Only the
/// encrypted ledger has one; the preview has none.
abstract interface class BackupManager implements LedgerKeys {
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
