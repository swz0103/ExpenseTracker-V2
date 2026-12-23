import 'package:expense_tracker/src/app/ledger_book.dart';
import 'package:expense_tracker/src/app/ledger_goals.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shell/book.dart' show BookTopic;

import '../baseline/baseline_ledger.dart';
import '../support/goals.dart';

/// The goals' pages read and change the app's own book.
void main() {
  test('what the pages ask is the ledger\'s, each change with its undo', () {
    final ledger = ledgerOf(today: day(2026, 10, 4));
    final book = LedgerGoals(ledger)..save(goalOf('trip'));
    expect(book.today, ledger.today);
    expect(book.newId(), isNot(book.newId()));
    expect(book.goals, ledger.goals.all);
    Goal trip() => book.goal('trip')!;

    book.put('trip', 300);
    final undoPut = book.put('trip', 50)!;
    expect(trip().saved, 350);
    undoPut();
    expect(trip().saved, 300);

    final undoRemoved = book.removePut('trip', trip().puts.single)!;
    expect(trip().saved, 0);
    undoRemoved();
    expect(trip().saved, 300);

    final undoClosed = book.setClosed('trip', closed: true)!;
    expect(trip().closed, isTrue);
    undoClosed();
    expect(trip().closed, isFalse);

    final undoGone = book.removeGoal('trip')!;
    expect(book.goal('trip'), isNull);
    undoGone();
    expect(ledger.goals.byId('trip')?.saved, 300);
  });

  test('a page watching the goals hears of a change to one', () {
    final ledger = ledgerOf(today: day(2026, 10, 4));
    var heard = 0;
    LedgerBook(ledger)
        .watch(const {BookTopic.goals})
        .addListener(() => heard++);
    LedgerGoals(ledger)
      ..save(goalOf('trip'))
      ..put('trip', 300);
    expect(heard, 2);
  });
}
