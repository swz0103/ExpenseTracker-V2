import 'package:expense_tracker/src/core/ledger/repositories/goal_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/goals.dart';

void main() {
  List<String> names(GoalRepository r) => [for (final g in r.all) g.name];

  test('a goal kept again stays where it stood; a new one is last', () {
    final goals = GoalRepository([goalOf('a'), goalOf('b')]);
    goals
      ..put(goalOf('a', name: '換機'))
      ..put(goalOf('c'));
    expect(names(goals), ['換機', 'b', 'c']);
    expect(goals.byId('b')?.name, 'b');
    expect(goals.byId('無'), isNull);
    expect(goals.all.clear, throwsUnsupportedError);
  });

  test('one taken away goes back where it stood, or last', () {
    final goals = GoalRepository([goalOf('a'), goalOf('b'), goalOf('c')]);
    final gone = goals.byId('b')!;
    expect(goals.remove('b'), same(gone));
    expect(goals.remove('b'), isNull);
    expect(goals.putBack(gone), isTrue);
    expect(names(goals), ['a', 'b', 'c']);
    expect(goals.putBack(gone), isFalse);
    expect(goals.putBack(goalOf('d')), isTrue);
    expect(names(goals), ['a', 'b', 'c', 'd']);
  });

  test('the goals of a book read again take the place of all', () {
    final goals = GoalRepository([goalOf('a')]);
    goals.replaceWith(GoalRepository([goalOf('x'), goalOf('y')]));
    expect(names(goals), ['x', 'y']);
    goals.replaceWith(goals);
    expect(names(goals), ['x', 'y']);
  });
}
