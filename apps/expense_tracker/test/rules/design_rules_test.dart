import 'package:flutter_test/flutter_test.dart';

import '../support/layout.dart';

/// The date-format rule: dates are written by the design system's display/date.dart.
/// It reads what strings are built of, so it stays a text match; the
/// design system's other rules (colours, sizes, buttons, retired widgets,
/// corners and gaps, motion, shared words) read the syntax tree, in
/// tooling/architecture_checks (app_syntax_test, app_design_syntax_test).
void main() {
  test('dates are written by display/date.dart, not built by hand', () {
    final handBuilt = RegExp(
      r'\.(month|year)\}/\$\{|\.month\} 月 \$\{|\.year\} 年 \$\{|'
      r'週\$\{weekdayNames\[\w+\.weekday',
    );
    for (final file in Layout.screenFiles()) {
      if (file.path.endsWith('design/lib/display/date.dart')) continue;
      final lines = file.readAsLinesSync();
      for (final (i, line) in lines.indexed) {
        expect(
          handBuilt.hasMatch(line),
          isFalse,
          reason: '${file.path}:${i + 1} builds a date: use dates.dart',
        );
      }
    }
  });
}
