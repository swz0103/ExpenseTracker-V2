import 'dart:io';
import 'dart:typed_data';

import 'package:domain/pdf.dart';
import 'package:test/test.dart';

/// Files other programs wrote and locked, all of made-up words: reportlab 5
/// wrote those of the plain fonts and pypdf 6 locked them; `packed.pdf` was
/// put together by hand with its objects and its table in streams, locked
/// by the `cryptography` package, and read back with pypdf.
void main() {
  Uint8List fixture(String name) =>
      File('test/fixtures/$name.pdf').readAsBytesSync();

  List<List<String>> wordsOf(String name, {String? password}) => [
    for (final line in linesOf(
      PdfFile(fixture(name), inflate: zlib.decode, password: password),
      every: true,
    ).single)
      [for (final words in line) words.text],
  ];

  const page = [
    ['交易日期', '股票名稱', '股數'],
    ['114/03/10', '示範高股息', '1,000'],
    // Words with a space between them stand apart.
    ['賣出', '2', '筆'],
  ];

  test('the letters of the fonts every reader has', () {
    expect(wordsOf('plain_fonts'), page);
    // Not of those a card's bill is read by.
    expect(
      linesOf(PdfFile(fixture('plain_fonts'), inflate: zlib.decode)).single,
      isEmpty,
    );
  });

  for (final name in ['rc4_128', 'aes_128', 'aes_256', 'aes_256_r6']) {
    test('$name opens with its password alone', () {
      expect(wordsOf(name, password: 'B234567890'), page);
      for (final wrong in [null, '', 'b234567890', 'B234567891']) {
        expect(
          () => wordsOf(name, password: wrong),
          throwsA(isA<WrongPassword>()),
          reason: '$wrong',
        );
      }
    });
  }

  test('objects and the table packed in streams, and a piece drawn apart', () {
    expect(wordsOf('packed', password: 'B234567890'), [
      ['交易日期', '示範高股息', '1,000', '淨收付金額'],
    ]);
    final [line] = linesOf(
      PdfFile(fixture('packed'), inflate: zlib.decode, password: 'B234567890'),
      every: true,
    ).single;
    expect([for (final w in line) w.left.round()], [40, 100, 200, 300]);
  });

  test('figures end where they were drawn to', () {
    final lines = linesOf(
      PdfFile(fixture('plain_fonts'), inflate: zlib.decode),
      every: true,
    ).single;
    // Drawn to end at 216, in letters 8 high.
    expect(lines[1].last.right, closeTo(216, 1));
  });

  test('bytes changed anywhere are read or refused, and it ends', () {
    for (final name in ['packed', 'plain_fonts', 'aes_256_r6']) {
      final whole = fixture(name);
      for (var at = 0; at < whole.length; at += 7) {
        final broken = Uint8List.fromList(whole);
        broken[at] = (broken[at] * 31 + at) & 0xff;
        try {
          linesOf(
            PdfFile(broken, inflate: zlib.decode, password: 'B234567890'),
            every: true,
          );
        } on FormatException {
          continue;
        } on WrongPassword {
          continue;
        }
      }
    }
  });
}
