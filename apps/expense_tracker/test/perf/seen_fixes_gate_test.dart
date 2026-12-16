@Tags(['timing'])
library;

import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/codec/book_settings_json.dart';
import 'package:expense_tracker/src/core/ledger/repositories/book_settings_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/held.dart' show gateTries;
import '../support/timing_gate.dart';

/// 看過了 on the auto-fixed heading of 待檢查紀錄 marks every fix of the
/// last 30 days not seen yet, which just after the upgrade is every fix
/// book step 9 made: tens of thousands in a long foreign-currency book.
/// Each fix was matched against every fix marked, twice (the ledger's
/// copy, then the row as it is written): 2.7 s each at 20,000 fixes on a
/// computer (review 117, R117-1). Each is now found by its key once;
/// gated, the least of [gateTries] runs, well under a second.
void main() {
  test('20,000 fixes are marked seen, and written so, in well under a '
      'second each', () async {
    final kept = [
      for (var i = 0; i < 20000; i++)
        AutoFix(
          entry: 'e$i',
          kind: AutoFixKind.values[i % AutoFixKind.values.length],
          on: DateTime.utc(2026, 11, 1 + i % 28),
          made: i.isEven ? 'e$i-fee' : null,
          from: i % 3 == 0 ? 'closed' : null,
        ),
    ];
    final body = autoFixesBody(kept);
    await timingGate('seen_fixes', () async {
      var marking = const Duration(days: 1);
      var writing = const Duration(days: 1);
      for (var t = 0; t < gateTries; t++) {
        final settings = BookSettingsRepository(autoFixes: kept);
        final watch = Stopwatch()..start();
        final marked = settings.markSeen(kept);
        if (watch.elapsed < marking) marking = watch.elapsed;
        expect(marked, hasLength(kept.length));
        watch.reset();
        final written = autoFixesSeenBody(body, marked);
        if (watch.elapsed < writing) writing = watch.elapsed;
        expect(autoFixesKept(written).every((f) => f.seen), isTrue);
      }
      return Bounded({
        'marking, ms': Bound.under(marking.inMicroseconds / 1000, 500),
        'writing, ms': Bound.under(writing.inMicroseconds / 1000, 500),
      });
    });
  });
}
