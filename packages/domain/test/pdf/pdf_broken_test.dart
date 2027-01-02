import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:domain/pdf.dart';
import 'package:domain/testing.dart';
import 'package:test/test.dart';

/// A file that came by mail may be damaged, or made to do harm: it is read
/// as far as it goes or refused, and never takes the app down with it.
void main() {
  const pages = <List<Drawn>>[
    [(40, 700, '早餐店', 26), (100, 700, '120', 14)],
    [(40, 500, '次頁', 17)],
  ];

  /// Whether [bytes] were read or refused as they should be.
  bool taken(Uint8List bytes) {
    try {
      final file = PdfFile(bytes, inflate: zlib.decode, password: 'A123456789');
      linesOf(file);
      linesOf(file, every: true);
    } on FormatException {
      return true;
    } on WrongPassword {
      return true;
    }
    return true;
  }

  for (final password in ['A123456789', null]) {
    test('bytes changed anywhere, ${password ?? 'not locked'}', () {
      final whole = writtenPdf(pages, pack: zlib.encode, password: password);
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
    final whole = writtenPdf(pages, pack: zlib.encode);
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

  group('a small file made to keep the phone at it', () {
    /// [words] as a stream, packed: a few bytes for any number alike.
    String packed(String words, [String more = '']) {
      final held = latin1.decode(zlib.encode(latin1.encode(words)));
      return '<< /Filter /FlateDecode /Length ${held.length} $more>> stream\n'
          '$held\nendstream';
    }

    const one = '<< /Kids [3 0 R] /Resources << /Font << /F 5 0 R >> >> >>';

    /// Pages by [pages], each drawn by [drawn], the letters of their one
    /// font mapped by [map]; how often anything was unpacked.
    (List<List<List<PdfWords>>>, int) read({
      String pages = one,
      String page = '<< /Contents 4 0 R >>',
      required String drawn,
      String map = '',
      bool every = false,
    }) {
      var unpacked = 0;
      final file = PdfFile(
        written([
          '<< /Pages 2 0 R >>',
          pages,
          page,
          packed(drawn, '/Subtype /Form '),
          '<< /Subtype /Type0 /ToUnicode 6 0 R /DescendantFonts [] >>',
          packed(map),
        ]),
        inflate: (held) {
          unpacked++;
          return zlib.decode(held);
        },
      );
      return (linesOf(file, every: every), unpacked);
    }

    const size = 3000000;

    test('with many pages drawn by one long drawing', () {
      expect(
        () => read(
          pages: '<< /Kids [${'3 0 R ' * 30}] >>',
          drawn: '0 0 Td ' * (size ~/ 7),
        ),
        throwsFormatException,
      );
    });

    test('with one page drawn by the same again and again', () {
      expect(
        () => read(
          page: '<< /Contents [${'4 0 R ' * 200}] >>',
          drawn: ' ' * size,
        ),
        throwsFormatException,
      );
    });

    test('with a piece drawn in itself', () {
      expect(
        () => read(
          pages: '<< /Kids [3 0 R] /Resources << /XObject << /X 4 0 R >> >> >>',
          drawn: '${'0 0 Td ' * (size ~/ 7)} /X Do',
          every: true,
        ),
        throwsFormatException,
      );
    });

    test('with a font whose every code stands for a page of letters', () {
      expect(
        () => read(
          drawn: '/F 9 Tf',
          map: '<0000> <ffff> <${'0041' * 4000}> endbfrange',
        ),
        throwsFormatException,
      );
    });

    test('with letters that each stand for a page of them', () {
      expect(
        () => read(
          drawn: '/F 9 Tf <${'0001' * 200000}> Tj',
          map: '<0001> <${'0041' * 4000}> endbfchar',
        ),
        throwsFormatException,
      );
    });

    test('with values nothing takes', () {
      final (lines, _) = read(
        drawn: '${'/A ' * 100000} x /F 9 Tf 5 5 Td <0001> Tj',
        map: '<0001> <0041> endbfchar',
      );
      expect(lines.single.single.single.text, 'A');
      expect(
        () => read(drawn: '/F 9 Tf', map: '<> ' * 400000),
        throwsFormatException,
      );
    });

    test('with a long line drawn a letter at a time, read in a moment', () {
      const letters = 100000;
      final clock = Stopwatch()..start();
      final (lines, _) = read(
        drawn: '/F 10 Tf 5 5 Td ${'<0001> Tj ' * letters}',
        map: '<0001> <5143> endbfchar',
      );
      expect(lines.single.single.single.text, '元' * letters);
      expect(clock.elapsed, lessThan(const Duration(seconds: 20)));
    });

    test('with a length told in the very stream it is of', () {
      // Objects 2 and 9 in the stream 4, whose own length is the 9.
      final file = BytesBuilder();
      final places = <int>[];
      void add(String object) {
        places.add(file.length);
        file.add(latin1.encode('$object\nendobj\n'));
      }

      add('1 0 obj << /Pages 2 0 R >>');
      add(
        '4 0 obj << /N 2 /First 9 /Length 9 0 R >> stream\n'
        '2 0 9 20 << /Kids [] >>   99\nendstream',
      );
      final table = file.length;
      List<int> row(int kind, int where, int turn) => [
        kind,
        where >> 8,
        where & 0xff,
        turn,
      ];
      final rows = [
        ...row(1, places[0], 0),
        ...row(2, 4, 0),
        ...row(1, places[1], 0),
        ...row(2, 4, 1),
      ];
      file
        ..add(
          latin1.encode(
            '10 0 obj << /W [1 2 1] /Index [1 2 4 1 9 1] /Root 1 0 R '
            '/Length ${rows.length} >> stream\n',
          ),
        )
        ..add(rows)
        ..add(latin1.encode('\nendstream\nstartxref\n$table\n%%EOF'));
      expect(
        () => PdfFile(file.takeBytes(), inflate: zlib.decode).pages,
        throwsFormatException,
      );
    });

    test('with a table that names itself as the one before', () {
      var unpacked = 0;
      final rows = latin1.decode(
        zlib.encode([
          for (var i = 0; i < 9; i++) ...[1, 0, 0],
        ]),
      );
      final file = PdfFile(
        latin1.encode(
          '1 0 obj << /W [1 1 1] /Size 9 /Prev 0 /Filter /FlateDecode '
          '/Length ${rows.length} >> stream\n$rows\nendstream\n'
          'startxref\n0\n%%EOF',
        ),
        inflate: (held) {
          unpacked++;
          return zlib.decode(held);
        },
      );
      expect(file.pages, hasLength(1));
      expect(unpacked, 1);
    });

    test('but the one font of many pages is read once', () {
      final (lines, unpacked) = read(
        pages:
            '<< /Kids [${'3 0 R ' * 9}] '
            '/Resources << /Font << /F 5 0 R >> >> >>',
        drawn: '/F 9 Tf 5 5 Td <0001> Tj',
        map: '<0001> <0041> endbfchar',
      );
      expect(
        [for (final page in lines) page.single.single.text],
        [for (var i = 0; i < 9; i++) 'A'],
      );
      // Each page once, and the map.
      expect(unpacked, 10);
    });
  });

  test('a statement of many full pages is read whole', () {
    final file = PdfFile(
      writtenPdf(
        [
          for (var page = 0; page < 60; page++)
            [
              for (var line = 0; line < 60; line++)
                for (var cell = 0; cell < 12; cell++)
                  (
                    40.0 + cell * 45,
                    800.0 - line * 12,
                    '$page.$line.$cell',
                    30,
                  ),
            ],
        ],
        pack: zlib.encode,
        password: null,
      ),
      inflate: zlib.decode,
    );
    final pages = linesOf(file);
    expect(pages, hasLength(60));
    expect(
      [for (final words in pages.last.last) words.text],
      [for (var cell = 0; cell < 12; cell++) '59.59.$cell'],
    );
  });
}
