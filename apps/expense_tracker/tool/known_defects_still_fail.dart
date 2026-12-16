// Fails when a known-defect test passes once enabled: its defect is fixed
// and the row of test/known_defects/STATUS.md is stale (review 45 #1).
//
//   flutter test test/known_defects --reporter json > build/kd-skipped.json
//   flutter test --dart-define=RUN_KNOWN_DEFECTS=true test/known_defects \
//     --reporter json > build/kd-enabled.json || true
//   dart run tool/known_defects_still_fail.dart \
//     build/kd-skipped.json build/kd-enabled.json
//
// The first run says which tests are known defects (skipped with the id in
// the reason, `knownDefect`); the second runs them. Every one must fail.
//
//   dart run tool/known_defects_still_fail.dart --none-open build/kd-skipped.json
//
// succeeds only when the first run skipped no test as a known defect: the
// second run (a minute of compiling with the flag) then has nothing to
// check, and CI leaves it out (review 158 R158-2).
import 'dart:convert';
import 'dart:io';

/// The id at the start of a `knownDefect` skip reason (`F14 待工作包 2.3 修正`).
final _reason = RegExp(r'^(\S+) 待工作包 ');

/// The events of a `--reporter json` run, one per line; other lines (the
/// tool's own output before the run) are left out.
List<Map<String, dynamic>> reporterEvents(String text) => [
  for (final line in const LineSplitter().convert(text))
    if (line.startsWith('{')) jsonDecode(line) as Map<String, dynamic>,
];

/// Where a test is written (`file:line`), the same in both runs.
String? _place(Map<String, dynamic> test) {
  final url = test['url'];
  final line = test['line'];
  return url == null || line == null ? null : '$url:$line';
}

/// The known-defect tests of a run made without the flag: place to
/// `(id, name)`.
Map<String, (String, String)> knownDefectTests(
  List<Map<String, dynamic>> events,
) {
  final found = <String, (String, String)>{};
  for (final e in events) {
    if (e['type'] != 'testStart') continue;
    final test = e['test'] as Map<String, dynamic>;
    final meta = test['metadata'] as Map<String, dynamic>?;
    final reason = meta?['skipReason'] as String?;
    final id = reason == null ? null : _reason.firstMatch(reason)?[1];
    final place = _place(test);
    if (id != null && place != null) {
      found[place] = (id, test['name'] as String);
    }
  }
  return found;
}

/// The result (`success`, `failure`, `error`) of every test of a run, by
/// place.
Map<String, String> resultsByPlace(List<Map<String, dynamic>> events) {
  final placeOf = <int, String>{};
  final results = <String, String>{};
  for (final e in events) {
    switch (e['type']) {
      case 'testStart':
        final test = e['test'] as Map<String, dynamic>;
        final place = _place(test);
        if (place != null) placeOf[test['id'] as int] = place;
      case 'testDone':
        final place = placeOf[e['testID'] as int];
        if (place != null) results[place] = e['result'] as String;
    }
  }
  return results;
}

/// One line per known-defect test that does not fail when enabled: it
/// passed (the defect is fixed) or did not run at all.
List<String> staleKnownDefects(
  List<Map<String, dynamic>> skippedRun,
  List<Map<String, dynamic>> enabledRun,
) {
  final results = resultsByPlace(enabledRun);
  return [
    for (final MapEntry(key: place, value: (id, name)) in knownDefectTests(
      skippedRun,
    ).entries)
      if (results[place] == null)
        '$id: "$name" did not run with RUN_KNOWN_DEFECTS'
      else if (results[place] == 'success')
        '$id: "$name" passes when enabled; un-skip it and move $id to a '
            '"fixed in" section of STATUS.md',
  ];
}

void main(List<String> args) {
  if (args.length == 2 && args[0] == '--none-open') {
    final count = knownDefectTests(
      reporterEvents(File(args[1]).readAsStringSync()),
    ).length;
    if (count == 0) {
      stdout.writeln('No known-defect test is skipped: none is open.');
      return;
    }
    stdout.writeln('$count known-defect tests are skipped: run them enabled.');
    exit(1);
  }
  if (args.length != 2) {
    stderr.writeln(
      'usage: known_defects_still_fail.dart SKIPPED ENABLED\n'
      '       known_defects_still_fail.dart --none-open SKIPPED',
    );
    exit(64);
  }
  final skipped = reporterEvents(File(args[0]).readAsStringSync());
  final enabled = reporterEvents(File(args[1]).readAsStringSync());
  final count = knownDefectTests(skipped).length;
  if (count == 0) {
    // Every known defect is fixed or decided (D153–D156): nothing is skipped,
    // so nothing can have started passing unnoticed.
    stdout.writeln('No known-defect test is skipped: none is open.');
    return;
  }
  final stale = staleKnownDefects(skipped, enabled);
  if (stale.isEmpty) {
    stdout.writeln('All $count known-defect tests still fail when enabled.');
    return;
  }
  stale.forEach(stderr.writeln);
  exit(1);
}
