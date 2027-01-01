import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show md5, sha256, sha384, sha512;

import 'aes.dart';
import 'pdf_values.dart';

/// The password does not open the file, or there was none and it needs one.
final class WrongPassword implements Exception {
  const WrongPassword();
}

/// What a PDF's bytes are locked with.
enum _Cipher { none, rc4, aes }

/// What a PDF locked with a password is opened with, in every way PDFs
/// are (PDF 2.0 §7.6): RC4 with 40 to 128 bits, AES with 128 and with 256.
/// The app only opens one, and never locks anything this way.
final class PdfLock {
  const PdfLock._(this._key, this._cipher, {this._ownKeys = true});

  /// Opens the lock [how] tells of with [password]; [fileId] is the file's
  /// own mark. Throws a [WrongPassword] when it stays shut, and a
  /// [FormatException] for a lock of another kind.
  factory PdfLock.open(PdfDict how, String password, List<int> fileId) {
    final version = how['V'];
    final cipher = switch (version) {
      1 || 2 => _Cipher.rc4,
      4 || 5 => _filterOf(how),
      _ => throw _another,
    };
    return switch ((version, how['R'])) {
      (5, final int edition && (5 || 6)) => PdfLock._(
        _longKey(how, password, edition),
        cipher,
        ownKeys: false,
      ),
      (!= 5, final int edition && (2 || 3 || 4)) => PdfLock._(
        _shortKey(how, password, fileId, edition),
        cipher,
      ),
      _ => throw _another,
    };
  }

  static const _another = FormatException('a PDF locked in another way');

  final List<int> _key;
  final _Cipher _cipher;

  /// Whether each object has a key of its own, made from [_key].
  final bool _ownKeys;

  /// What the streams are locked with, where a file names its ways.
  static _Cipher _filterOf(PdfDict how) {
    final name = how['StmF'];
    if (name is! PdfName || name.name == 'Identity') return _Cipher.none;
    final ways = how['CF'];
    final way = ways is PdfDict ? ways[name.name] : null;
    return switch (way is PdfDict ? way['CFM'] : null) {
      PdfName(name: 'V2') => _Cipher.rc4,
      PdfName(name: 'AESV2' || 'AESV3') => _Cipher.aes,
      PdfName(name: 'None') => _Cipher.none,
      _ => throw _another,
    };
  }

  /// The key of up to 128 bits [password] makes, when it is the one.
  static List<int> _shortKey(
    PdfDict how,
    String password,
    List<int> fileId,
    int edition,
  ) {
    final (owner, check, leave) = switch (how) {
      {
        'O': final Uint8List owner,
        'U': final Uint8List check,
        'P': final int leave,
      } =>
        (owner, check, leave),
      _ => throw _another,
    };
    final bits = switch (how['Length']) {
      final int told when edition > 2 => told,
      _ => edition > 3 ? 128 : 40,
    };
    // One wrote how many bytes, where the others write how many bits.
    final length = bits < 40 ? bits : bits ~/ 8;
    if (length < 5 || length > 16) {
      throw const FormatException('a PDF locked with a key of no known length');
    }
    final typed = [
      for (final unit in password.codeUnits.take(_padding.length)) unit & 0xff,
    ];
    var key = md5.convert([
      ...typed,
      ..._padding.take(_padding.length - typed.length),
      ...owner.take(_padding.length),
      for (var byte = 0; byte < 4; byte++) (leave >> (8 * byte)) & 0xff,
      ...fileId,
      if (edition > 3 && how['EncryptMetadata'] == false) ..._shown,
    ]).bytes;
    if (edition > 2) {
      for (var i = 0; i < 50; i++) {
        key = md5.convert(key.take(length).toList()).bytes;
      }
    }
    key = key.take(length).toList();
    final List<int> opened;
    if (edition == 2) {
      opened = rc4(key, Uint8List.fromList(_padding));
    } else {
      var made = Uint8List.fromList(
        md5.convert([..._padding, ...fileId]).bytes,
      );
      for (var round = 0; round < 20; round++) {
        made = rc4([for (final byte in key) byte ^ round], made);
      }
      opened = made;
    }
    if (!_same(opened, check.take(opened.length).toList())) {
      throw const WrongPassword();
    }
    return key;
  }

  /// The key of 256 bits the file keeps, opened with [password].
  static List<int> _longKey(PdfDict how, String password, int edition) {
    final (check, held) = switch (how) {
      {'U': final Uint8List check, 'UE': final Uint8List held}
          when check.length >= 48 && held.length >= 32 =>
        (check, held),
      _ => throw _another,
    };
    final typed = utf8.encode(password).take(127).toList();
    List<int> made(Uint8List salt) => edition == 5
        ? sha256.convert([...typed, ...salt]).bytes
        : _hardened(typed, salt);
    if (!_same(made(check.sublist(32, 40)), check.sublist(0, 32))) {
      throw const WrongPassword();
    }
    return Aes(made(check.sublist(40, 48)))
        .open(held.sublist(0, 32), Uint8List(Aes.block));
  }

  /// The sum a password is checked by since PDF 2.0, made slow on purpose
  /// (§7.6.4.3.4, algorithm 2.B).
  static List<int> _hardened(List<int> typed, List<int> salt) {
    var key = sha256.convert([...typed, ...salt]).bytes;
    for (var round = 1; ; round++) {
      final once = [...typed, ...key];
      final locked = Aes(key.sublist(0, 16)).lock(
        Uint8List.fromList([for (var i = 0; i < 64; i++) ...once]),
        key.sublist(16, 32),
      );
      final sum = locked.take(16).fold(0, (sum, byte) => sum + byte) % 3;
      key = [sha256, sha384, sha512][sum].convert(locked).bytes;
      if (round >= 64 && locked.last <= round - 32) break;
    }
    return key.sublist(0, 32);
  }

  static bool _same(List<int> a, List<int> b) =>
      base64.encode(a) == base64.encode(b);

  /// [bytes] of the object [of], opened.
  Uint8List open(Uint8List bytes, PdfRef of) {
    if (_cipher == _Cipher.none) return bytes;
    final key = !_ownKeys
        ? _key
        : md5
              .convert([
                ..._key,
                for (var byte = 0; byte < 3; byte++)
                  (of.number >> (8 * byte)) & 0xff,
                for (var byte = 0; byte < 2; byte++)
                  (of.edition >> (8 * byte)) & 0xff,
                if (_cipher == _Cipher.aes) ..._salt,
              ])
              .bytes
              .take(_key.length + 5)
              .toList();
    if (_cipher == _Cipher.rc4) return rc4(key, bytes);
    // What it begins after, then whole blocks, the last one filled up with
    // how much of it is no more of the file's.
    final held = bytes.length - bytes.length % Aes.block;
    if (held < 2 * Aes.block) return Uint8List(0);
    final opened = Aes(key).open(
      Uint8List.sublistView(bytes, Aes.block, held),
      bytes.sublist(0, Aes.block),
    );
    final filled = opened.last;
    return filled > Aes.block || filled == 0
        ? opened
        : Uint8List.sublistView(opened, 0, opened.length - filled);
  }

  /// What a password shorter than it is filled up with.
  static const _padding = [
    0x28, 0xbf, 0x4e, 0x5e, 0x4e, 0x75, 0x8a, 0x41, //
    0x64, 0x00, 0x4e, 0x56, 0xff, 0xfa, 0x01, 0x08,
    0x2e, 0x2e, 0x00, 0xb6, 0xd0, 0x68, 0x3e, 0x80,
    0x2f, 0x0c, 0xa9, 0xfe, 0x64, 0x53, 0x69, 0x7a,
  ];

  /// What is added where the file's own description is left unlocked.
  static const _shown = [0xff, 0xff, 0xff, 0xff];

  /// `sAlT`, which an object's key is made with for AES.
  static const _salt = [0x73, 0x41, 0x6c, 0x54];
}

/// [bytes] locked or opened with [key]: RC4 does both the same way.
Uint8List rc4(List<int> key, Uint8List bytes) {
  final box = Uint8List.fromList([for (var i = 0; i < 256; i++) i]);
  void swap(int a, int b) {
    final kept = box[a];
    box[a] = box[b];
    box[b] = kept;
  }

  for (var i = 0, j = 0; i < box.length; i++) {
    j = (j + box[i] + key[i % key.length]) & 0xff;
    swap(i, j);
  }
  final out = Uint8List(bytes.length);
  for (var n = 0, i = 0, j = 0; n < bytes.length; n++) {
    i = (i + 1) & 0xff;
    j = (j + box[i]) & 0xff;
    swap(i, j);
    out[n] = bytes[n] ^ box[(box[i] + box[j]) & 0xff];
  }
  return out;
}
