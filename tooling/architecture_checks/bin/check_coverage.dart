import 'dart:convert';
import 'dart:io';

import 'package:architecture_checks/coverage_floors.dart';
import 'package:architecture_checks/unloaded_files.dart';
import 'package:path/path.dart' as p;

/// Holds each package's line coverage to its floor in
/// tooling/coverage_floors.json. Run after the package's tests wrote
/// `coverage/lcov.info` (`dart test --coverage-path=coverage/lcov.info`, or
/// `flutter test --coverage` for the app):
///
///     dart run tooling/architecture_checks/bin/check_coverage.dart [package...]
///
/// With no package named, every package of the floors file is checked. Run
/// from anywhere; paths are relative to the repository root.
///
/// A file of the package's `lib/` that no test loaded is not in the report
/// at all; it counts here as uncovered, with the lines it would run
/// ([executableLines]), and is named (TST-04).
void main(List<String> args) {
  final root = p.normalize(
    p.join(p.dirname(Platform.script.toFilePath()), '..', '..', '..'),
  );
  final file = File(p.join(root, 'tooling', 'coverage_floors.json'));
  final floors = <String, int>{
    for (final e in (jsonDecode(
      file.readAsStringSync(),
    ) as Map<String, dynamic>).entries)
      e.key: e.value as int,
  };
  final unknown = args.where((a) => !floors.containsKey(a)).toList();
  if (unknown.isNotEmpty) {
    stderr.writeln('No floor set for: ${unknown.join(', ')}');
    exit(2);
  }
  final selected = args.isEmpty
      ? floors
      : {for (final a in args) a: floors[a]!};
  final unloaded = <String, Map<String, int>>{};
  final measured = <String, double?>{
    for (final package in selected.keys)
      package: _percent(root, package, unloaded),
  };
  final results = checkFloors(selected, measured);
  for (final result in results) {
    stdout.writeln('${result.failed ? 'FAIL' : 'ok  '} $result');
    for (final MapEntry(key: path, value: lines)
        in (unloaded[result.package] ?? const {}).entries) {
      stdout.writeln('       $path: no test loads it ($lines lines)');
    }
    if (result.failed) {
      _unrun(File(p.join(root, result.package, 'coverage', 'lcov.info')));
    }
  }
  if (results.any((r) => r.failed)) exit(1);
}

/// The package's coverage from its report, each file of its `lib/` the
/// report leaves out counted as uncovered (and kept in [unloaded]).
double? _percent(
  String root,
  String package,
  Map<String, Map<String, int>> unloaded,
) {
  final dir = p.join(root, package);
  final lcov = File(p.join(dir, 'coverage', 'lcov.info'));
  if (!lcov.existsSync()) return null;
  final text = lcov.readAsStringSync();
  final reported = {
    for (final line in const LineSplitter().convert(text))
      if (line.startsWith('SF:')) lcovPath(line.substring(3), dir),
  };
  final lib = Directory(p.join(dir, 'lib'));
  final library = <String, String>{
    if (lib.existsSync())
      for (final f in lib.listSync(recursive: true))
        if (f is File && f.path.endsWith('.dart'))
          p.posix.joinAll(p.split(p.relative(f.path, from: dir))): f
              .readAsStringSync(),
  };
  final missing = unloaded[package] = unloadedFiles(library, reported);
  final lines = missing.values.fold(0, (a, b) => a + b);
  return parseLcov(text).withUnloaded(lines).percent;
}

/// The lines of each file [lcov] counts and no test ran, so a floor a CI
/// run misses can be read from its log.
void _unrun(File lcov) {
  if (!lcov.existsSync()) return;
  String? file;
  final lines = <int>[];
  void flush() {
    if (file != null && lines.isNotEmpty) {
      stdout.writeln('       $file: ${lines.join(', ')}');
    }
    lines.clear();
  }

  for (final line in const LineSplitter().convert(lcov.readAsStringSync())) {
    if (line.startsWith('SF:')) {
      flush();
      file = line.substring(3);
    } else if (line.startsWith('DA:')) {
      final parts = line.substring(3).split(',');
      if (parts.length > 1 && parts[1].trim() == '0') {
        lines.add(int.tryParse(parts[0]) ?? 0);
      }
    }
  }
  flush();
}
