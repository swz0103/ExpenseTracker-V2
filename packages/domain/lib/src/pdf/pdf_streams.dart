import 'dart:typed_data';

import 'pdf_values.dart';

/// [held] as it was before each row of it was told by how it differs from
/// the one over it or the byte before, as [how] says a stream's rows were
/// (PDF 2.0 §7.4.4.4, PNG's ways); itself when they were not.
Uint8List unfoldRows(Uint8List held, PdfDict how) {
  int told(String name, int usual) => switch (how[name]) {
    // No picture is so wide: a few of them times one another stay a number.
    final int value when value > _widest => throw const FormatException(
      'a PDF stream in rows too long',
    ),
    final int value when value > 0 => value,
    _ => usual,
  };
  final way = told('Predictor', 1);
  if (way == 1) return held;
  if (way < 10) throw const FormatException('a PDF stream folded another way');
  final bits = told('Colors', 1) * told('BitsPerComponent', 8);
  final step = (bits + 7) ~/ 8;
  final width = (bits * told('Columns', 1) + 7) ~/ 8;
  // A row is led by the way it was told.
  final rows = held.length ~/ (width + 1);
  final out = Uint8List(rows * width);
  for (var row = 0; row < rows; row++) {
    final from = row * (width + 1);
    final to = row * width;
    for (var i = 0; i < width; i++) {
      final before = i < step ? 0 : out[to + i - step];
      final over = row == 0 ? 0 : out[to + i - width];
      final corner = i < step || row == 0 ? 0 : out[to + i - width - step];
      out[to + i] =
          held[from + 1 + i] +
          switch (held[from]) {
            1 => before,
            2 => over,
            3 => (before + over) ~/ 2,
            4 => _nearest(before, over, corner),
            _ => 0,
          };
    }
  }
  return out;
}

/// The most a row's figures may say.
const _widest = 0x10000;

/// Of the three, the one nearest to the first two less the last (Paeth).
int _nearest(int before, int over, int corner) {
  final guess = before + over - corner;
  final (b, o, c) = (
    (guess - before).abs(),
    (guess - over).abs(),
    (guess - corner).abs(),
  );
  return b <= o && b <= c
      ? before
      : o <= c
      ? over
      : corner;
}

/// The bytes [held] writes in letters, four of them in five.
Uint8List fromAscii85(Uint8List held) {
  final out = BytesBuilder();
  final group = <int>[];
  void take(int letters) {
    var n = 0;
    for (var i = 0; i < 5; i++) {
      n = n * 85 + (i < letters ? group[i] : 84);
    }
    for (var i = 0; i < letters - 1; i++) {
      out.addByte(n ~/ _places[i] & 0xff);
    }
    group.clear();
  }

  for (final byte in held) {
    if (byte == _end) break;
    if (byte == _noughts && group.isEmpty) {
      out.add(const [0, 0, 0, 0]);
    } else if (byte >= _first && byte < _first + 85) {
      group.add(byte - _first);
      if (group.length == 5) take(5);
    }
  }
  if (group.length > 1) take(group.length);
  return out.takeBytes();
}

/// What a byte is worth at its place of four, the first the most.
const _places = [0x1000000, 0x10000, 0x100, 1];

/// `~`, `z` and `!`.
const _end = 0x7e;
const _noughts = 0x7a;
const _first = 0x21;
