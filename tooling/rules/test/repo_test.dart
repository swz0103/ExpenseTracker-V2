import 'dart:io';

import 'package:rules/src/cli.dart';
import 'package:rules/src/config.dart';
import 'package:test/test.dart';

void main() {
  test('the real repository holds the committed baseline', () {
    final root = findRoot(Directory.current.path);
    final out = StringBuffer(), err = StringBuffer();
    final code = runCheck(const [], root: root, out: out, err: err);
    expect(code, 0, reason: err.toString());
  }, timeout: const Timeout(Duration(minutes: 3)));

  // packages/shell was left out of the scan, and no rule saw its code.
  test('every package of the repository is scanned', () {
    final root = findRoot(Directory.current.path);
    final packages =
        Process.runSync('git', [
              'ls-files',
              '*pubspec.yaml',
            ], workingDirectory: root).stdout
            as String;
    final unscanned =
        [
          for (final spec in packages.split('\n'))
            if (spec.isNotEmpty && !spec.startsWith('tooling/'))
              spec.substring(0, spec.length - '/pubspec.yaml'.length),
        ].where(
          (dir) => !scanRoots.any(
            (r) => '$dir/lib/'.startsWith('$r/') || r == '$dir/lib',
          ),
        );
    expect(unscanned, isEmpty);
  });
}
