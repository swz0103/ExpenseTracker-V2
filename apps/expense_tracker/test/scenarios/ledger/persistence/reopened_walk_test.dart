@Tags(['fuzz'])
library;

import 'dart:io';

import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fuzz/book_walk.dart';
import '../../../support/fuzz/book_walk_checks.dart';
import '../../../support/fuzz/kept_book.dart';
import '../../../support/state_fingerprint.dart' show diff;

/// Commands of every kind at random on a book over its real file, undos
/// pressed late among them. Whatever was done, the book in use is the one
/// the app's next start opens from the file: every record, its place and
/// every figure. Its sums are its entries' alone, and no record names an
/// account or a category it does not have.
///
/// A few books here, each its own test, so a failure names the seed to
/// run again; `FUZZ_CASES=300` for a nightly run.
void main() {
  final cases = int.tryParse(Platform.environment['FUZZ_CASES'] ?? '') ?? 4;
  const steps = 120;
  const between = 12;

  Future<void> walk(int seed, {int writeApartFrom = 500, int? refuses}) async {
    final kept = await KeptBook.begin(
      seed,
      writeApartFrom: writeApartFrom,
      refuses: refuses,
    );
    addTearDown(kept.end);
    final walk = BookWalk(kept.ledger, kept.clock, seed);
    Map<String, String> read(Ledger ledger) =>
        wholeState(ledger, trashTimes: refuses == null);

    for (var done = 0; done < steps; done += between) {
      for (var i = 0; i < between; i++) {
        walk.step();
        // Some writes land before the next command, some after.
        if (i.isEven) await Future<void>.delayed(Duration.zero);
      }
      String since() => walk.log.join('\n  ');
      final before = read(kept.ledger);
      await kept.settle();
      final warm = read(kept.ledger);
      if (kept.refused == 0) {
        expect(diff(before, warm), isNull, reason: 'kept: ${since()}');
      }
      final cold = read(await kept.reopened());
      expect(
        diff(warm, cold, an: 'in use', bn: 'reopened'),
        isNull,
        reason: since(),
      );
      expect(wrongSums(kept.ledger), isEmpty, reason: since());
      expect(namedAndGone(kept.ledger), isEmpty, reason: since());
    }
    expect(walk.undone, isPositive);
    if (refuses != null) expect(kept.refused, isPositive);
  }

  for (var seed = 1; seed <= cases; seed++) {
    test('a book in use is the one reopened (seed $seed)', () => walk(seed));
    test(
      'so is one some writes of which were refused (seed $seed)',
      () => walk(seed, refuses: 9),
    );
    test(
      'so is one written apart from the screen (seed $seed)',
      () => walk(seed, writeApartFrom: 1),
    );
  }
}
