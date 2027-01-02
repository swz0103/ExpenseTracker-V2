import 'dart:convert';

import 'package:domain/src/pdf/pdf_values.dart';
import 'package:test/test.dart';

void main() {
  PdfValues of(String words) => PdfValues(latin1.encode(words));

  test('numbers, names, words and references', () {
    final values = of('12 -3.5 .25 /Type%a remark\n true null obj 7 0 R 7 0 x');
    expect([for (var i = 0; i < 3; i++) values.value()], [12, -3.5, .25]);
    expect((values.value()! as PdfName).name, 'Type');
    expect([values.value(), values.value()], [true, null]);
    expect((values.value()! as PdfWord).word, 'obj');
    final ref = values.value()! as PdfRef;
    expect((ref.number, ref.edition), (7, 0));
    expect([values.value(), values.value()], [7, 0]);
    expect((values.value()! as PdfWord).word, 'x');
    expect(values.atEnd, isTrue);
  });

  test('strings, by letters and by figures', () {
    final values = of(
      r'(a(b)\)\n\101\0612\'
      '\n'
      r'c\q)<48 656c6C7>()',
    );
    expect(latin1.decode(values.value()! as List<int>), 'a(b))\nA12cq');
    expect(latin1.decode(values.value()! as List<int>), 'Hellp');
    expect(values.value(), isEmpty);
  });

  test('a line ended within a string is none, however it is ended', () {
    for (final end in ['\n', '\r', '\r\n']) {
      expect(of('(a\\${end}b)').value(), latin1.encode('ab'));
    }
  });

  test('lists and dictionaries within one another', () {
    final dict = of('<</A[1 2 0 R/B]/C<</D(x)>>/E 5>>').value()! as PdfDict;
    expect(dict.keys, ['A', 'C', 'E']);
    expect((dict['A']! as List)[0], 1);
    expect((dict['A']! as List)[1], isA<PdfRef>());
    expect((dict['C']! as PdfDict)['D'], latin1.encode('x'));
    expect(dict['E'], 5);
  });

  test('what never ends, or goes too deep, does not hang', () {
    expect(of('[1 2').value(), [1, 2]);
    expect(of('<</A 1').value(), {'A': 1});
    expect(of('(open').value(), latin1.encode('open'));
    expect(() => of('[' * 1000).value(), throwsFormatException);
  });

  test('a list after a number, with such a list in it, and so on, is read '
      'once', () {
    final clock = Stopwatch()..start();
    var inner = of('${'[1 ' * 26}7 0 R').value();
    expect(clock.elapsed, lessThan(const Duration(seconds: 1)));
    for (var i = 0; i < 25; i++) {
      inner = (inner! as List)[1];
    }
    expect((inner! as List)[1], isA<PdfRef>());
  });

  test('all that is read of a file comes off one work', () {
    final work = PdfWork(100);
    Object? read() =>
        PdfValues(latin1.encode('(abcdefgh) '), work: work).value();
    for (var i = 0; i < 5; i++) {
      expect(read(), hasLength(8));
    }
    expect(read, throwsFormatException);
    // What is left out takes its time as well.
    final blank = PdfValues(latin1.encode(' ' * 200), work: PdfWork(100));
    expect(() => blank.atEnd, throwsFormatException);
  });
}
