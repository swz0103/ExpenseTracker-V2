import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

/// The weight a font file's own OS/2 table gives (`usWeightClass`): what
/// the phone matches a `FontWeight` against, whatever pubspec.yaml says.
int _weightClass(Uint8List font) {
  final data = ByteData.sublistView(font);
  final tables = data.getUint16(4);
  for (var i = 0; i < tables; i++) {
    final record = 12 + 16 * i;
    if (String.fromCharCodes(font.sublist(record, record + 4)) == 'OS/2') {
      return data.getUint16(data.getUint32(record + 8) + 4);
    }
  }
  throw StateError('no OS/2 table');
}

/// The usual name of each weight, as a font's file is named.
const _names = {
  100: 'Thin',
  200: 'ExtraLight',
  300: 'Light',
  400: 'Regular',
  500: 'Medium',
  600: 'SemiBold',
  700: 'Bold',
  800: 'ExtraBold',
  900: 'Black',
};

void main() {
  test('each font is declared at the weight it is, and named for it', () {
    final pubspec = File('pubspec.yaml').readAsLinesSync();
    final declared = <String, int>{};
    for (final (i, line) in pubspec.indexed) {
      final asset = RegExp(r'^\s+- asset: (fonts/\S+\.ttf)$').firstMatch(line);
      if (asset == null) continue;
      final weight = i + 1 < pubspec.length
          ? RegExp(r'^\s+weight: (\d+)$').firstMatch(pubspec[i + 1])
          : null;
      declared[asset[1]!] = weight == null ? 400 : int.parse(weight[1]!);
    }
    expect(declared, isNotEmpty);
    final faults = <String>[];
    for (final MapEntry(key: path, value: weight) in declared.entries) {
      final actual = _weightClass(File(path).readAsBytesSync());
      if (actual != weight) faults.add('$path: declared $weight, is $actual');
      if (!path.endsWith('-${_names[actual]}.ttf')) {
        faults.add('$path: a $actual font is named -${_names[actual]}');
      }
    }
    expect(faults, isEmpty, reason: faults.join('\n'));
  });
}
