import 'dart:io';

import 'package:storage/storage.dart' show EncryptedDatabase;
import 'package:vault/backup_security.dart';
import 'package:vault/ledger_backup.dart';

import 'staged_photos.dart';

/// A backup on its way to be this phone's ledger (`Startup.restore`): the
/// keys it opens with, and what it puts in the ledger being made.
final class BackupRestoring {
  BackupRestoring._(this._file, this._keyring, {required this.byPassword});

  /// The backup at [path]. With [recovery] its secret is its recovery code
  /// or backup passphrase; otherwise the password a version 3 backup still
  /// carries, or the backup passphrase.
  static Future<BackupRestoring> of(
    String path, {
    required bool recovery,
  }) async {
    final file = File(path);
    final keyring = (await LedgerBackup.readHeader(file)).keyring;
    return BackupRestoring._(
      file,
      keyring,
      byPassword: !recovery && keyring.hasPassword,
    );
  }

  final File _file;
  final Keyring _keyring;

  /// Whether it opens with the password it still carries.
  final bool byPassword;

  /// What it had lost, found as it was read ([into]); null for nothing.
  BackupLoss? get lost => _loss.isNone ? null : _loss;
  late BackupLoss _loss;

  /// Its keys, opened with [secret]. One its keyring refuses is tried on
  /// the spare copy of its header, where the two differ: a damaged keyring
  /// must not pass for a wrong code.
  Future<UnlockedKeyring> open(KeyringCodec codec, String secret) async {
    Future<UnlockedKeyring> tried(Keyring keyring) => byPassword
        ? codec.unlockWithPassword(keyring, secret)
        : looksLikeRecoveryCode(secret) || !keyring.hasPassphrase
        ? codec.unlockWithRecovery(keyring, secret)
        : codec.unlockWithPassphrase(keyring, secret);
    try {
      return await tried(_keyring);
    } on KeyringException {
      final spare = await LedgerBackup.spareHeader(_file);
      if (spare == null) rethrow;
      return tried(spare.keyring);
    }
  }

  /// Puts its records in [staging] and its photos in [photos]. [check] is
  /// asked of each record, then [checkRestored] of the whole book.
  Future<void> into(
    EncryptedDatabase staging, {
    required UnlockedKeyring keys,
    required StagedPhotos photos,
    required bool salvage,
    void Function(String shelf, String id, String body)? check,
    void Function(EncryptedDatabase restored, {bool partly})? checkRestored,
  }) async {
    _loss = await LedgerBackup.restore(
      file: _file,
      keys: keys,
      into: staging,
      accept: check,
      onFile: photos.add,
      salvage: salvage,
    );
    checkRestored?.call(staging, partly: _loss.rows > 0);
  }
}
