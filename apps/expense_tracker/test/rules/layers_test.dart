import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../support/layout.dart';
import '../support/rule_exceptions.dart';

/// An import or export of a package's library: the package, and the path
/// in it. Up to the closing quote, so a directive dart format wraps onto
/// a second line counts too (review 92, R92-6).
final packageDirective = RegExp(
  r"^(?:import|export) 'package:([a-z_]+)/([^']+)'",
  multiLine: true,
);

/// Every library under `lib/src`, with the app libraries it imports or
/// exports, as paths from the app folder.
Map<String, List<String>> appImports() => {
  for (final file in Directory(Layout.src).listSync(recursive: true))
    if (file is File && file.path.endsWith('.dart'))
      file.uri.path: libraryImports(file.uri.path),
};

/// The app libraries the library at [path] (from the app folder) imports
/// or exports, as paths from the app folder.
List<String> libraryImports(String path) {
  final directive = RegExp(
    // Up to the closing quote: a directive dart format wraps onto a
    // second line counts too (review 92, R92-6).
    r"^(?:import|export) '([^']+)'",
    multiLine: true,
  );
  return [
    for (final match in directive.allMatches(File(path).readAsStringSync()))
      if (match[1]!.startsWith('package:expense_tracker/'))
        'lib/${match[1]!.substring('package:expense_tracker/'.length)}'
      else if (!match[1]!.contains(':'))
        File(path).parent.uri.resolve(match[1]!).path,
  ];
}

/// The app's layers, as docs/architecture.md sets them out:
///
/// - `core/`: what every feature shares, in six parts that each may use
///   only those listed for it below; it knows no feature and not how the
///   app is put together.
/// - `features/<name>/`: one feature each, in `model/`, `forms/` and
///   `ui/`; may use `core/`, and another feature's `model/` and
///   `forms/` but never its `ui/`; no two features need each other.
/// - `app/`: puts the app together; may use everything.
void main() {
  final imports = appImports();
  const screens = [...Layout.screenFolders, ...Layout.paintingDirs];
  String feature(String path) =>
      RegExp('${Layout.featuresDir}([^/]+)/').firstMatch(path)?[1] ?? '';

  test('every library sits in core, a feature or the app', () {
    for (final path in imports.keys) {
      expect(
        RegExp('^${Layout.src}/(core|app|features/[a-z_]+)/').hasMatch(path),
        isTrue,
        reason: path,
      );
    }
  });

  test('core knows no feature and not the app', () {
    for (final MapEntry(key: file, value: uris) in imports.entries) {
      if (!file.startsWith(Layout.coreDir)) continue;
      for (final uri in uris) {
        expect(
          uri.startsWith(Layout.featuresDir) || uri.startsWith(Layout.appDir),
          isFalse,
          reason: '$file imports $uri',
        );
      }
    }
  });

  test('R92-6: a directive wrapped onto two lines is read', () {
    const source = '''
export 'package:ledger_loans/model/loan_terms.dart'
    show LoanAnchor, LoanTerms;
import 'package:ledger_reports/a.dart' as a;
export 'package:ledger_loans/b.dart' show B;
''';
    expect(
      [for (final m in packageDirective.allMatches(source)) '${m[1]}/${m[2]}'],
      [
        'ledger_loans/model/loan_terms.dart',
        'ledger_reports/a.dart',
        'ledger_loans/b.dart',
      ],
    );
  });

  test('core needs no module: a module may be removed without breaking '
      'it (review 86, R86-4; review 101, R101-1)', () {
    // Every module package, by the name its pubspec gives it.
    final modules = {
      for (final m in Directory('../../modules').listSync())
        if (File('${m.path}/pubspec.yaml').existsSync())
          RegExp(
            r'^name: (\S+)',
            multiLine: true,
          ).firstMatch(File('${m.path}/pubspec.yaml').readAsStringSync())![1]!,
    };
    expect(modules, containsAll(['ledger_loans', 'ledger_reports']));
    // Core, and every app library it reaches: an app library outside
    // lib/src (`lib/design_system/`) would not be seen by core's own
    // imports alone (R101-1).
    final reached = {
      for (final file in imports.keys)
        if (file.startsWith(Layout.coreDir)) file,
    };
    final todo = [...reached];
    while (todo.isNotEmpty) {
      final file = todo.removeLast();
      for (final uri in imports[file] ?? libraryImports(file)) {
        if (reached.add(uri)) todo.add(uri);
      }
    }
    expect(reached, isNotEmpty);
    final found = <String>{};
    for (final file in reached) {
      for (final m in packageDirective.allMatches(
        File(file).readAsStringSync(),
      )) {
        if (modules.contains(m[1])) found.add('$file -> ${m[1]}/${m[2]}');
      }
    }
    expect(found, isEmpty, reason: 'core imports modules');
  });

  test('features do not reach into how the app is put together', () {
    for (final MapEntry(key: file, value: uris) in imports.entries) {
      if (!file.startsWith(Layout.featuresDir)) continue;
      for (final uri in uris) {
        expect(uri.startsWith(Layout.appDir), isFalse, reason: '$file: $uri');
      }
    }
  });

  test('the ledger needs no screens; models need no screens', () {
    for (final MapEntry(key: file, value: uris) in imports.entries) {
      final model =
          file.startsWith(Layout.ledgerDir) ||
          file.contains(Layout.modelFolder);
      if (!model) continue;
      for (final uri in uris) {
        expect(screens.any(uri.contains), isFalse, reason: '$file: $uri');
      }
      // Of the design system, only how amounts and dates are written and
      // the shared words: the rest paints.
      final design = RegExp("^(?:import|export) '(package:design/[^']+)'");
      for (final line in File(file).readAsLinesSync()) {
        final uri = design.firstMatch(line)?[1];
        if (uri == null) continue;
        expect(
          Layout.designPlain.any(uri.startsWith),
          isTrue,
          reason: '$file: $uri',
        );
      }
    }
  });

  test('a model paints nothing: of Flutter, only foundation (review 93, '
      'R93-9)', () {
    final flutter = RegExp(
      r"^import '(package:flutter/[^']+|dart:ui)'",
      multiLine: true,
    );
    var models = 0;
    for (final file in imports.keys) {
      if (!file.contains(Layout.modelFolder)) continue;
      models++;
      final text = File(file).readAsStringSync();
      if (excusedFile(text.split('\n'), 'models paint nothing')) continue;
      for (final m in flutter.allMatches(text)) {
        expect(
          m[1],
          'package:flutter/foundation.dart',
          reason: '$file: ${m[1]}',
        );
      }
    }
    // A rule that saw no model proves nothing.
    expect(models, greaterThan(50));
  });

  test('the ledger paints nothing: of Flutter, only foundation', () {
    // ChangeNotifier and ValueNotifier are plain Dart; colours are ARGB
    // ints, made into a Color by the page that paints them.
    final flutter = RegExp(r"import '(package:flutter/[^']+|dart:ui)'");
    for (final f in Directory(Layout.ledgerDir).listSync(recursive: true)) {
      if (f is! File) continue;
      for (final m in flutter.allMatches(f.readAsStringSync())) {
        expect(
          m[1],
          'package:flutter/foundation.dart',
          reason: '${f.path}: ${m[1]}',
        );
      }
    }
  });

  test('the ledger keeps to itself, and the book knows no storage', () {
    for (final MapEntry(key: file, value: uris) in imports.entries) {
      if (!file.startsWith(Layout.ledgerDir)) continue;
      for (final uri in uris) {
        final inside =
            uri.startsWith(Layout.ledgerDir) ||
            Layout.ledgerMayImport.any(uri.startsWith);
        expect(inside, isTrue, reason: '$file: $uri');
        if (file != Layout.storageFile) {
          expect(uri, isNot(Layout.storageFile), reason: file);
        }
      }
    }
  });

  test('inside the ledger, each folder uses only those below it', () {
    String? layerOf(String path) {
      final inside = path.substring(Layout.ledgerDir.length);
      for (final layer in Layout.ledgerLayers) {
        if (inside.startsWith(layer)) return layer;
      }
      return Layout.ledgerHelpers.contains(inside) ? 'helper' : null;
    }

    var checked = 0;
    for (final MapEntry(key: file, value: uris) in imports.entries) {
      if (!file.startsWith(Layout.ledgerDir)) continue;
      final layer = layerOf(file);
      if (layer == null) continue; // persistence/ and ledger.dart: below
      final below = layer == 'helper'
          ? const ['models/']
          : Layout.ledgerLayers.sublist(0, Layout.ledgerLayers.indexOf(layer));
      for (final uri in uris) {
        if (!uri.startsWith(Layout.ledgerDir)) continue;
        checked++;
        final inside = uri.substring(Layout.ledgerDir.length);
        final allowed =
            layerOf(uri) == layer ||
            below.any(inside.startsWith) ||
            (layer != 'helper' && Layout.ledgerHelpers.contains(inside)) ||
            (layer == 'commands/' && Layout.commandsMayUse.contains(inside));
        expect(allowed, isTrue, reason: '$file uses $uri');
      }
    }
    // A rule that saw no import proves nothing.
    expect(checked, greaterThan(50));
  });

  test('persistence puts the book together beneath the commands: it '
      'uses no command, and the batch the commands hand it needs only the '
      'models (review 93, R93-10)', () {
    var checked = 0;
    for (final MapEntry(key: file, value: uris) in imports.entries) {
      final at = '${Layout.ledgerDir}${Layout.persistenceDir}';
      if (!file.startsWith(at)) continue;
      final inside = file.substring(Layout.ledgerDir.length);
      for (final uri in uris) {
        if (!uri.startsWith(Layout.ledgerDir)) continue;
        checked++;
        final target = uri.substring(Layout.ledgerDir.length);
        expect(target, isNot(startsWith('commands/')), reason: '$file: $uri');
        if (Layout.commandsMayUse.contains(inside)) {
          expect(
            target.startsWith('models/') ||
                Layout.commandsMayUse.contains(target),
            isTrue,
            reason: '$file: $uri',
          );
        }
      }
    }
    expect(checked, greaterThan(20));
  });

  test('the ledger keeps no words for the person: core/messages does', () {
    // Data the book itself holds (category names), and labels for the
    // diagnostics log, are allowed in a file marked `Exception to ledger
    // words` (rule_exceptions.dart).
    final words = RegExp(r"'[^']*[一-鿿][^']*'");
    for (final f in Directory(Layout.ledgerDir).listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final lines = f.readAsLinesSync();
      if (excusedFile(lines, 'ledger words')) continue;
      for (final (i, line) in lines.indexed) {
        if (line.trimLeft().startsWith('//')) continue;
        expect(words.hasMatch(line), isFalse, reason: '${f.path}:${i + 1}');
      }
    }
  });

  test('a sum of prices or rates is worked out in whole numbers', () {
    // A double holds 662.05 only nearly, so a product that lands on a
    // half can round the wrong way: core/fx/fixed_point.dart does it.
    final rounded = RegExp(r'\(([^()]*)\)\.round\(\)');
    final money = RegExp(
      r'\b(price|rate|move|shares|close)\b',
      caseSensitive: false,
    );
    for (final file in Layout.screenFiles()) {
      for (final (i, line) in file.readAsLinesSync().indexed) {
        for (final m in rounded.allMatches(line)) {
          final sum = m[1]!;
          expect(
            sum.contains(RegExp('[*/]')) && money.hasMatch(sum),
            isFalse,
            reason: '${file.path}:${i + 1}: use timesPrice or divideRounded',
          );
        }
      }
    }
  });

  test('the ledger is in libraries of their own, not part files', () {
    for (final f in Directory(Layout.ledgerDir).listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      expect(
        RegExp(r'^part (of )?', multiLine: true).hasMatch(f.readAsStringSync()),
        isFalse,
        reason: f.path,
      );
    }
  });

  test('a feature has only model, ui and forms folders', () {
    for (final path in imports.keys) {
      final name = feature(path);
      if (name.isEmpty) continue;
      final inside = path.substring('${Layout.featuresDir}$name/'.length);
      expect(
        RegExp('^(${Layout.featureFolders.join('|')})/').hasMatch(inside),
        isTrue,
        reason: path,
      );
    }
  });

  test('only the preview reaches the made-up book', () {
    for (final MapEntry(key: file, value: uris) in imports.entries) {
      if (file.startsWith(Layout.demoDir)) continue;
      for (final uri in uris) {
        expect(uri.contains('/demo/'), isFalse, reason: '$file: $uri');
      }
    }
  });

  test('core is in its parts, each using only those below it', () {
    // What each part of core may import from core, besides itself.
    const allowed = Layout.coreParts;
    for (final MapEntry(key: file, value: uris) in imports.entries) {
      if (!file.startsWith(Layout.coreDir)) continue;
      final inside = file.substring(Layout.coreDir.length);
      final part = inside.split('/').first;
      expect(allowed.containsKey(part), isTrue, reason: file);
      for (final uri in uris) {
        if (!uri.startsWith(Layout.coreDir)) continue;
        final target = uri.substring(Layout.coreDir.length);
        final ok =
            target.startsWith('$part/') ||
            allowed[part]!.any(
              (other) => target == other || target.startsWith('$other/'),
            );
        expect(ok, isTrue, reason: '$file imports $uri');
      }
    }
  });

  test("a feature borrows another's model and forms, never its pages", () {
    for (final MapEntry(key: file, value: uris) in imports.entries) {
      final from = feature(file);
      if (from.isEmpty) continue;
      for (final uri in uris) {
        final to = feature(uri);
        if (to.isEmpty || to == from) continue;
        expect(
          uri.contains('/features/$to/ui/'),
          isFalse,
          reason: '$file imports $uri',
        );
      }
    }
  });

  test('no two features need each other, even through others', () {
    final needs = <String, Set<String>>{};
    for (final MapEntry(key: file, value: uris) in imports.entries) {
      final from = feature(file);
      if (from.isEmpty) continue;
      for (final uri in uris) {
        final to = feature(uri);
        if (to.isNotEmpty && to != from) {
          (needs[from] ??= {}).add(to);
        }
      }
    }
    // A feature reaching itself through those it needs is a cycle.
    for (final start in needs.keys) {
      final seen = <String>{};
      final todo = [...?needs[start]];
      while (todo.isNotEmpty) {
        final next = todo.removeLast();
        expect(next, isNot(start), reason: '$start needs itself: $needs');
        if (seen.add(next)) todo.addAll(needs[next] ?? const {});
      }
    }
  });

  test('pages open through Nav; a route is pushed in one place only', () {
    for (final file in [for (final f in Layout.screenFiles()) f.path]) {
      if (file == Layout.routePusher) continue;
      final text = File(file).readAsStringSync();
      expect(
        RegExp(r'Navigator(\.of\([^)]*\))?\s*\.\s*push').hasMatch(text),
        isFalse,
        reason: '$file pushes a route: use Nav, or openFullScreen for a task',
      );
    }
  });

  test('the ledger uses no more of Flutter than its notifiers', () {
    // So it can still become a pure Dart package (ADR-0012): only
    // foundation.dart, never widgets, material or the platform.
    final flutter = RegExp(
      r"^import 'package:flutter/([^']+)'",
      multiLine: true,
    );
    for (final file in imports.keys) {
      if (!file.contains('/core/ledger/')) continue;
      for (final m in flutter.allMatches(File(file).readAsStringSync())) {
        expect(
          m[1],
          'foundation.dart',
          reason: '$file: the ledger stays free of Flutter (ADR-0012)',
        );
      }
    }
  });

  test('no two files of the app share a name', () {
    // A name found twice in a search is a file opened by mistake
    // (docs/architecture.md).
    final seen = <String, String>{};
    for (final file in imports.keys) {
      final name = file.split('/').last;
      final other = seen[name];
      expect(other, isNull, reason: '$file and $other share a name');
      seen[name] = file;
    }
  });

  test('the time is read from AppClock only', () {
    // Anything that depends on the day must be testable on any day: a
    // backup's age, a reminder, a file's name. core/time is the clock.
    for (final file in imports.keys) {
      if (file.contains('/core/time/')) continue;
      final lines = File(file).readAsLinesSync();
      for (final (i, line) in lines.indexed) {
        if (line.trimLeft().startsWith('//')) continue;
        expect(
          line.contains('DateTime.now()'),
          isFalse,
          reason: '$file:${i + 1} reads the time: use AppClock.now()',
        );
      }
    }
  });

  test('no bit shift of 32 or more and no wide mask, in any library the '
      'web compiles: it works bitwise in 32 bits', () {
    // On the web (dart2js) `x << 32` is 0 and `|` keeps 32 bits: a
    // version packed so lost its generation and a batch import left a
    // balance stale (review 102, R102-1). Pack by multiplying instead
    // (`EntryVersion`). The modules and packages compile to the web too,
    // and a shift by a named 32, or a mask of more than 32 bits, is the
    // same mistake spelled otherwise (review 107, R107-4).
    final files = webLibraries();
    // The modules' and packages' libraries too, nested ones included.
    for (final part in [
      'modules/loans/lib/',
      'packages/shell/lib/',
      'packages/ledger/entries/lib/',
    ]) {
      expect(
        files.any((f) => Layout.shortPath(f.path).startsWith(part)),
        isTrue,
        reason: part,
      );
    }
    final constants = intConstants(files);
    final problems = [
      for (final file in files)
        for (final problem in wideBits(file.readAsLinesSync(), constants))
          '${Layout.shortPath(file.path)}:$problem',
    ];
    expect(problems, isEmpty);
  });

  test('the wide-bits rule catches each way of spelling it, and passes '
      'what is safe (R107-4)', () {
    const constants = {'bits': 32, 'small': 30, 'wide': 0x100000000};
    List<String> caught(String line) => wideBits([line], constants);
    for (final line in [
      'final x = v << 32;',
      'final x = v >>> 40;',
      'final x = v >> bits;',
      'x <<= bits;',
      'final low = v & 0xffffffff;',
      'final low = v & 0xFFFF_FFFF;',
      'final x = v | 0x1_0000_0000;',
      'final x = 0x100000000 ^ v;',
      'v &= 0x7fffffffffff;',
    ]) {
      expect(caught(line), hasLength(1), reason: line);
    }
    for (final line in [
      'final x = v << 30;',
      'final x = v >> small;',
      'final x = Random().nextInt(1 << 30);',
      'final x = BigInt.one << 64;',
      'final m = <List<int>>[];',
      'Future<List<int>> Function() read;',
      'hash = (hash * 403) % 0x100000000;',
      'const white = Color(0xFFFFFFFF);',
      'final ok = a && 0xff > b || c;',
      '// v << 32 in a comment',
      'final x = v << 32; // Exception to web bits: a test of the rule',
    ]) {
      expect(caught(line), isEmpty, reason: line);
    }
  });

  test('a file past a screenful says why it is one file', () {
    // A guide, not a cap: past it a file is split by what it does, or
    // says at its top why it is better whole (`Exception to file length`),
    // such as the glyph paths tool/glyphs.py draws.
    for (final file in imports.keys) {
      final lines = File(file).readAsLinesSync();
      if (lines.length <= Layout.fileGuide) continue;
      expect(
        excusedFile(lines, 'file length'),
        isTrue,
        reason:
            '$file has ${lines.length} lines: split it by what it does, '
            'or say why it is one',
      );
    }
  });

  test('a file excused its length does not grow past its size then', () {
    // The excuse is for the file as it was, not a licence to grow
    // (review 54 #8): each excused file is held at its size when excused,
    // and the number is lowered as it shrinks.
    const ceilings = {
      // D146: the book's settings shelf, kept and read with the rest.
      'lib/src/core/ledger/persistence/sql_ledger_data_source.dart': 1499,
      'lib/src/core/ledger/repositories/entry_repository.dart': 766,
      // Review 66 1: the per-file sign of 支出. D144/D145: the loan's own
      // count and its prepayment's choice kept with the terms (the count's
      // field itself is account_form_periods.dart).
      'lib/src/features/accounts/model/account_form.dart': 632,
    };
    final excused = <String>{};
    for (final file in imports.keys) {
      final lines = File(file).readAsLinesSync();
      if (lines.length <= Layout.fileGuide) continue;
      if (!excusedFile(lines, 'file length')) continue;
      excused.add(file);
      final most = ceilings[file];
      expect(most, isNotNull, reason: '$file is excused: give it a ceiling');
      expect(
        lines.length,
        lessThanOrEqualTo(most!),
        reason: '$file has ${lines.length} lines, its ceiling is $most',
      );
      expect(
        lines.length,
        most,
        reason: '$file is shorter now: lower its ceiling to ${lines.length}',
      );
    }
    expect(excused, ceilings.keys.toSet(), reason: 'a ceiling left behind');
  });
}

/// Every library the web compiles: the app's, each module's and each
/// package's (`lib/` of every package under `modules/` and `packages/`).
List<File> webLibraries() {
  final roots = [
    Directory('lib'),
    for (final top in ['../../modules', '../../packages'])
      for (final d in Directory(top).listSync(recursive: true))
        if (d is Directory &&
            d.path.endsWith('/lib') &&
            !d.path.substring(top.length).contains('/.') &&
            File('${d.parent.path}/pubspec.yaml').existsSync())
          d,
  ];
  return [
    for (final root in roots)
      for (final f in root.listSync(recursive: true))
        if (f is File && f.path.endsWith('.dart')) f,
  ]..sort((a, b) => a.path.compareTo(b.path));
}

/// Every int constant [files] name with a literal (`const bits = 32;`,
/// `static const int wide = 0x1_0000_0000;`): what a shift by a name is
/// read as. A name given twice keeps its larger value, so the rule errs
/// towards asking.
Map<String, int> intConstants(List<File> files) {
  final named = RegExp(
    r'\b(?:const|final|var)\s+(?:int\s+)?(\w+)\s*=\s*'
    r'(0x[0-9a-fA-F_]+|\d[\d_]*)\s*;',
  );
  final found = <String, int>{};
  for (final file in files) {
    for (final m in named.allMatches(file.readAsStringSync())) {
      final value = int.parse(m[2]!.replaceAll('_', ''));
      final kept = found[m[1]!];
      if (kept == null || value > kept) found[m[1]!] = value;
    }
  }
  return found;
}

/// The 32-bit limits on the web: a shift by 32 or more, written as a
/// number or as one of [constants], and a mask wider than 32 bits (more
/// than eight hex digits, or all 32 bits as `0xffffffff`, which splits a
/// wider value) beside `&`, `|` or `^`. A `BigInt` line is whole-number
/// arithmetic and passes; a line marked `Exception to web bits:` (on it
/// or in the comments above it) says why it is safe. Each problem is its
/// line number and what it is.
List<String> wideBits(List<String> lines, Map<String, int> constants) {
  final literal = RegExp(r'(<<|>>>?)=?\s*(\d[\d_]*)\b');
  final named = RegExp(r'(<<|>>>?)=?\s*([A-Za-z_]\w*)\b');
  final masks = [
    RegExp(r'(?<![&|])[&|^]=?\s*(0x[0-9a-fA-F_]+)'),
    RegExp(r'(0x[0-9a-fA-F_]+)\s*[&|^](?![&|])'),
  ];
  bool wideMask(String hex) {
    final digits = hex.substring(2).replaceAll('_', '');
    final value = BigInt.parse(digits, radix: 16);
    return value >= BigInt.from(0xffffffff);
  }

  return [
    for (final (i, line) in lines.indexed)
      if (!line.trimLeft().startsWith('//') &&
          !line.contains('BigInt') &&
          !excusedAt(lines, i, 'web bits'))
        for (final problem in [
          for (final m in literal.allMatches(line))
            if (int.parse(m[2]!.replaceAll('_', '')) >= 32)
              '${i + 1} shifts by ${m[2]}',
          for (final m in named.allMatches(line))
            if ((constants[m[2]!] ?? 0) >= 32)
              '${i + 1} shifts by ${m[2]} (${constants[m[2]!]})',
          for (final mask in masks)
            for (final m in mask.allMatches(line))
              if (wideMask(m[1]!)) '${i + 1} masks with ${m[1]}',
        ])
          problem,
  ];
}
