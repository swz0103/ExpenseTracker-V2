import 'dart:io';

import 'package:core/foundation_values.dart' show YearMonth;
import 'package:expense_tracker/src/app/module_pages.dart';
import 'package:expense_tracker/src/app/modules.dart';
import 'package:expense_tracker/src/core/navigation/nav.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kernel/kernel.dart';
import 'package:shell/points.dart';

/// The modules as the app installs them (review 46: 4, 7, 10).
void main() {
  test('each module installs once per registry', () {
    final c = Contributions();
    installModules(c, const ModuleHost());
    expect(c.of(ShellPoints.pages), isNotEmpty);
    // Installed twice into one registry: refused, not counted twice.
    expect(
      () => installModules(c, const ModuleHost()),
      throwsA(isA<DuplicateContribution>()),
    );
  });

  test("every module page core names by its key is a page a module adds "
      '(review 101, R101-5)', () {
    // Core spells each key alone, so it needs no module: a key renamed in
    // its module would leave 總覽 and 設定 opening nothing.
    final pages = ModulePages.installed();
    final named = [
      AppRoutes.investments,
      AppRoutes.budgets,
      AppRoutes.recurring,
      AppRoutes.captures,
      AppRoutes.recap(YearMonth(2026, 9)) as ModuleRoute,
    ];
    for (final route in named) {
      expect(pages.pageOf(route.page), isNotNull, reason: '${route.page}');
    }
    // Each of AppRoutes' module routes is among those checked above.
    final written = RegExp(r"ModuleRoute\((?:const )?PageKey\('([^']+)'\)")
        .allMatches(File('lib/src/core/navigation/nav.dart').readAsStringSync())
        .map((m) => PageKey(m[1]!))
        .toSet();
    expect(written, {for (final route in named) route.page});
  });
}
