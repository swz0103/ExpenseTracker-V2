import 'dart:io';

import 'package:expense_tracker/src/app/module_pages.dart';
import 'package:expense_tracker/src/app/modules.dart';
import 'package:expense_tracker/src/core/navigation/nav.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kernel/kernel.dart';
import 'package:ledger_postings/rules/registry.dart';
import 'package:shell/points.dart';

/// The modules as the app installs them (review 46: 4, 7, 10).
void main() {
  int? one(String unit, BigInt amount, Day asOf) => 1;

  test('the app values first, then each module; once per registry', () {
    final c = Contributions();
    installModules(c, ModuleHost(valuer: one));
    expect(c.of(valuers), hasLength(1));
    expect(c.of(sheetClaims), isNotEmpty);
    // Installed twice into one registry: refused, not counted twice.
    expect(
      () => installModules(c, ModuleHost(valuer: one)),
      throwsA(isA<DuplicateContribution>()),
    );
    // For the screens alone, nothing is valued.
    final screens = Contributions();
    installModules(screens, const ModuleHost());
    expect(screens.of(valuers), isEmpty);
    expect(screens.of(ShellPoints.pages), isNotEmpty);
  });

  test('every amendment field a module adds has its amender, by one slot '
      'id (review 46, 7)', () {
    final c = Contributions();
    installModules(c, const ModuleHost());
    final registry = todaysIntents(
      scheduleOf: (_) => throw StateError('not read'),
    );
    final orphans = [
      for (final f in c.of(ShellPoints.composerFields))
        if (f.kinds == null && registry.amenderOf(f.slot.id) == null) f.slot.id,
    ];
    expect(orphans, isEmpty);
  });

  test("every module page core names by its key is a page a module adds "
      '(review 101, R101-5)', () {
    // Core spells each key alone, so it needs no module: a key renamed in
    // its module would leave 總覽 and 設定 opening nothing.
    final pages = ModulePages.installed();
    const named = [
      AppRoutes.investments,
      AppRoutes.budgets,
      AppRoutes.recurring,
    ];
    for (final route in named) {
      expect(pages.pageOf(route.page), isNotNull, reason: '${route.page}');
    }
    // Each of AppRoutes' module routes is among those checked above.
    final written = RegExp(r"ModuleRoute\(PageKey\('([^']+)'\)\)")
        .allMatches(File('lib/src/core/navigation/nav.dart').readAsStringSync())
        .map((m) => PageKey(m[1]!))
        .toSet();
    expect(written, {for (final route in named) route.page});
  });
}
