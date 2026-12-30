import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import 'keyring.dart';

/// Seals files kept beside the ledger, such as receipt photos, with
/// AES-256-GCM under a key derived (HKDF-SHA256) from the database key
/// and a purpose. The database key changes only when the keys are reset
/// (`LedgerVault.resetKeys`), which seals the files again under the new
/// one; a restored backup brings back the key it was taken under, and a
/// restore that knows the keys it replaces seals the files it does not
/// carry again under the backup's (`LedgerVault.restore`).
///
/// A sealed file: the 6-byte magic, the 12-byte nonce, the ciphertext and
/// the 16-byte tag; the magic and the file's [name] are bound in as
/// associated data, so a file cannot be swapped for another one.
final class FileBox {
  FileBox._(this._key);

  static final _magic = ascii.encode('ETFB1\n');
  static final _cipher = AesGcm.with256bits();

  final SecretKey _key;

  /// The purpose receipt photos are sealed under, by the app as it keeps
  /// them and by the vault as a password change seals them again.
  static const receipts = 'receipts';

  /// The purpose the inbox's private key ([LedgerInbox.keyName]) is
  /// sealed under.
  static const inbox = 'inbox';

  /// The purpose the app's cache of daily closes is sealed under: which
  /// stocks a chart was opened for says what the ledger holds. Not sealed
  /// again on a reset of the keys: the app lets it go and fetches again.
  static const prices = 'prices';

  /// The purpose a new recovery code is sealed under until the person
  /// has seen it: a lock before it is shown keeps it for the next unlock.
  /// Sealed under the keys it opens, so it is of use
  /// only to one who holds them already.
  static const recovery = 'recovery';

  /// The box for files of [purpose], such as [receipts]. A box opens only
  /// what one of the same purpose sealed, so every side names it by these
  /// constants.
  static Future<FileBox> derive(UnlockedKeyring keys, String purpose) async {
    final key = await Hkdf(hmac: Hmac.sha256(), outputLength: 32).deriveKey(
      secretKey: SecretKey(keys.databaseKey),
      nonce: utf8.encode('ExpenseTracker file box'),
      info: utf8.encode(purpose),
    );
    return FileBox._(key);
  }

  List<int> _aad(String name) => [..._magic, ...utf8.encode(name)];

  Future<Uint8List> seal(String name, List<int> plain) async {
    final box = await _cipher.encrypt(plain, secretKey: _key, aad: _aad(name));
    return Uint8List.fromList([
      ..._magic,
      ...box.nonce,
      ...box.cipherText,
      ...box.mac.bytes,
    ]);
  }

  /// Whether [bytes] start as a sealed file does.
  static bool sealed(List<int> bytes) {
    if (bytes.length < _magic.length) return false;
    for (var i = 0; i < _magic.length; i++) {
      if (bytes[i] != _magic[i]) return false;
    }
    return true;
  }

  /// Whether [sealed] is the file [name] whole, sealed with this box;
  /// found out on a worker, so the screen keeps moving.
  Future<bool> opens(String name, List<int> sealed) async {
    final key = await _key.extractBytes();
    return Isolate.run(() async {
      try {
        await FileBox._(SecretKey(key)).open(name, sealed);
        return true;
      } on SecretBoxAuthenticationError {
        return false;
      } on FormatException {
        return false;
      }
    });
  }

  /// The plain bytes; throws [SecretBoxAuthenticationError] when [sealed]
  /// was changed or belongs to another name or ledger.
  Future<Uint8List> open(String name, List<int> sealed) async {
    if (sealed.length < _magic.length + 28 || !FileBox.sealed(sealed)) {
      throw const FormatException('Not a sealed file.');
    }
    final body = sealed.sublist(_magic.length);
    final plain = await _cipher.decrypt(
      SecretBox(
        body.sublist(12, body.length - 16),
        nonce: body.sublist(0, 12),
        mac: Mac(body.sublist(body.length - 16)),
      ),
      secretKey: _key,
      aad: _aad(name),
    );
    return Uint8List.fromList(plain);
  }
}
