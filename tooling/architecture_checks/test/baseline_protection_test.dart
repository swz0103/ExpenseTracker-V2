import 'dart:io';

import 'package:architecture_checks/baseline_protection.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

const _dir = 'apps/expense_tracker/test/baseline';

void main() {
  group('changedBaselineFiles', () {
    test('adding baseline files is always fine', () {
      expect(changedBaselineFiles('A\t$_dir/new_test.dart\n'), isEmpty);
    });

    test('modifying or deleting an existing baseline file is reported', () {
      final changed = changedBaselineFiles(
        'M\t$_dir/a_test.dart\nD\t$_dir/golden/b.json\nA\t$_dir/c_test.dart\n',
      );
      expect(changed, ['$_dir/a_test.dart', '$_dir/golden/b.json']);
    });

    test('files outside the baseline are ignored', () {
      expect(
        changedBaselineFiles(
          'M\tapps/expense_tracker/test/known_defects/a_test.dart\n'
          'D\tapps/expense_tracker/test/baseline_helpers.dart\n'
          'M\t$_dir.txt\n',
        ),
        isEmpty,
      );
    });

    test('a rename away from the baseline counts as a deletion', () {
      expect(changedBaselineFiles('R100\t$_dir/a_test.dart\tlib/a.dart\n'), [
        '$_dir/a_test.dart',
      ]);
    });

    test('a type change is reported and quoted paths are unquoted', () {
      expect(changedBaselineFiles('T\t"$_dir/\\344\\270\\255.json"\n'), [
        '$_dir/\\344\\270\\255.json',
      ]);
    });

    test('empty and malformed lines are skipped', () {
      expect(changedBaselineFiles('\n\nnonsense\n'), isEmpty);
    });
  });

  group('hasBaselineReason', () {
    test('finds the line among other commit messages', () {
      expect(
        hasBaselineReason(
          'Fix a bug\n\nBody\n\nBaseline-Change: rounding is now half-up\n\n'
          'Another commit\n',
        ),
        isTrue,
      );
    });

    test('needs a reason after the colon', () {
      expect(hasBaselineReason('Baseline-Change:\n'), isFalse);
      expect(hasBaselineReason('Baseline-Change:   \n'), isFalse);
    });

    test('needs to start a line', () {
      expect(hasBaselineReason('see Baseline-Change: x\n'), isFalse);
    });

    test('no commit message means no reason', () {
      expect(hasBaselineReason(''), isFalse);
    });
  });

  group('check_baseline_change.dart in a real repository', () {
    late Directory repo;
    late String base;
    final script = p.join(
      Directory.current.path,
      'bin',
      'check_baseline_change.dart',
    );

    String run(List<String> args) {
      final result = Process.runSync('git', [
        '-c',
        'user.name=t',
        '-c',
        'user.email=t@example.com',
        ...args,
      ], workingDirectory: repo.path);
      expect(result.exitCode, 0, reason: '${result.stderr}');
      return (result.stdout as String).trim();
    }

    void write(String path, String text) {
      File(p.join(repo.path, path))
        ..createSync(recursive: true)
        ..writeAsStringSync(text);
    }

    // Run from the temporary repository, resolving packages as this one does.
    ProcessResult check() => Process.runSync(Platform.resolvedExecutable, [
      '--packages=${p.join(Directory.current.path, '.dart_tool', 'package_config.json')}',
      script,
      base,
    ], workingDirectory: repo.path);

    setUp(() {
      repo = Directory.systemTemp.createTempSync('baseline-');
      run(['init', '-q']);
      write('$_dir/old.txt', 'v1');
      run(['add', '-A']);
      run(['commit', '-qm', 'base']);
      base = run(['rev-parse', 'HEAD']);
    });

    tearDown(() => repo.deleteSync(recursive: true));

    test('adding a baseline file passes', () {
      write('$_dir/new.txt', 'x');
      run(['add', '-A']);
      run(['commit', '-qm', 'add']);
      expect(check().exitCode, 0);
    });

    test('modifying one fails without a reason and passes with one', () {
      write('$_dir/old.txt', 'v2');
      run(['commit', '-qam', 'change']);
      final failed = check();
      expect(failed.exitCode, 1);
      expect(failed.stderr, contains('$_dir/old.txt'));
      run(['commit', '-q', '--allow-empty', '-m', 'why\n\nBaseline-Change: x']);
      expect(check().exitCode, 0);
    });

    test('deleting one without a reason fails', () {
      File(p.join(repo.path, _dir, 'old.txt')).deleteSync();
      run(['commit', '-qam', 'delete']);
      expect(check().exitCode, 1);
    });
  });

  group('loosened', () {
    test('a count of findings may only fall, a new one is a rise', () {
      const before = '{"B3-clock": {"a.dart": 2}, "A4": {}}';
      expect(
        loosened(RatchetKind.counts, before, '{"B3-clock": {"a.dart": 1}}'),
        isEmpty,
      );
      expect(
        loosened(
          RatchetKind.counts,
          before,
          '{"B3-clock": {"a.dart": 3}, "A4": {"b.dart": 1}}',
        ),
        ['B3-clock a.dart: 2 -> 3', 'A4 b.dart: 0 -> 1'],
      );
    });

    test('a floor may only rise, and none may go', () {
      const before = '{"core": 90, "domain": 80}';
      expect(
        loosened(RatchetKind.floors, before, '{"core": 91, "domain": 80}'),
        isEmpty,
      );
      expect(loosened(RatchetKind.floors, before, '{"core": 89}'), [
        'core: 90 -> 89',
        'domain: 80 -> gone',
      ]);
      expect(loosened(RatchetKind.floors, before, ''), [
        'core: 90 -> gone',
        'domain: 80 -> gone',
      ]);
    });

    test('a list may only lose lines; comments are not counted', () {
      const before = '# a note\nmain.dart::main\nx.dart::y\n';
      expect(
        loosened(RatchetKind.lines, before, '# changed note\nx.dart::y\n'),
        isEmpty,
      );
      expect(loosened(RatchetKind.lines, before, 'x.dart::y\nz.dart::w\n'), [
        '+ z.dart::w',
      ]);
    });

    test('a file the base does not have loosens nothing', () {
      expect(loosened(RatchetKind.floors, null, '{}'), isEmpty);
    });

    test('every ratchet file is in the repository', () {
      final root = p.normalize(p.join(Directory.current.path, '..', '..'));
      for (final path in ratchetFiles.keys) {
        expect(File(p.join(root, path)).existsSync(), isTrue, reason: path);
      }
    });
  });
}
