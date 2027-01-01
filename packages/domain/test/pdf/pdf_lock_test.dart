import 'dart:convert';
import 'dart:typed_data';

import 'package:domain/src/pdf/pdf_lock.dart';
import 'package:test/test.dart';

void main() {
  String hex(List<int> bytes) =>
      [for (final byte in bytes) byte.toRadixString(16).padLeft(2, '0')].join();

  test('RC4 as its published examples have it', () {
    String locked(String key, String words) =>
        hex(rc4(latin1.encode(key), latin1.encode(words)));
    expect(locked('Key', 'Plaintext'), 'bbf316e8d940af0ad3');
    expect(locked('Wiki', 'pedia'), '1021bf0420');
  });

  test('a lock of another kind is not tried', () {
    final bytes = Uint8List(32);
    for (final (version, edition) in [(3, 3), (4, 5), (5, 4), (6, 7)]) {
      expect(
        () => PdfLock.open(
          {'V': version, 'R': edition, 'O': bytes, 'U': bytes, 'P': -4},
          'A123456789',
          const [],
        ),
        throwsFormatException,
        reason: '$version $edition',
      );
    }
  });
}
