import 'dart:typed_data';

import 'package:domain/src/pdf/aes.dart';
import 'package:test/test.dart';

void main() {
  String hex(List<int> bytes) =>
      [for (final byte in bytes) byte.toRadixString(16).padLeft(2, '0')].join();

  test('AES as FIPS 197 has it, and back again', () {
    // Appendix C.1 and C.3: the bytes 00, 11, … ff under 00 01 02 …
    final words = Uint8List.fromList([for (var i = 0; i < 16; i++) i * 0x11]);
    final none = Uint8List(16);
    for (final (length, locked) in [
      (16, '69c4e0d86a7b0430d8cdb78070b4c55a'),
      (32, '8ea2b7ca516745bfeafc49904b496089'),
    ]) {
      final aes = Aes([for (var i = 0; i < length; i++) i]);
      expect(hex(aes.lock(words, none)), locked);
      expect(aes.open(aes.lock(words, none), none), words);
    }
    expect(() => Aes([1, 2, 3]), throwsArgumentError);
  });

  test('blocks that follow one another as NIST SP 800-38A has them', () {
    // F.2.1, CBC-AES128: the first two blocks.
    Uint8List of(String written) => Uint8List.fromList([
      for (var i = 0; i < written.length; i += 2)
        int.parse(written.substring(i, i + 2), radix: 16),
    ]);
    final aes = Aes(of('2b7e151628aed2a6abf7158809cf4f3c'));
    final from = of('000102030405060708090a0b0c0d0e0f');
    final words = of(
      '6bc1bee22e409f96e93d7e117393172a'
      'ae2d8a571e03ac9c9eb76fac45af8e51',
    );
    final locked = aes.lock(words, from);
    expect(
      hex(locked),
      '7649abac8119b246cee98e9b12e9197d'
      '5086cb9b507219ee95db113a917678b2',
    );
    expect(aes.open(locked, from), words);
  });
}
