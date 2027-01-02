import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:domain/src/pdf/pdf_file.dart';
import 'package:domain/src/pdf/pdf_lock.dart';
import 'package:domain/src/pdf/pdf_text.dart';
import 'package:domain/testing.dart';
import 'package:test/test.dart';

void main() {
  const page = <Drawn>[(40, 700, '早餐店', 26), (100, 700, '120', 14)];
  List<String> wordsIn(Uint8List pdf, {String? password}) => [
    for (final line in linesOf(
      PdfFile(pdf, inflate: zlib.decode, password: password),
    ).expand((lines) => lines))
      for (final words in line) words.text,
  ];

  test('a locked file opens with its password alone', () {
    final locked = writtenPdf(pack: zlib.encode, [page]);
    expect(wordsIn(locked, password: 'A123456789'), ['早餐店', '120']);
    for (final wrong in [null, '', 'a123456789', 'A123456780']) {
      expect(
        () => wordsIn(locked, password: wrong),
        throwsA(isA<WrongPassword>()),
        reason: '$wrong',
      );
    }
  });

  test('whether the password opened it, or none was needed', () {
    for (final password in ['A123456789', null]) {
      final file = PdfFile(
        writtenPdf(pack: zlib.encode, [page], password: password),
        inflate: zlib.decode,
        password: 'A123456789',
      );
      expect(file.unlocked, password != null);
    }
  });

  test('one that is not locked needs none', () {
    expect(wordsIn(writtenPdf(pack: zlib.encode, [page], password: null)), [
      '早餐店',
      '120',
    ]);
  });

  test('one written and locked by another program opens as well', () {
    // The made-up bill of modules/captures/test/support/bill_pdf.dart, through pypdf 6
    // (RC4, 40 bits), so this reading and that locking are not one's own.
    final file = File('test/fixtures/bill.pdf').readAsBytesSync();
    expect(
      wordsIn(file, password: 'A123456789'),
      containsAllInOrder(['消費日', '交易說明', '早餐店', '75', '測試書店', '380']),
    );
  });

  test('a file cut short, or no PDF, is said to be one', () {
    final whole = writtenPdf(pack: zlib.encode, [page]);
    final broken = [
      Uint8List(0),
      Uint8List.fromList(utf8.encode('<html>')),
      Uint8List.sublistView(whole, 0, whole.length ~/ 2),
      Uint8List.sublistView(whole, whole.length ~/ 2),
      writtenPdf(pack: zlib.encode, [page], filter: '/LZWDecode'),
    ];
    for (final (i, bytes) in broken.indexed) {
      expect(
        () => wordsIn(bytes, password: 'A123456789'),
        throwsFormatException,
        reason: '$i',
      );
    }
  });

  PdfFile tableAfter(int before) => PdfFile(
    latin1.encode(
      'xref\n0 1\n0000000000 65535 f \n1 1\n0000000000 00000 n \n'
      'trailer << /Prev $before >>\nstartxref\n0\n%%EOF',
    ),
    inflate: zlib.decode,
  );

  test('a table that names itself as the one before ends', () {
    expect(tableAfter(0).pages, hasLength(1));
  });

  test('a table said to be outside the file is refused', () {
    for (final place in [-5, 5000]) {
      expect(() => tableAfter(place), throwsFormatException, reason: '$place');
    }
  });
}
