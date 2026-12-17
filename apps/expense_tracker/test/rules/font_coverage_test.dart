import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import '../support/layout.dart';

/// The code points [font] draws: read from its `cmap` table (format 4,
/// Windows Unicode BMP).
Set<int> _coverage(Uint8List font) {
  final data = ByteData.sublistView(font);
  final tables = data.getUint16(4);
  var cmap = -1;
  for (var i = 0; i < tables; i++) {
    final record = 12 + 16 * i;
    final tag = String.fromCharCodes(font.sublist(record, record + 4));
    if (tag == 'cmap') cmap = data.getUint32(record + 8);
  }
  expect(cmap, greaterThan(0), reason: 'no cmap table');
  final subtables = data.getUint16(cmap + 2);
  for (var i = 0; i < subtables; i++) {
    final entry = cmap + 4 + 8 * i;
    if (data.getUint16(entry) != 3 || data.getUint16(entry + 2) != 1) continue;
    final table = cmap + data.getUint32(entry + 4);
    if (data.getUint16(table) != 4) continue;
    final segments = data.getUint16(table + 6) ~/ 2;
    final ends = table + 14;
    final starts = ends + 2 * segments + 2;
    final deltas = starts + 2 * segments;
    final offsets = deltas + 2 * segments;
    final covered = <int>{};
    for (var s = 0; s < segments; s++) {
      final end = data.getUint16(ends + 2 * s);
      final start = data.getUint16(starts + 2 * s);
      final delta = data.getUint16(deltas + 2 * s);
      final rangeOffset = data.getUint16(offsets + 2 * s);
      for (var c = start; c <= end && c != 0xFFFF; c++) {
        final int glyph;
        if (rangeOffset == 0) {
          glyph = (c + delta) & 0xFFFF;
        } else {
          final at = offsets + 2 * s + rangeOffset + 2 * (c - start);
          final raw = data.getUint16(at);
          glyph = raw == 0 ? 0 : (raw + delta) & 0xFFFF;
        }
        if (glyph != 0) covered.add(c);
      }
    }
    return covered;
  }
  fail('no Windows Unicode cmap');
}

/// Every Dart file of the app's code: its own, the modules' and the
/// design package's ([Layout.screenFiles]), and the other packages' and
/// the infrastructure's, whose words reach the screens too. The Big5
/// decoder's table holds characters, not words drawn.
List<File> _codeFiles() => [
  ...Layout.screenFiles(),
  for (final root in ['../../packages', '../../infrastructure'])
    for (final f in Directory(root).listSync(recursive: true))
      if (f is File &&
          f.path.endsWith('.dart') &&
          f.path.contains('/lib/') &&
          !f.path.endsWith('/big5_table.dart'))
        f,
];

/// Whether [rune] is drawn in the Chinese font: CJK ideographs,
/// full-width punctuation, and the kana block a separator such as ・
/// comes from. Next to a Chinese character, text shaping draws the whole
/// run in the Chinese font, so a glyph missing there shows as a box even
/// when Nunito has it.
bool _chinese(int rune) =>
    (rune >= 0x3000 && rune <= 0x303F) ||
    (rune >= 0x3040 && rune <= 0x30FF) ||
    (rune >= 0x4E00 && rune <= 0x9FFF) ||
    (rune >= 0xFF00 && rune <= 0xFFEF);

void main() {
  // The fonts are subsets (tool/subset_fonts.py, PRF-09): Big5's first
  // level, the most used of its second (tool/subset_extra_chars.txt,
  // review 142 MED-1) and every character of the app's code. A rarer
  // character typed in a note is drawn by the phone's own Chinese font.
  Map<String, Set<int>> weights() => {
    for (final weight in ['Medium', 'ExtraBold'])
      weight: _coverage(File('fonts/NotoSansTC-$weight.ttf').readAsBytesSync()),
  };

  test('the Chinese font draws every Chinese character the app holds, in '
      'both weights', () {
    final runes = {
      for (final file in _codeFiles())
        ...file.readAsStringSync().runes.where(_chinese),
    };
    for (final MapEntry(key: weight, value: covered) in weights().entries) {
      final missing = {
        for (final rune in runes)
          if (!covered.contains(rune)) String.fromCharCode(rune),
      };
      expect(missing, isEmpty, reason: weight);
    }
  });

  test('both weights draw the same characters, the common ones at least', () {
    final both = weights();
    expect(both['ExtraBold'], both['Medium']);
    final ideographs = both['Medium']!.where(
      (rune) => rune >= 0x4E00 && rune <= 0x9FFF,
    );
    // Big5's first level: 5,401 常用字 (tool/subset_fonts.py).
    expect(ideographs.length, greaterThanOrEqualTo(5401));
  });

  test('review 142 MED-1: the most used of Big5\'s second level are drawn, '
      'names of people and shops and food among them', () {
    final listed = {
      for (final line in File('tool/subset_extra_chars.txt').readAsLinesSync())
        if (!line.startsWith('#')) ...line.runes,
    };
    expect(listed.length, greaterThanOrEqualTo(1000));
    for (final MapEntry(key: weight, value: covered) in weights().entries) {
      expect(listed.difference(covered), isEmpty, reason: weight);
      for (final c in '瑋鑫翊鈺婕旻蓁燁煒粿粄焗鱈蔘夯'.runes) {
        expect(
          covered,
          contains(c),
          reason: '$weight ${String.fromCharCode(c)}',
        );
      }
    }
  });
}
