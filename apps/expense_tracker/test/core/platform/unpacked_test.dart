import 'dart:io';
import 'dart:typed_data';

import 'package:expense_tracker/src/core/platform/unpacked.dart';
import 'package:flutter_test/flutter_test.dart';

/// Unpacking a part of a PDF, which a stranger may have made.
void main() {
  test('what was packed comes back', () {
    final bytes = List.generate(100000, (i) => i * 7 % 251);
    expect(unpacked(zlib.encode(bytes)), bytes);
    expect(unpacked(zlib.encode(const [])), isEmpty);
  });

  test('one that would fill the memory is stopped at the cap', () {
    expect(
      unpacked(zlib.encode(Uint8List(mostUnpacked))),
      hasLength(mostUnpacked),
    );
    final bomb = zlib.encode(Uint8List(mostUnpacked + 1));
    expect(bomb.length, lessThan(100000));
    expect(() => unpacked(bomb), throwsFormatException);
  });

  test('bytes never packed are refused', () {
    expect(() => unpacked([1, 2, 3, 4, 5]), throwsFormatException);
  });
}
