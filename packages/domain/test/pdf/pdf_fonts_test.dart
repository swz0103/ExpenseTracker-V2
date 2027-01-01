import 'dart:io';
import 'dart:typed_data';

import 'package:domain/src/pdf/pdf_file.dart';
import 'package:domain/src/pdf/pdf_fonts.dart';
import 'package:domain/src/pdf/pdf_values.dart';
import 'package:domain/testing.dart';
import 'package:test/test.dart';

/// What the codes of a font stand for and how wide each is.
void main() {
  // The fonts below are told whole, so any file does to follow them by.
  final file = PdfFile(
    writtenPdf(
      const [
        [(40, 700, '測試', 17)],
      ],
      pack: zlib.encode,
      password: null,
    ),
    inflate: zlib.decode,
  );

  PdfDict many(String encoding, {List<Object?> widths = const []}) => {
    'Subtype': const PdfName('Type0'),
    'Encoding': PdfName(encoding),
    'DescendantFonts': [
      {'DW': 1000, 'W': widths},
    ],
  };
  List<(String, num)> lettersIn(PdfDict font, List<int> codes) {
    final letters = lettersOf(file, font, every: true)!;
    return [
      for (final code in letters.codesOf(Uint8List.fromList(codes)))
        (letters.says(code), letters.widthOf(code)),
    ];
  }

  test('a plain font: its own widths, the letters it puts in place of '
      'others, and the usual ones', () {
    final font = {
      'Subtype': const PdfName('TrueType'),
      'FirstChar': 65,
      'Widths': [700, 0],
      'Encoding': {
        'Differences': [
          1,
          const PdfName('one'),
          const PdfName('comma'),
          const PdfName('uni5143'),
          const PdfName('R'),
          const PdfName('odd'),
        ],
      },
    };
    expect(lettersIn(font, [65, 66, 67, 1, 2, 3, 4, 5]), [
      ('A', 700),
      // A width of nothing is not told: the usual one.
      ('B', 556),
      ('C', 556),
      ('1', 556),
      (',', 556),
      ('元', 556),
      ('R', 556),
      (unknownLetter, 556),
    ]);
    expect(lettersIn({'BaseFont': const PdfName('Courier-Bold')}, [46]), [
      ('.', 600),
    ]);
  });

  test('a font every reader has, its codes Unicode\'s or Big5\'s', () {
    // 元 is 5143 in Unicode and A4B8 in Big5; the narrow letters take the
    // font\'s widths by their order.
    final widths = [
      18,
      [450],
    ];
    expect(
      lettersIn(many('UniCNS-UCS2-H', widths: widths), [0x51, 0x43, 0, 0x31]),
      [('元', 1000), ('1', 450)],
    );
    expect(
      lettersIn(many('ETenms-B5-H', widths: widths), [0xa4, 0xb8, 0x31, 0x32]),
      [('元', 1000), ('1', 450), ('2', 500)],
    );
  });

  test('one whose codes are not told is none, and only fonts that map '
      'themselves are read unless every one is asked for', () {
    expect(lettersOf(file, many('Identity-H'), every: true), isNull);
    expect(lettersOf(file, many('UniCNS-UCS2-H'), every: false), isNull);
    expect(
      lettersOf(file, const {'Subtype': PdfName('Type1')}, every: false),
      isNull,
    );
  });

  test('widths of a run, and a file that tells them over and over', () {
    expect(lettersIn(many('UniCNS-UCS2-H', widths: [18, 20, 300]), [0, 0x33]), [
      ('3', 300),
    ]);
    expect(
      () => lettersOf(
        file,
        many(
          'UniCNS-UCS2-H',
          widths: [
            for (var i = 0; i < 9; i++) ...[0, 0xffff, 500],
          ],
        ),
        every: true,
      ),
      throwsFormatException,
    );
  });
}
