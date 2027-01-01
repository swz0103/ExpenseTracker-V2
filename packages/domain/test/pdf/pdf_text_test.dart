import 'dart:io';

import 'package:domain/src/pdf/pdf_file.dart';
import 'package:domain/src/pdf/pdf_text.dart';
import 'package:domain/testing.dart';
import 'package:test/test.dart';

void main() {
  List<List<List<PdfWords>>> read(List<List<Drawn>> pages) => linesOf(
    PdfFile(
      writtenPdf(pack: zlib.encode, pages, password: null),
      inflate: zlib.decode,
    ),
  );

  test('words by their lines from the top, and from the left', () {
    final [first, second] = read([
      [(100, 680, '120', 14), (40, 700, '消費日', 26), (40, 680.6, '早餐店', 26)],
      [(40, 500, '次頁', 17)],
    ]);
    expect(
      [
        for (final line in first) [for (final words in line) words.text],
      ],
      [
        ['消費日'],
        ['早餐店', '120'],
      ],
    );
    expect(second.single.single.text, '次頁');
    final words = first.last.last;
    expect(words.left, closeTo(100, .01));
    expect(words.right, closeTo(114, .01));
    expect(words.y, closeTo(680, .01));
  });

  test('pieces that follow one another are one, those apart are not', () {
    final [[line]] = read([
      [(40, 700, '早餐', 17), (57.5, 700, '店', 8.5), (80, 700, '午餐', 17)],
    ]);
    expect([for (final words in line) words.text], ['早餐店', '午餐']);
  });

  test('lines moved on by any of the ways there are, their letters told as '
      'a list', () {
    final pdf = writtenPdf(
      pack: zlib.encode,
      [
        [(0, 0, '早餐店', 0)],
      ],
      password: null,
      listed: true,
      drawnBy: (codes) => [
        'BT /F 10 Tf 40 700 Td <${codes('早')}> Tj',
        // On by the leading it sets, then by it alone, then with words.
        '0 -20 TD <${codes('餐')}> Tj',
        'T* <${codes('店')}> Tj',
        "30 TL <${codes('早餐')}> '",
        // Half as wide.
        '50 Tz T* <${codes('餐店')}> Tj ET',
      ].join('\n'),
    );
    final [lines] = linesOf(PdfFile(pdf, inflate: zlib.decode));
    expect(
      [for (final [words] in lines) (words.text, words.y.round())],
      [('早', 700), ('餐', 680), ('店', 660), ('早餐', 630), ('餐店', 600)],
    );
    final [..., [whole], [half]] = lines;
    expect(whole.right - whole.left, closeTo(20, .01));
    expect(half.right - half.left, closeTo(10, .01));
  });

  test('a column is what stands over or under it, in part at least', () {
    PdfWords at(double left, double right) =>
        PdfWords('', left: left, right: right);
    expect(at(318, 331).inColumnOf(at(289, 331)), isTrue);
    expect(at(119, 233).inColumnOf(at(119, 153)), isTrue);
    expect(at(119, 233).inColumnOf(at(289, 331)), isFalse);
    expect(at(341, 360).inColumnOf(at(376, 402)), isFalse);
    expect(at(341, 360).inColumnOf(at(289, 331)), isFalse);
  });
}
