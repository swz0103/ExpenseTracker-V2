import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:flutter_test/flutter_test.dart';

import '../baseline/baseline_ledger.dart';
import 'seeded_book.dart';

/// The generator's own checks: only the write rules' refusal counts as
/// refused, so a fault of the code is never counted away.
void main() {
  test('a fault while a smaller book is checked is not shrunk away', () {
    final entries = generate(1, 20).log;
    expect(
      () => shrink(entries, (_) => throw StateError('a fault of the code')),
      throwsStateError,
    );
    // A failed check (an exception) only keeps that book out.
    expect(
      shrink(entries, (_) => throw const FormatException('not this one')),
      entries,
    );
  });

  test('replay leaves out what the write rules refuse', () {
    final book = replay([
      entryOf(
        'kept',
        day(2026, 6, 30),
        EntryType.expense,
        10,
        'cash',
        category: '飲食',
      ),
      // No amount: refused (MissingAmount).
      entryOf(
        'refused',
        day(2026, 6, 30),
        EntryType.expense,
        0,
        'cash',
        category: '飲食',
      ),
    ], today: day(2026, 7, 1));
    expect(book.entries.all.map((e) => e.id), ['kept']);
  });
}
