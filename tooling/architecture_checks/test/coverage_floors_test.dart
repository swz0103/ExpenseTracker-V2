import 'dart:io';

import 'package:architecture_checks/coverage_floors.dart';
import 'package:test/test.dart';

const _lcov = '''
TN:
SF:lib/a.dart
DA:1,1
DA:2,0
DA:3,5
DA:4,0
LF:4
LH:2
end_of_record
SF:lib/b.dart
DA:1,0
DA:2,2
end_of_record
''';

void main() {
  group('parseLcov', () {
    test('counts hit and instrumented lines over all files', () {
      final coverage = parseLcov(_lcov);
      expect(coverage.total, 6);
      expect(coverage.hit, 3);
      expect(coverage.percent, 50);
    });

    test('a line merged from two records counts once, hit if either hit', () {
      final coverage = parseLcov(
        'SF:lib/a.dart\nDA:1,0\nend_of_record\n'
        'SF:lib/a.dart\nDA:1,3\nDA:2,0\nend_of_record\n',
      );
      expect(coverage.total, 2);
      expect(coverage.hit, 1);
    });

    test('ignores branch, function and malformed records', () {
      final coverage = parseLcov(
        'SF:lib/a.dart\nFN:1,main\nFNDA:1,main\nBRDA:1,0,0,1\nDA:x,1\n'
        'DA:5\nDA:6,1\nend_of_record\n',
      );
      expect(coverage.total, 1);
      expect(coverage.hit, 1);
    });

    test('an empty report is fully covered, not a division by zero', () {
      expect(parseLcov('').percent, 100);
    });

    test('handles Windows line endings', () {
      expect(parseLcov('SF:a\r\nDA:1,1\r\nDA:2,0\r\nend_of_record\r\n').hit, 1);
    });
  });

  group('mergeLcov', () {
    const one = 'SF:lib/b.dart\nDA:1,2\nDA:2,0\nLF:2\nLH:1\nend_of_record\n';
    const other =
        'SF:lib/a.dart\nDA:7,0\nLF:1\nLH:0\nend_of_record\n'
        'SF:lib/b.dart\nDA:2,1\nDA:1,1\nDA:3,0\nLF:3\nLH:2\nend_of_record\n';

    test('every file once, the hits of a line added up', () {
      expect(
        mergeLcov([one, other]),
        'SF:lib/a.dart\nDA:7,0\nLF:1\nLH:0\nend_of_record\n'
        'SF:lib/b.dart\nDA:1,3\nDA:2,1\nDA:3,0\nLF:3\nLH:2\nend_of_record\n',
      );
      expect(mergeLcov([other, one]), mergeLcov([one, other]));
    });

    test('read by class and function as by file: one report after the '
        'other would count the last share\'s hits alone', () {
      expect(hitsByLibPath(mergeLcov([other, one]))['lib/b.dart'], {
        1: 3,
        2: 1,
        3: 0,
      });
      expect(hitsByLibPath('$other$one')['lib/b.dart'], {1: 2, 2: 0});
    });
  });

  group('merge_coverage.dart', () {
    late Directory temp;
    setUp(() => temp = Directory.systemTemp.createTempSync('merge_coverage'));
    tearDown(() => temp.deleteSync(recursive: true));

    ProcessResult merge(List<String> reports) => Process.runSync(
      Platform.resolvedExecutable,
      ['run', 'bin/merge_coverage.dart', '${temp.path}/all.info', ...reports],
    );

    String report(String name, String text) =>
        (File('${temp.path}/$name')..writeAsStringSync(text)).path;

    test('a share without its report fails, and nothing is merged', () {
      final one = report('1', 'SF:lib/a.dart\nDA:1,1\nend_of_record\n');
      final run = merge([one, '${temp.path}/2']);
      expect(run.exitCode, 1);
      expect(run.stderr, contains('2 holds no coverage'));
      expect(merge([one, report('3', '')]).exitCode, 1);
      expect(File('${temp.path}/all.info').existsSync(), isFalse);

      final both = merge([
        one,
        report('2', 'SF:lib/a.dart\nDA:2,0\nend_of_record\n'),
      ]);
      expect(both.exitCode, 0, reason: '${both.stderr}');
      expect(
        parseLcov(File('${temp.path}/all.info').readAsStringSync()).percent,
        50,
      );
    });
  });

  group('checkFloors', () {
    test('passes at or above the floor', () {
      final results = checkFloors({'a': 80, 'b': 80}, {'a': 80.0, 'b': 81.5});
      expect(results.where((r) => r.failed), isEmpty);
    });

    test('fails below the floor', () {
      final result = checkFloors({'a': 80}, {'a': 79.9}).single;
      expect(result.belowFloor, isTrue);
      expect(result.toString(), contains('below the floor of 80%'));
    });

    test('fails when the package has no report', () {
      final result = checkFloors({'a': 80}, {'a': null}).single;
      expect(result.failed, isTrue);
      expect(result.toString(), contains('no coverage report'));
    });

    test('hints to raise the floor from 3 points above it', () {
      expect(checkFloors({'a': 80}, {'a': 82.9}).single.raiseHint, isFalse);
      final high = checkFloors({'a': 80}, {'a': 83.0}).single;
      expect(high.raiseHint, isTrue);
      expect(high.failed, isFalse);
      expect(high.toString(), contains('raise the floor'));
    });
  });

  group('coverageFigure', () {
    test('a report with no line says so', () {
      expect(coverageFigure('SF:lib/a.dart\nend_of_record\n'), '（lcov 沒有任何行）');
      expect(coverageFigure(''), '（lcov 沒有任何行）');
    });
    test('cuts to one decimal', () {
      expect(
        coverageFigure(
          'SF:lib/a.dart\nDA:1,1\nDA:2,0\nDA:3,4\nend_of_record\n',
        ),
        '66.6%',
      );
    });
  });

  group('hitsByLibPath', () {
    test('keys by the path from lib/ and leaves out a file outside one', () {
      final skipped = <String>[];
      final hits = hitsByLibPath(
        'SF:C:\\app\\lib\\a.dart\nDA:3,2\nend_of_record\n'
        'SF:/gen/plugin_registrant.dart\nDA:1,1\nend_of_record\n',
        skipped: skipped.add,
      );
      expect(hits, {
        'lib/a.dart': {3: 2},
      });
      expect(skipped, ['/gen/plugin_registrant.dart']);
    });
  });
}
