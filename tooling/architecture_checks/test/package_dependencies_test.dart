import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

/// What each package of the core may list among its dependencies (path
/// dependencies, by folder): the direction every arrow of
/// docs/architecture.md 模組 points. A package not named here fails the
/// test until it is: its place is a decision, not an accident. The
/// ledger's subject packages are in an order (trade_costs, entries,
/// postings): each may list only those before it.
const corePackages = {
  'packages/core': <String>{},
  'packages/domain': {'packages/core'},
  'packages/kernel': {'packages/core'},
  // The screens' contribution points, on the design system (its
  // SettingTopic, ARC-02).
  'packages/shell': {
    'packages/design',
    'packages/kernel',
    'packages/ledger/entries',
  },
  // The design system knows no ledger (ARC-02): only core.
  'packages/design': {'packages/core'},
  'packages/ledger/trade_costs': {'packages/core'},
  'packages/ledger/entries': {'packages/core', 'packages/ledger/trade_costs'},
  // What an account is (D142): beside entries, with the card schedules of
  // domain; shared with the modules.
  'packages/ledger/accounts': {
    'packages/core',
    'packages/domain',
    'packages/ledger/entries',
  },
  'packages/ledger/postings': {
    'packages/core',
    'packages/domain',
    'packages/kernel',
    'packages/ledger/entries',
    'packages/ledger/trade_costs',
  },
  'infrastructure/storage': {'packages/kernel'},
  'infrastructure/vault': {'infrastructure/storage'},
  'infrastructure/market': {'packages/core'},
};

/// What a module may list (D132): the core (`packages/core`, the
/// journal's `packages/kernel`) and the shared data-type packages
/// (`packages/domain`, `packages/ledger/entries`, and since D142 the
/// account record's `packages/ledger/accounts`), with the screens'
/// `packages/shell` and the design system `packages/design`; never
/// another module, the ledger's posting or trade-cost packages, the data
/// packages or the app.
const moduleMayList = {
  'packages/core',
  'packages/kernel',
  'packages/domain',
  'packages/ledger/entries',
  'packages/ledger/accounts',
  'packages/shell',
  'packages/design',
};

/// The app: the one file that names a module's feature.
const compositionRoot = 'lib/src/app/modules.dart';

/// What the app's `lib/` imports of each module (ARC-05, ADR-0016): its
/// entry files, the module's [mainEntry] and, at the composition root
/// only, [featureEntry]. A module's insides are under `lib/src/`, which
/// nothing outside the module imports; what an entry exports is the
/// module's surface, and adding an export is a decision about it. An
/// entry the app no longer imports is taken off (the list only shrinks).
/// While the modules move to `lib/src/` one by one, one not yet moved
/// lists the libraries the app imports, as before.
const moduleSurface = {
  'ledger_budgets': {
    'calc/budget_service.dart',
    'calc/budget_status.dart',
    'feature/budgets_book.dart',
    'feature/budgets_module.dart',
    'model/budget_book.dart',
    'model/words.dart',
  },
  'ledger_cards': {
    'feature/cards_looks.dart',
    'feature/cards_module.dart',
    'model/card_book.dart',
  },
  'ledger_import_export': {
    'calc/export_file.dart',
    'calc/import_file.dart',
    'calc/invoice_qr.dart',
    'calc/invoices.dart',
    'feature/import_export_module.dart',
    'feature/import_looks.dart',
    'model/import_book.dart',
    'model/import_reads.dart',
    'model/words.dart',
  },
  'ledger_investments': {
    'calc/returns.dart',
    'feature/investments_module.dart',
    'model/investments_book.dart',
    'model/trade_reads.dart',
  },
  'ledger_loans': {
    'calc/loan_plan.dart',
    'calc/loan_progress.dart',
    'feature/loans_module.dart',
    'model/debts_reads.dart',
    'model/rate.dart',
    'model/words.dart',
  },
  'ledger_recurring': {
    'calc/recurring_schedule.dart',
    'feature/recurring_looks.dart',
    'feature/recurring_module.dart',
    'model/recurring_reads.dart',
    'model/words.dart',
  },
  'ledger_reports': {
    'calc/period_tally.dart',
    'feature/report_book.dart',
    'feature/reports_module.dart',
    'model/report_reads.dart',
  },
};

/// A module's entry for the app's `lib/`, named after the package
/// (`ledger_budgets.dart`): its reads, values, calculations and words,
/// exported from `src/calc/` and `src/model/` only, so no page.
String mainEntry(String name) => '$name.dart';

/// A module's entry for the composition root: its `install` and the looks
/// the app gives it.
const featureEntry = 'feature.dart';

/// A module's entry for tests outside it (the app's scenarios, gates and
/// baselines): what they check that the app's `lib/` does not use. Never
/// imported by the app's `lib/`.
const testingEntry = 'testing.dart';

/// The entry files a module [name] may have, directly under its `lib/`.
Set<String> entriesOf(String name) => {
  mainEntry(name),
  featureEntry,
  testingEntry,
};

/// Whether [module] has moved its insides to `lib/src/` (ADR-0016).
bool moved(String module) =>
    Directory(p.join(root, module, 'lib', 'src')).existsSync();

final root = p.normalize(p.join(Directory.current.path, '..', '..'));

String _rel(String path) => p.relative(path, from: root).replaceAll(r'\', '/');

/// Every package folder (one with a pubspec.yaml) under [dirs].
List<String> packagesUnder(List<String> dirs) => [
  for (final dir in dirs)
    if (Directory(p.join(root, dir)).existsSync())
      for (final f in Directory(p.join(root, dir)).listSync(recursive: true))
        if (f is File &&
            p.basename(f.path) == 'pubspec.yaml' &&
            !f.path.contains('${p.separator}.dart_tool${p.separator}') &&
            !f.path.contains('${p.separator}build${p.separator}'))
          _rel(p.dirname(f.path)),
]..sort();

/// The package's name and its path dependencies (normal and dev), as
/// folders from the repository's root.
(String, Set<String>) pubspecOf(String package) {
  final yaml = loadYaml(
    File(p.join(root, package, 'pubspec.yaml')).readAsStringSync(),
  ) as YamlMap;
  final deps = <String>{};
  for (final section in ['dependencies', 'dev_dependencies']) {
    final map = yaml[section];
    if (map is! YamlMap) continue;
    for (final value in map.values) {
      if (value is YamlMap && value['path'] is String) {
        deps.add(
          _rel(p.normalize(p.join(root, package, value['path'] as String))),
        );
      }
    }
  }
  return (yaml['name'] as String, deps);
}

/// The package's path dependencies by name, each with whether it is a
/// dev dependency.
Map<String, bool> pathDependenciesOf(String package) {
  final yaml = loadYaml(
    File(p.join(root, package, 'pubspec.yaml')).readAsStringSync(),
  ) as YamlMap;
  return {
    for (final (section, dev) in [
      ('dependencies', false),
      ('dev_dependencies', true),
    ])
      if (yaml[section] case final YamlMap map)
        for (final MapEntry(:key, :value) in map.entries)
          if (value is YamlMap && value['path'] is String) key as String: dev,
  };
}

/// Each import, export and part directive of [code], as its kind and URI,
/// read from the syntax tree: a URI in a string (a test's fixture) is not
/// a directive.
List<(String, String)> directivesOf(String code) => [
  for (final d in parseString(
    content: code,
    throwIfDiagnostics: false,
  ).unit.directives)
    if (d case UriBasedDirective(uri: StringLiteral(:final stringValue?)))
      (
        switch (d) {
          ImportDirective() => 'import',
          ExportDirective() => 'export',
          _ => 'part',
        },
        stringValue,
      ),
];

/// Whether a Dart file under [dirs] of [package] imports or exports
/// `package:<name>/`.
bool importsUnder(String package, List<String> dirs, String name) {
  final uri = RegExp('[\'"]package:$name/');
  for (final dir in dirs) {
    final folder = Directory(p.join(root, package, dir));
    if (!folder.existsSync()) continue;
    for (final f in folder.listSync(recursive: true)) {
      if (f is File &&
          f.path.endsWith('.dart') &&
          uri.hasMatch(f.readAsStringSync())) {
        return true;
      }
    }
  }
  return false;
}

void main() {
  final modules = packagesUnder(['modules']);

  test('every core package lists only what it may', () {
    final offenders = <String>[];
    final unknown = <String>[];
    for (final package in packagesUnder(['packages', 'infrastructure'])) {
      final allowed = corePackages[package];
      if (allowed == null) {
        unknown.add(package);
        continue;
      }
      for (final dep in pubspecOf(package).$2) {
        if (!allowed.contains(dep)) offenders.add('$package -> $dep');
      }
    }
    expect(unknown, isEmpty, reason: 'declare its place in corePackages');
    expect(offenders, isEmpty);
    // Every declared package is there: the table does not go stale.
    expect(
      corePackages.keys.where(
        (k) => !File(p.join(root, k, 'pubspec.yaml')).existsSync(),
      ),
      isEmpty,
    );
  });

  test('every path dependency a package lists, it imports', () {
    // A dependency nothing imports still rebuilds and retests the package
    // when it changes, and draws an arrow in docs/architecture.md that
    // the code does not have (review 158: the shell listed core). A
    // dependency is imported from lib/ or bin/; a dev dependency from
    // anywhere the package's Dart is.
    final unused = <String>[
      for (final package in packagesUnder([
        'packages',
        'infrastructure',
        'modules',
        'apps',
        'tooling',
      ]))
        for (final MapEntry(key: name, value: dev) in pathDependenciesOf(
          package,
        ).entries)
          if (!importsUnder(
            package,
            dev
                ? ['lib', 'bin', 'test', 'integration_test', 'test_driver']
                : ['lib', 'bin'],
            name,
          ))
            '$package -> $name',
    ];
    expect(unused, isEmpty, reason: 'take it off the pubspec and the graph');
  });

  test('the design system reaches no ledger, however far down', () {
    // Each path dependency, and each of theirs: what a change to the
    // ledger's records rebuilds and what the design system's tests need
    // (ARC-02: it once listed the shell for one type, and with it the
    // kernel and the ledger's entries).
    final reached = <String>{};
    final open = ['packages/design'];
    while (open.isNotEmpty) {
      for (final dep in pubspecOf(open.removeLast()).$2) {
        if (reached.add(dep)) open.add(dep);
      }
    }
    expect(reached, isNot(contains('packages/shell')));
    expect(reached, isNot(contains('packages/kernel')));
    expect(reached.where((d) => d.startsWith('packages/ledger/')), isEmpty);
    expect(reached, {'packages/core'});
  });

  test('a module lists only the core, the shell and the design system, '
      'never another module', () {
    expect(
      modules,
      containsAll([
        'modules/loans',
        'modules/reports',
        'modules/import_export',
        'modules/budgets',
        'modules/recurring',
        'modules/cards',
        'modules/investments',
      ]),
    );
    final offenders = <String>[
      for (final module in modules)
        for (final dep in pubspecOf(module).$2)
          if (!moduleMayList.contains(dep)) '$module -> $dep',
    ];
    expect(offenders, isEmpty);
    // Exactly D132's list, with D142's accounts: a package added to it is
    // a decision.
    expect(moduleMayList, {
      'packages/core',
      'packages/kernel',
      'packages/domain',
      'packages/ledger/entries',
      'packages/ledger/accounts',
      'packages/shell',
      'packages/design',
    });
    expect(moduleMayList.contains('packages/ledger/postings'), isFalse);
    expect(moduleMayList.contains('modules/cards'), isFalse);
  });

  test('a module is lib/src/calc, lib/src/feature, its entries and test', () {
    final missing = <String>[
      for (final module in modules)
        for (final dir in [
          if (moved(module)) ...[
            'lib/src/calc',
            'lib/src/feature',
            'lib/${mainEntry(pubspecOf(module).$1)}',
            'lib/$featureEntry',
          ] else ...[
            'lib/calc',
            'lib/feature',
          ],
          'test',
        ])
          if (FileSystemEntity.typeSync(p.join(root, module, dir)) ==
              FileSystemEntityType.notFound)
            '$module/$dir',
    ];
    expect(missing, isEmpty);
  });

  test("a module's lib is its entries, which only export, and src", () {
    final offenders = <String>[];
    var entries = 0;
    for (final module in modules.where(moved)) {
      final name = pubspecOf(module).$1;
      for (final f in Directory(p.join(root, module, 'lib')).listSync()) {
        final base = p.basename(f.path);
        if (f is Directory && base == 'src') continue;
        if (f is! File || !entriesOf(name).contains(base)) {
          offenders.add('$module/lib/$base is not an entry');
          continue;
        }
        entries++;
        for (final directive in directivesOf(f.readAsStringSync())) {
          final (kind, uri) = directive;
          if (kind != 'export' || !uri.startsWith('src/')) {
            offenders.add('$module/lib/$base: $kind $uri');
          } else if (base == mainEntry(name) &&
              !uri.startsWith('src/calc/') &&
              !uri.startsWith('src/model/')) {
            // No page through the app's entry: pages come in through the
            // contribution points.
            offenders.add('$module/lib/$base exports $uri');
          } else if (!File(p.join(root, module, 'lib', uri)).existsSync()) {
            offenders.add('$module/lib/$base exports missing $uri');
          }
        }
      }
    }
    expect(offenders, isEmpty);
    expect(entries, greaterThanOrEqualTo(2 * modules.where(moved).length));
  });

  test("outside a module, nothing imports its insides", () {
    // The app (lib and tests), the packages, the other modules and the
    // tools: `package:<module>/` names an entry file, never `src/`.
    final byName = {for (final m in modules) pubspecOf(m).$1: m};
    final uri = RegExp('^package:(${byName.keys.join('|')})/(.+)\$');
    final offenders = <String>[];
    var seen = 0;
    for (final dir in [
      'apps',
      'packages',
      'infrastructure',
      'modules',
      'tooling',
    ]) {
      for (final f in Directory(p.join(root, dir)).listSync(recursive: true)) {
        if (f is! File ||
            !f.path.endsWith('.dart') ||
            f.path.contains('${p.separator}.dart_tool${p.separator}') ||
            f.path.contains('${p.separator}build${p.separator}')) {
          continue;
        }
        final path = _rel(f.path);
        for (final (_, directive) in directivesOf(f.readAsStringSync())) {
          final m = uri.firstMatch(directive);
          if (m == null) continue;
          final (name, library) = (m[1]!, m[2]!);
          final module = byName[name]!;
          if (path.startsWith('$module/') || !moved(module)) continue;
          seen++;
          if (!entriesOf(name).contains(library)) {
            offenders.add('$path imports $name/$library');
          }
        }
      }
    }
    expect(offenders, isEmpty, reason: 'import the entry, or export from it');
    expect(seen, modules.any(moved) ? greaterThan(0) : 0);
  });

  test("the app imports only a module's surface, which only shrinks", () {
    final names = {for (final m in modules) pubspecOf(m).$1};
    expect(moduleSurface.keys.toSet(), names, reason: 'one entry a module');
    final app = p.join(root, 'apps', 'expense_tracker', 'lib');
    final used = <String, Set<String>>{for (final n in names) n: {}};
    final offenders = <String>[];
    final uri = RegExp('[\'"]package:(${names.join('|')})/([^\'"]+)[\'"]');
    for (final f in Directory(app).listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final path = p.relative(f.path, from: app).replaceAll(r'\', '/');
      for (final m in uri.allMatches(f.readAsStringSync())) {
        final (name, library) = (m[1]!, m[2]!);
        used[name]!.add(library);
        if (!moduleSurface[name]!.contains(library)) {
          offenders.add('lib/$path imports $name/$library');
        }
        if (library == testingEntry) {
          offenders.add('lib/$path imports $name/$testingEntry');
        }
      }
    }
    expect(
      offenders,
      isEmpty,
      reason: "import what the module's surface has, or decide to widen it",
    );
    final unused = [
      for (final MapEntry(key: name, value: libraries) in moduleSurface.entries)
        for (final library in libraries)
          if (!used[name]!.contains(library)) '$name/$library',
    ];
    expect(unused, isEmpty, reason: 'no longer imported: take it off');
    // Every library named is there.
    final missing = [
      for (final module in modules)
        for (final library in moduleSurface[pubspecOf(module).$1]!)
          if (!File(p.join(root, module, 'lib', library)).existsSync())
            '$module/lib/$library',
    ];
    expect(missing, isEmpty);
    // A moved module's surface is its entries for the app.
    final notEntries = [
      for (final module in modules.where(moved))
        for (final library in moduleSurface[pubspecOf(module).$1]!)
          if (library != mainEntry(pubspecOf(module).$1) &&
              library != featureEntry)
            '${pubspecOf(module).$1}/$library',
    ];
    expect(notEntries, isEmpty, reason: 'list only the entries');
  });

  test("the app reaches a module's feature only at its composition root", () {
    final names = [for (final m in modules) pubspecOf(m).$1];
    final app = p.join(root, 'apps', 'expense_tracker');
    final offenders = <String>[];
    var rooted = 0;
    for (final f in Directory(p.join(app, 'lib')).listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final path = p.relative(f.path, from: app).replaceAll(r'\', '/');
      final text = f.readAsStringSync();
      for (final name in names) {
        // Either quote, an import or an export (review 46, 13).
        if (!RegExp('[\'"]package:$name/(feature/|$featureEntry)')
            .hasMatch(text)) {
          continue;
        }
        if (path == compositionRoot) {
          rooted++;
        } else {
          offenders.add('$path imports $name/feature');
        }
      }
    }
    expect(offenders, isEmpty);
    expect(rooted, names.length, reason: 'each module installed at the root');
  });
}
