import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_captures/src/calc/bill.dart';
import 'package:ledger_captures/src/calc/pdf/pdf_file.dart';
import 'package:ledger_captures/src/calc/pdf/pdf_lock.dart';
import 'package:ledger_captures/src/calc/pdf/pdf_text.dart';

import '../../support/bill_pdf.dart';

/// A file that came by mail may be damaged, or made to do harm: it is read
/// as far as it goes or refused, and never takes the app down with it.
void main() {
  final pages = billPages([
    billRow('12/05', '早餐店', '75'),
    feeRow('12/06', '國外交易手續費 -STREAM', '6'),
  ], total: '81');

  /// Whether [bytes] were read or refused as they should be.
  bool taken(Uint8List bytes) {
    try {
      final file = PdfFile(bytes, inflate: zlib.decode, password: 'A123456789');
      billOn(linesOf(file), sent: DateTime.utc(2026, 12, 9));
    } on FormatException {
      return true;
    } on WrongPassword {
      return true;
    }
    return true;
  }

  for (final password in ['A123456789', null]) {
    test('bytes changed anywhere, ${password ?? 'not locked'}', () {
      final whole = billPdf(pages, password: password);
      final random = Random(7);
      for (var i = 0; i < 1500; i++) {
        final broken = Uint8List.fromList(whole);
        for (var n = random.nextInt(4); n >= 0; n--) {
          broken[random.nextInt(broken.length)] = random.nextBool()
              ? random.nextInt(256)
              // A figure, a sign or a bracket: what the structure is of.
              : r'0129-/<>[]() R'.codeUnitAt(random.nextInt(14));
        }
        expect(taken(broken), isTrue);
      }
    });
  }

  test('cut anywhere', () {
    final whole = billPdf(pages);
    for (var end = 0; end < whole.length; end += 13) {
      expect(taken(Uint8List.sublistView(whole, 0, end)), isTrue);
    }
  });

  Uint8List written(List<String> objects) {
    final file = StringBuffer('%PDF-1.4\n');
    final places = <int>[];
    for (final (i, object) in objects.indexed) {
      places.add(file.length);
      file.write('${i + 1} 0 obj\n$object\nendobj\n');
    }
    final table = file.length;
    file.write('xref\n0 ${objects.length + 1}\n0000000000 65535 f \n');
    for (final place in places) {
      file.write('${'$place'.padLeft(10, '0')} 00000 n \n');
    }
    file.write('trailer << /Root 1 0 R >>\nstartxref\n$table\n%%EOF');
    return latin1.encode(file.toString());
  }

  test('pages that stand over themselves end', () {
    final file = PdfFile(
      written(['<< /Pages 2 0 R >>', '<< /Kids [2 0 R 2 0 R] >>']),
      inflate: zlib.decode,
    );
    expect(() => file.pages, throwsFormatException);
  });

  test('a font that maps more letters than there are codes ends', () {
    final map = '<0000> <ffff> <0041> ' * 5;
    final file = PdfFile(
      written([
        '<< /Pages 2 0 R >>',
        '<< /Kids [3 0 R] /Resources << /Font << /F 4 0 R >> >> >>',
        '<< /Contents 6 0 R >>',
        '<< /Subtype /Type0 /ToUnicode 5 0 R /DescendantFonts [] >>',
        '<< /Length ${map.length + 10} >> stream\n${map}endbfrange\nendstream',
        '<< /Length 9 >> stream\n/F 9 Tf  \nendstream',
      ]),
      inflate: zlib.decode,
    );
    expect(() => linesOf(file), throwsFormatException);
  });

  test('a font whose widths run over no code, or over every one again and '
      'again, ends', () {
    (String, double, double) read(String widths) {
      final file = PdfFile(
        written([
          '<< /Pages 2 0 R >>',
          '<< /Kids [3 0 R] /Resources << /Font << /F 4 0 R >> >> >>',
          '<< /Contents 6 0 R >>',
          '<< /Subtype /Type0 /ToUnicode 5 0 R /DescendantFonts '
              '[<< /W [$widths] >>] >>',
          '<< /Length 45 >> stream\n<0001> <0041> <0002> <0042> endbfchar'
              '       \nendstream',
          '<< /Length 44 >> stream\nBT /F 10 Tf 5 5 Td <0001> Tj '
              '<0002> Tj ET      \nendstream',
        ]),
        inflate: zlib.decode,
      );
      final words = linesOf(file).single.single.single;
      return (words.text, words.left, words.right);
    }

    final whole = read('1 2 500');
    // Two letters half as wide as they are high, from 5 on.
    expect(whole, ('AB', 5, 15));
    final clock = Stopwatch()..start();
    // Ten thousand million codes before the first.
    expect(read('-9999999999 2 500'), whole);
    expect(clock.elapsed, lessThan(const Duration(seconds: 2)));
    expect(read('0 9999999999 700 1 2 500'), whole);
    expect(() => read('0 65535 1 ' * 9), throwsFormatException);
  });
}
