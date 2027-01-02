import 'dart:io';

import 'package:architecture_checks/coverage_floors.dart';

/// Writes one coverage report out of several, each written by a share of a
/// package's tests (`run-host-checks.ps1 -Part tests -Shard 1/3`):
///
///     dart run tooling/architecture_checks/bin/merge_coverage.dart \
///       <merged lcov.info> <lcov.info>...
///
/// A share without a report, or with an empty one, fails: judged without
/// it, the code its tests run would count as never run.
void main(List<String> args) {
  if (args.length < 3) {
    stderr.writeln('merge_coverage.dart <merged> <report> <report>...');
    exit(2);
  }
  final reports = [for (final path in args.skip(1)) File(path)];
  for (final report in reports) {
    if (!report.existsSync() ||
        parseLcov(report.readAsStringSync()).total == 0) {
      stderr.writeln('::error::${report.path} holds no coverage.');
      exit(1);
    }
  }
  final merged = mergeLcov(reports.map((r) => r.readAsStringSync()));
  File(args.first)
    ..createSync(recursive: true)
    ..writeAsStringSync(merged);
  stdout.writeln(
    '${reports.length} reports merged: ${coverageFigure(merged)} of lines.',
  );
}
