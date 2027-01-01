/// Line coverage from an lcov report, and the per-package floors it is held to
/// (tooling/coverage_floors.json; rule C5).

/// Lines hit and lines instrumented in an lcov report.
class LineCoverage {
  const LineCoverage(this.hit, this.total);

  final int hit;
  final int total;

  /// A package with no instrumented line counts as fully covered.
  double get percent => total == 0 ? 100 : hit * 100 / total;

  /// With [lines] more that no test ran: those of the files no test loaded.
  LineCoverage withUnloaded(int lines) => LineCoverage(hit, total + lines);
}

/// Counts the `DA:<line>,<hits>` records of [lcov]; a line listed twice (the
/// same file merged from several runs) counts once, hit if any record hit it.
LineCoverage parseLcov(String lcov) {
  final lines = <String, Map<int, bool>>{};
  Map<int, bool>? file;
  for (final raw in lcov.split('\n')) {
    final line = raw.trim();
    if (line.startsWith('SF:')) {
      file = lines.putIfAbsent(line.substring(3), () => {});
    } else if (line.startsWith('DA:') && file != null) {
      final parts = line.substring(3).split(',');
      if (parts.length < 2) continue;
      final number = int.tryParse(parts[0]);
      final hits = int.tryParse(parts[1]);
      if (number == null || hits == null) continue;
      file[number] = (file[number] ?? false) || hits > 0;
    } else if (line == 'end_of_record') {
      file = null;
    }
  }
  var hit = 0;
  var total = 0;
  for (final file in lines.values) {
    total += file.length;
    hit += file.values.where((h) => h).length;
  }
  return LineCoverage(hit, total);
}

/// One report out of [reports], each of some of a package's tests: every
/// file any of them names, once, with the times each line was hit added
/// up. What is read from it is what one run of all the tests would have
/// written.
String mergeLcov(Iterable<String> reports) {
  final files = <String, Map<int, int>>{};
  for (final report in reports) {
    Map<int, int>? file;
    for (final raw in report.split('\n')) {
      final line = raw.trim();
      if (line.startsWith('SF:')) {
        file = files.putIfAbsent(line.substring(3), () => {});
      } else if (line.startsWith('DA:') && file != null) {
        final [at, hits, ...] = line.substring(3).split(',');
        file.update(
          int.parse(at),
          (before) => before + int.parse(hits),
          ifAbsent: () => int.parse(hits),
        );
      } else if (line == 'end_of_record') {
        file = null;
      }
    }
  }
  final merged = StringBuffer();
  for (final path in files.keys.toList()..sort()) {
    final lines = files[path]!;
    merged.writeln('SF:$path');
    for (final at in lines.keys.toList()..sort()) {
      merged.writeln('DA:$at,${lines[at]}');
    }
    merged
      ..writeln('LF:${lines.length}')
      ..writeln('LH:${lines.values.where((hits) => hits > 0).length}')
      ..writeln('end_of_record');
  }
  return merged.toString();
}

/// The line coverage of [lcov] as the 現況 table writes it, one decimal
/// cut off; a report with no instrumented line says so, rather than
/// dividing by nothing.
String coverageFigure(String lcov) {
  final c = parseLcov(lcov);
  if (c.total == 0) return '（lcov 沒有任何行）';
  return '${(c.hit * 1000 ~/ c.total) / 10}%';
}

/// Hits by line of each file of [lcov] under a `lib/`, keyed by its path
/// from that `lib/` on; a file outside any `lib/` is left out and handed
/// to [skipped].
Map<String, Map<int, int>> hitsByLibPath(
  String lcov, {
  void Function(String path)? skipped,
}) {
  final hits = <String, Map<int, int>>{};
  Map<int, int>? current;
  for (final raw in lcov.split('\n')) {
    final line = raw.trim();
    if (line.startsWith('SF:')) {
      final path = line.substring(3).replaceAll(r'\', '/');
      final at = path.indexOf('lib/');
      if (at < 0) {
        current = null;
        skipped?.call(path);
      } else {
        current = hits[path.substring(at)] = {};
      }
    } else if (line.startsWith('DA:') && current != null) {
      final [at, count, ...] = line.substring(3).split(',');
      current[int.parse(at)] = int.parse(count);
    }
  }
  return hits;
}

/// The outcome for one package.
class FloorResult {
  const FloorResult(this.package, this.floor, this.percent);

  final String package;
  final int floor;

  /// Null when the package has no coverage report.
  final double? percent;

  bool get missing => percent == null;
  bool get belowFloor => percent != null && percent! < floor;
  bool get failed => missing || belowFloor;

  /// Coverage has grown well past the floor: it should be raised.
  bool get raiseHint => percent != null && percent! >= floor + 3;

  @override
  String toString() {
    if (missing) return '$package: no coverage report (floor $floor%)';
    final shown = percent!.toStringAsFixed(1);
    if (belowFloor) return '$package: $shown% is below the floor of $floor%';
    final base = '$package: $shown% (floor $floor%)';
    return raiseHint ? '$base - raise the floor in coverage_floors.json' : base;
  }
}

/// Compares each package's coverage in [measured] (null: no report) with its
/// [floors] entry.
List<FloorResult> checkFloors(
  Map<String, int> floors,
  Map<String, double?> measured,
) => [
  for (final entry in floors.entries)
    FloorResult(entry.key, entry.value, measured[entry.key]),
];
