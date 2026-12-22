import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../baseline/baseline_ledger.dart';
import '../../../support/goals.dart';

void main() {
  final today = day(2026, 10, 4);
  late Ledger ledger;
  late GoalCommands goals;
  setUp(() {
    ledger = ledgerOf(
      today: today,
      entries: [entryOf('e', day(2026, 10, 1), EntryType.income, 5000, 'bank')],
    );
    goals = ledger.goalCommands
      ..save(goalOf('trip', opening: 100))
      ..save(goalOf('car'));
  });

  Goal trip() => ledger.goals.byId('trip')!;
  Matcher refused<T extends RecordIssue>() => throwsA(
    isA<RecordRefused>().having((e) => e.issues, 'issues', [isA<T>()]),
  );

  test('one the rules refuse is not kept', () {
    expect(() => goals.save(goalOf('x', name: ' ')), refused<BlankGoalName>());
    expect(
      () => goals.save(goalOf('x', target: 0)),
      refused<MissingGoalTarget>(),
    );
    expect(ledger.goals.byId('x'), isNull);
  });

  test('put in today, or on the day given; the undo takes that one out, '
      'whatever came since', () {
    final undo = goals.put('trip', 300)!;
    goals
      ..put('trip', 300)
      ..put('trip', 50, on: day(2026, 9, 2));
    expect(trip().puts, [
      GoalPut(day(2026, 9, 2), 50),
      GoalPut(today, 300),
      GoalPut(today, 300),
    ]);
    undo();
    expect(trip().saved, 100 + 50 + 300);
  });

  test('no money moves: every balance stays', () {
    final before = ledger.balanceService.balance('bank');
    goals.put('trip', 300);
    expect(ledger.balanceService.balance('bank'), before);
    expect(ledger.entries.all, hasLength(1));
  });

  test('no more is taken out than it holds', () {
    expect(() => goals.put('trip', -101), refused<GoalOverdrawn>());
    expect(trip().puts, isEmpty);
    goals.put('trip', -100);
    expect(trip().saved, 0);
  });

  test('a put is taken away and put back; not one a later taking out '
      'needs', () {
    goals
      ..put('trip', 300, on: day(2026, 9, 2))
      ..put('trip', -350);
    final first = trip().puts.first;
    expect(() => goals.removePut('trip', first), refused<GoalOverdrawn>());
    final undo = goals.removePut('trip', trip().puts.last)!;
    expect(trip().saved, 400);
    undo();
    expect(trip().saved, 50);
  });

  test('ended today and run again, each undone', () {
    final undo = goals.setClosed('trip', closed: true)!;
    expect(trip().closedOn, today);
    expect(goals.setClosed('trip', closed: true), isNull);
    undo();
    expect(trip().closed, isFalse);
  });

  test('a goal taken away goes back where it stood', () {
    final undo = goals.removeGoal('trip')!;
    expect([for (final g in ledger.goals.all) g.id], ['car']);
    undo();
    expect([for (final g in ledger.goals.all) g.id], ['trip', 'car']);
    // Done twice, it is not there twice.
    undo();
    expect(ledger.goals.all, hasLength(2));
  });

  test('the undo of a change to a goal since taken away does nothing', () {
    final undos = [
      goals.put('trip', 300)!,
      goals.removePut('trip', GoalPut(today, 300))!,
      goals.setClosed('trip', closed: true)!,
    ];
    goals.removeGoal('trip');
    for (final undo in undos) {
      undo();
    }
    expect(ledger.goals.byId('trip'), isNull);
  });

  test('nothing to change hands back no undo', () {
    expect(goals.put('無', 5), isNull);
    expect(goals.put('trip', 0), isNull);
    expect(goals.removePut('trip', GoalPut(today, 5)), isNull);
    expect(goals.setClosed('無', closed: true), isNull);
    expect(goals.removeGoal('無'), isNull);
  });

  test('each change tells those who watch the goals, and no others', () {
    var told = 0, entries = 0;
    ledger.watch(const {Topic.goals}).addListener(() => told++);
    ledger.watch(const {Topic.entries}).addListener(() => entries++);
    goals.put('trip', 300)!();
    goals.setClosed('trip', closed: true);
    goals.removeGoal('trip')!();
    expect((told, entries), (5, 0));
  });
}
