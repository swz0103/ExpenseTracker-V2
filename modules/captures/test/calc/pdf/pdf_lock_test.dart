import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_captures/src/calc/pdf/pdf_lock.dart';

void main() {
  test('RC4 as its published examples have it', () {
    String locked(String key, String words) => [
      for (final byte in rc4(latin1.encode(key), latin1.encode(words)))
        byte.toRadixString(16).padLeft(2, '0'),
    ].join();
    expect(locked('Key', 'Plaintext'), 'bbf316e8d940af0ad3');
    expect(locked('Wiki', 'pedia'), '1021bf0420');
  });

  test('a lock of another kind is not tried', () {
    final bytes = Uint8List(32);
    for (final (version, edition) in [(2, 2), (2, 3), (4, 4), (5, 6)]) {
      expect(
        () => PdfLock.open(
          {'V': version, 'R': edition, 'O': bytes, 'U': bytes, 'P': -4},
          'A123456789',
          const [],
        ),
        throwsFormatException,
      );
    }
  });
}
