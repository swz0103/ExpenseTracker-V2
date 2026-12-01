import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/known_defects_still_fail.dart';

const _url = 'file:///x/test/known_defects/p2_3_recurring_test.dart';

String _start(int id, int line, String name, {String? skip}) => jsonEncode({
  'type': 'testStart',
  'test': {
    'id': id,
    'name': name,
    'suiteID': 0,
    'metadata': {'skip': skip != null, 'skipReason': skip},
    'line': line,
    'url': _url,
  },
});

String _done(int id, String result) =>
    jsonEncode({'type': 'testDone', 'testID': id, 'result': result});

/// A run made without the flag: F14 and LOG-01 skipped, F82 ordinary.
final _skippedRun = reporterEvents(
  [
    'Resolving dependencies...',
    _start(1, 10, 'LOG-01: no rate', skip: 'LOG-01 待工作包 2.3 修正'),
    _done(1, 'success'),
    _start(2, 82, 'F14: by hand', skip: 'F14 待工作包 2.3 修正'),
    _done(2, 'success'),
    _start(3, 133, 'F82: start date'),
    _done(3, 'success'),
  ].join('\n'),
);

void main() {
  test('only the tests skipped as known defects are read, with their id', () {
    expect(knownDefectTests(_skippedRun), {
      '$_url:10': ('LOG-01', 'LOG-01: no rate'),
      '$_url:82': ('F14', 'F14: by hand'),
    });
  });

  test('nothing is stale while every known defect fails when enabled', () {
    final enabled = reporterEvents(
      [
        _start(7, 10, 'LOG-01: no rate'),
        _done(7, 'failure'),
        _start(8, 82, 'F14: by hand'),
        _done(8, 'error'),
      ].join('\n'),
    );
    expect(resultsByPlace(enabled), {
      '$_url:10': 'failure',
      '$_url:82': 'error',
    });
    expect(staleKnownDefects(_skippedRun, enabled), isEmpty);
  });

  test('a known defect that passes, or did not run, is named', () {
    final enabled = reporterEvents(
      [_start(7, 10, 'LOG-01: no rate'), _done(7, 'success')].join('\n'),
    );
    expect(staleKnownDefects(_skippedRun, enabled), [
      'LOG-01: "LOG-01: no rate" passes when enabled; un-skip it and move '
          'LOG-01 to a "fixed in" section of STATUS.md',
      'F14: "F14: by hand" did not run with RUN_KNOWN_DEFECTS',
    ]);
  });
}
