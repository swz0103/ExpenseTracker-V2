import 'package:architecture_checks/coverage_floors.dart';
import 'package:architecture_checks/unloaded_files.dart';
import 'package:test/test.dart';

/// TST-04: a file of `lib/` no test loads counts as uncovered.
void main() {
  test('the lines a file would run: statements, expression bodies, '
      'initializers that are not constant', () {
    const source = '''
library;

import 'dart:math';

const limit = 3;
typedef Pair = (int, int);
abstract interface class Shape {
  double get area;
}

final made = DateTime.now();

class Box implements Shape {
  Box(this.side) : twice = side * 2;
  final double side;
  final double twice;
  static const unit = 1.0;

  @override
  double get area => side * side;

  double grow(double by) {
    if (by < 0) {
      return side;
    }
    var next = side + by;
    return max(next, limit.toDouble());
  }
}
''';
    expect(executableLines(source), {11, 14, 20, 23, 24, 26, 27});
  });

  test('a file of only directives, constants, typedefs and abstract '
      'declarations has nothing to run, as lcov leaves it out', () {
    expect(
      executableLines('''
library;
export 'a.dart';
const table = \'\'\'
a,b
\'\'\';
const retention = Duration(days: 30);
typedef Read = int Function(String);
abstract class A { int f(); }
enum E { a, b }
'''),
      isEmpty,
    );
  });

  test('an lcov path is read relative to the package either way it is '
      'written', () {
    expect(lcovPath('lib/a.dart', '/r/pkg'), 'lib/a.dart');
    expect(lcovPath('/r/pkg/lib/src/a.dart', '/r/pkg'), 'lib/src/a.dart');
    expect(lcovPath('/r/pkg/lib/src/a.dart', '/r/pkg/'), 'lib/src/a.dart');
  });

  test('a file the report leaves out and that would run code counts as '
      'uncovered; one with nothing to run does not', () {
    final unloaded = unloadedFiles(
      {
        'lib/loaded.dart': 'int f() => 1;\n',
        'lib/never.dart': 'int g() {\n  return 2;\n}\nint h() => 3;\n',
        'lib/consts.dart': 'const a = 1;\n',
      },
      {'lib/loaded.dart'},
    );
    expect(unloaded, {'lib/never.dart': 2});
    // 8 of 10 lines hit, and 2 more no test loaded: 8 of 12.
    final coverage = const LineCoverage(8, 10).withUnloaded(2);
    expect(coverage.total, 12);
    expect(coverage.hit, 8);
    expect(coverage.percent, closeTo(66.67, 0.01));
  });
}
