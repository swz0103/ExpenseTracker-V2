import 'package:expense_tracker/src/core/ledger/models/models.dart';
import 'package:expense_tracker/src/core/ledger/repositories/capture_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/captures.dart';

void main() {
  List<String> ids(Iterable<Capture> of) => [for (final c in of) c.id];

  test('those waiting are listed, the latest spent first', () {
    final captures = CaptureRepository([
      captureOf('old', at: DateTime.utc(2026, 12, 1)),
      captureOf('done', state: CaptureState.booked),
      captureOf('left', state: CaptureState.ignored),
      captureOf('b'),
      captureOf('a'),
    ]);
    expect(ids(captures.waiting), ['a', 'b', 'old']);
    expect(ids(captures.all), ['old', 'done', 'left', 'b', 'a']);
    expect(captures.all.clear, throwsUnsupportedError);
    expect(captures.waiting.clear, throwsUnsupportedError);
  });

  test('one kept again stays where it stood; a new one is last', () {
    final captures = CaptureRepository([captureOf('a'), captureOf('b')]);
    captures
      ..put(captureOf('a', merchant: '書店'))
      ..put(captureOf('c'));
    expect(ids(captures.all), ['a', 'b', 'c']);
    expect(captures.byId('a')?.merchant, '書店');
    expect(captures.byId('無'), isNull);
  });

  test('an entry booked from a capture finds it; no other does', () {
    final captures = CaptureRepository([captureOf('a')]);
    expect(captures.ofEntry('capture-a')?.id, 'a');
    expect(captures.ofEntry('capture-b'), isNull);
    expect(captures.ofEntry('a'), isNull);
  });

  test('the captures of a book read again take the place of all', () {
    final captures = CaptureRepository([captureOf('a')]);
    captures.replaceWith([captureOf('x'), captureOf('y')]);
    expect(ids(captures.all), ['x', 'y']);
    captures.replaceWith(captures.all);
    expect(ids(captures.all), ['x', 'y']);
  });
}
