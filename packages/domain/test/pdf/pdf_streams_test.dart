import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:domain/src/pdf/pdf_streams.dart';
import 'package:test/test.dart';

void main() {
  test('rows said to be longer than any are refused', () {
    for (final name in ['Colors', 'BitsPerComponent', 'Columns']) {
      for (final much in [0x7fffffffffffffff, 0x10001]) {
        expect(
          () => unfoldRows(Uint8List(99), {
            'Predictor': 12,
            'Columns': 16,
            name: much,
          }),
          throwsFormatException,
          reason: '$name $much',
        );
      }
    }
  });

  group('rows told by how they differ', () {
    const columns = 5;
    final random = Random(7);
    // Three bytes a dot, so the byte before is three back.
    final rows = [
      for (var i = 0; i < 6; i++)
        [for (var j = 0; j < columns * 3; j++) random.nextInt(256)],
    ];

    /// [rows] as PNG folds them, each its own [way].
    Uint8List folded(int Function(int row) way) {
      final out = BytesBuilder();
      for (final (r, row) in rows.indexed) {
        out.addByte(way(r));
        for (final (i, byte) in row.indexed) {
          final before = i < 3 ? 0 : row[i - 3];
          final over = r == 0 ? 0 : rows[r - 1][i];
          final corner = i < 3 || r == 0 ? 0 : rows[r - 1][i - 3];
          final guess = before + over - corner;
          final nearest = [
            before,
            over,
            corner,
          ].reduce((a, b) => (guess - b).abs() < (guess - a).abs() ? b : a);
          out.addByte(
            byte - [0, before, over, (before + over) ~/ 2, nearest][way(r)] &
                0xff,
          );
        }
      }
      return out.takeBytes();
    }

    const how = {'Predictor': 15, 'Colors': 3, 'Columns': columns};

    for (var way = 0; way < 5; way++) {
      test('the way $way', () {
        expect(unfoldRows(folded((_) => way), how), rows.expand((r) => r));
      });
    }

    test('each row its own way', () {
      expect(unfoldRows(folded((r) => r % 5), how), rows.expand((r) => r));
    });

    test('none told so stays as it is; another way is refused', () {
      final bytes = Uint8List.fromList([1, 2, 3]);
      expect(unfoldRows(bytes, const {}), bytes);
      expect(unfoldRows(bytes, const {'Predictor': 1}), bytes);
      expect(
        () => unfoldRows(bytes, const {'Predictor': 2}),
        throwsFormatException,
      );
    });
  });

  test('bytes written in letters, whole fours and what is left over', () {
    Uint8List read(String letters) => fromAscii85(ascii.encode(letters));
    // The words the way is shown by, as Python's base64.a85encode has them.
    expect(ascii.decode(read('87cURD_*#TDfTZ)+T~>')), 'Hello, world!');
    expect(ascii.decode(read('87cUR\nD_*#T DfTZ)+T~>after')), 'Hello, world!');
    expect(read('z!!~>'), [0, 0, 0, 0, 0]);
    expect(read(''), isEmpty);
  });
}
