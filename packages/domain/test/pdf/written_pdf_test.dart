import 'dart:convert';
import 'dart:io';

import 'package:domain/pdf.dart';
import 'package:domain/testing.dart';
import 'package:test/test.dart';

/// The PDF the tests write is one a reader opens, as they say it is.
void main() {
  const pages = [
    [(40.0, 700.0, '對帳單', 30.0)],
    [(40.0, 700.0, '次頁', 20.0)],
  ];

  List<String> wordsOf(PdfFile file) => [
    for (final page in linesOf(file))
      for (final line in page)
        for (final words in line) words.text,
  ];

  test('its words come back, page by page', () {
    final open = writtenPdf(pages, pack: zlib.encode, password: null);
    expect(latin1.decode(open), startsWith('%PDF-1.4'));
    expect(wordsOf(PdfFile(open, inflate: zlib.decode)), ['對帳單', '次頁']);
  });

  test('locked, it holds none of them in the clear and opens with its '
      'password alone', () {
    final locked = writtenPdf(pages, pack: (bytes) => bytes);
    expect(latin1.decode(locked), contains('/Encrypt'));
    expect(latin1.decode(locked), isNot(contains('beginbfchar')));
    final open = writtenPdf(pages, pack: (bytes) => bytes, password: null);
    expect(latin1.decode(open), contains('beginbfchar'));
    PdfFile read(String? password) =>
        PdfFile(locked, inflate: (bytes) => bytes, password: password);
    expect(wordsOf(read('A123456789')), ['對帳單', '次頁']);
    expect(() => wordsOf(read(null)), throwsA(isA<WrongPassword>()));
  });
}
