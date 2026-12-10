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

  // With large text a space inside a figure, as in USD 1,250.00, is drawn
  // as one that does not break the line (U+00A0, `Unbroken.joined`). A
  // screen reader reads it as typed, but text copied from a SelectionArea
  // holds the U+00A0, which a spreadsheet does not read as a space. No
  // screen lets words be selected but the privacy policy's address; one
  // that does must copy the figures as typed first (review 132, LOW-4).
  test('no words are selectable but the privacy policy\'s address', () {
    final selectable = RegExp(r'\bSelectionArea\(|\bSelectableText(\.rich)?\(');
    for (final file in Layout.screenFiles()) {
      final short = Layout.shortPath(file.path);
      for (final (i, line) in file.readAsLinesSync().indexed) {
        if (!selectable.hasMatch(line)) continue;
        expect(
          short == 'app/about_legal.dart' &&
              line.contains('PrivacyWords.policyUrl'),
          isTrue,
          reason:
              '$short:${i + 1} makes words selectable: a figure copied '
              'from it holds U+00A0 with large text (Unbroken.joined)',
        );
      }
    }
  });
}
