import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_captures/src/calc/pdf/pdf_file.dart';
import 'package:ledger_captures/src/calc/pdf/pdf_text.dart';

import '../../support/bill_pdf.dart';

void main() {
  List<List<List<PdfWords>>> read(List<List<Drawn>> pages) =>
      linesOf(PdfFile(billPdf(pages, password: null), inflate: zlib.decode));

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

  test('a column is what stands over or under it, in part at least', () {
    PdfWords at(double left, double right) =>
        PdfWords('', left: left, right: right);
    expect(at(318, 331).inColumnOf(at(289, 331)), isTrue);
    expect(at(119, 233).inColumnOf(at(119, 153)), isTrue);
    expect(at(119, 233).inColumnOf(at(289, 331)), isFalse);
    expect(at(341, 360).inColumnOf(at(376, 402)), isFalse);
  });
}
