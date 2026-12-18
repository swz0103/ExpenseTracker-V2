import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// tool/glyphs.py writes packages/design/lib/glyphs.dart: what it writes
/// now is the file committed, so running it after changing one icon
/// changes only that icon, and never leaves the app unable to build.
void main() {
  test('tool/glyphs.py writes the glyphs.dart that is committed', () async {
    const script = '''
import sys
sys.path.insert(0, 'tool')
import glyphs
sys.stdout.write(glyphs.dart())
''';
    final result = await Process.run('python3', ['-c', script]);
    expect(result.exitCode, 0, reason: '${result.stderr}');
    final committed = File('../../packages/design/lib/glyphs.dart')
        .readAsStringSync();
    expect(
      result.stdout,
      committed,
      reason: 'run python3 tool/glyphs.py and commit its glyphs.dart',
    );
  });
}
