import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model/goal.dart';
import 'package:ledger_goals/src/model/goals_book.dart';

import '../support/fake_goals.dart';
import '../support/goals.dart';

void main() {
  test('each change hands back what takes it back', () {
    final GoalsBook book = FakeGoals([goalOf(target: 1000)]);
    book.put('goal', 300)!();
    expect(book.goal('goal')!.saved, 0);
    book.put('goal', 300);
    book.removePut('goal', GoalPut(book.today, 300))!();
    expect(book.goal('goal')!.saved, 300);
    book.setClosed('goal', closed: true)!();
    expect(book.goal('goal')!.closed, isFalse);
    book.removeGoal('goal')!();
    expect(book.goals.single.saved, 300);
  });

  test('nothing to change hands back nothing', () {
    final GoalsBook book = FakeGoals([goalOf(target: 1000)]);
    expect(book.goal('other'), isNull);
    expect(book.put('other', 300), isNull);
    expect(book.put('goal', 0), isNull);
    expect(book.removePut('goal', GoalPut(book.today, 300)), isNull);
    expect(book.setClosed('goal', closed: false), isNull);
    expect(book.removeGoal('other'), isNull);
  });
}
