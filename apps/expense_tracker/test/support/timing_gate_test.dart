import 'package:flutter_test/flutter_test.dart';

import 'held.dart';
import 'timing_gate.dart';

/// A timing gate measures again when over its limit, and fails only when
/// over it twice in a row (TST-01); what it checks is right is never
/// given a second chance (R136-3).
void main() {
  Bounded over(bool over) => Bounded({'ratio': Bound.under(over ? 2 : 1, 1.5)});

  test('a pass is measured once', () async {
    var measured = 0;
    final said = <String>[];
    await timingGate('gate', () async {
      measured++;
      return over(false);
    }, said: said.add);
    expect(measured, 1);
    expect(said, isEmpty);
  });

  test('over its limit once: measured again, and passes', () async {
    var measured = 0;
    final said = <String>[];
    await timingGate('gate', () async {
      measured++;
      return over(measured == 1);
    }, said: said.add);
    expect(measured, 2);
    expect(said.last, 'gate: OVER ITS LIMIT ONCE, measured again (TST-01)');
    expect(said.first, 'gate: FAIL; ratio 2 under 1.500 OVER');
  });

  test('over its limit twice in a row: fails', () async {
    var measured = 0;
    await expectLater(
      timingGate('gate', () async {
        measured++;
        return over(true);
      }, said: (_) {}),
      throwsA(isA<TestFailure>()),
    );
    expect(measured, 2);
  });

  test('a check that fails while measuring fails at once, not measured '
      'again', () async {
    var measured = 0;
    await expectLater(
      timingGate('gate', () async {
        measured++;
        expect(measured, 0, reason: 'the book as it should be');
        return over(false);
      }, said: (_) {}),
      throwsA(isA<TestFailure>()),
    );
    expect(measured, 1);
  });

  test('an inconclusive verdict is not measured again', () async {
    var measured = 0;
    await expectLater(
      timingGate(
        'gate',
        () async {
          measured++;
          return ShareResult(const [], limit: 1);
        },
        environment: const {'CI': '1'},
        said: (_) {},
      ),
      throwsA(isA<TestFailure>()),
    );
    expect(measured, 1);
  });

  test('a bound under or at most its limit', () {
    expect(const Bound.under(1, 1).kept, isFalse);
    expect(const Bound.atMost(1, 1).kept, isTrue);
    expect(const Bound.under(0.5, 0.6).toString(), '0.500 under 0.600');
    final both = Bounded({
      'a': const Bound.under(1, 2),
      'b': const Bound.atMost(3, 2),
    });
    expect(both.verdict, ShareVerdict.fail);
    expect(both.describe('g'), 'g: FAIL; a 1 under 2, b 3 at most 2 OVER');
    expect((both.cleanCount, both.taken), (1, 1));
  });
}
