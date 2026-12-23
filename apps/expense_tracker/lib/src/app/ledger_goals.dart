import 'package:ledger_goals/ledger_goals.dart';

import '../core/ledger/ledger.dart';

/// The goals as the goals module's pages read and change them
/// ([GoalsBook]), over the app's [ledger] and its goal commands.
final class LedgerGoals implements GoalsBook {
  const LedgerGoals(this.ledger);

  final Ledger ledger;

  @override
  List<Goal> get goals => ledger.goals.all;

  @override
  Goal? goal(String id) => ledger.goals.byId(id);

  @override
  DateTime get today => ledger.today;

  @override
  String newId() => ledger.newId();

  @override
  void save(Goal goal) => ledger.goalCommands.save(goal);

  @override
  // Exception to undo rule: the module's pages tell it with 復原.
  void Function()? put(String id, int amount) =>
      // Exception to undo rule: the module's pages tell it with 復原.
      ledger.goalCommands.put(id, amount);

  @override
  // Exception to undo rule: the module's pages tell it with 復原.
  void Function()? removePut(String id, GoalPut put) =>
      // Exception to undo rule: the module's pages tell it with 復原.
      ledger.goalCommands.removePut(id, put);

  @override
  // Exception to undo rule: the module's pages tell it with 復原.
  void Function()? setClosed(String id, {required bool closed}) =>
      // Exception to undo rule: the module's pages tell it with 復原.
      ledger.goalCommands.setClosed(id, closed: closed);

  @override
  // Exception to undo rule: the module's pages tell it with 復原.
  void Function()? removeGoal(String id) =>
      // Exception to undo rule: the module's pages tell it with 復原.
      ledger.goalCommands.removeGoal(id);
}
