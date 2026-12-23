import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show md5;

import 'pdf_values.dart';

/// The password does not open the file, or there was none and it needs one.
final class WrongPassword implements Exception {
  const WrongPassword();
}

/// What a PDF locked with a password is opened with, in the first way PDFs
/// were (RC4 with 40 bits, PDF 1.7 §7.6), as 國泰世華's bills still are. It
/// keeps out nobody who means to get in: the app only opens one, and never
/// locks anything this way.
final class PdfLock {
  const PdfLock._(this._key);

  /// Opens the lock [how] tells of with [password]; [fileId] is the file's
  /// own mark. Throws a [WrongPassword] when it stays shut, and a
  /// [FormatException] for a lock of another kind.
  factory PdfLock.open(PdfDict how, String password, List<int> fileId) {
    final (owner, check, leave) = switch (how) {
      {
        'V': 1,
        'R': 2,
        'O': final Uint8List owner,
        'U': final Uint8List check,
        'P': final int leave,
      } =>
        (owner, check, leave),
      _ => throw const FormatException('a PDF locked in another way'),
    };
    final typed = [
      for (final unit in password.codeUnits.take(_padding.length)) unit & 0xff,
    ];
    final key = md5
        .convert([
          ...typed,
          ..._padding.take(_padding.length - typed.length),
          ...owner.take(_padding.length),
          for (var byte = 0; byte < 4; byte++) (leave >> (8 * byte)) & 0xff,
          ...fileId,
        ])
        .bytes
        .take(_keyLength)
        .toList();
    final opened = rc4(key, Uint8List.fromList(_padding));
    if (base64.encode(opened) != base64.encode(check)) {
      throw const WrongPassword();
    }
    return PdfLock._(key);
  }

  final List<int> _key;

  static const _keyLength = 5;

  /// [bytes] of the object [of], opened: each object has a key of its own.
  Uint8List open(Uint8List bytes, PdfRef of) => rc4(
    md5
        .convert([
          ..._key,
          for (var byte = 0; byte < 3; byte++) (of.number >> (8 * byte)) & 0xff,
          for (var byte = 0; byte < 2; byte++)
            (of.edition >> (8 * byte)) & 0xff,
        ])
        .bytes
        .take(_keyLength + 5)
        .toList(),
    bytes,
  );

  /// What a password shorter than it is filled up with.
  static const _padding = [
    0x28, 0xbf, 0x4e, 0x5e, 0x4e, 0x75, 0x8a, 0x41, //
    0x64, 0x00, 0x4e, 0x56, 0xff, 0xfa, 0x01, 0x08,
    0x2e, 0x2e, 0x00, 0xb6, 0xd0, 0x68, 0x3e, 0x80,
    0x2f, 0x0c, 0xa9, 0xfe, 0x64, 0x53, 0x69, 0x7a,
  ];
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
