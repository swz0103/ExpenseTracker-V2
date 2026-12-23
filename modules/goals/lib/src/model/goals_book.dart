import 'package:ledger_entries/model/goal.dart';

/// What 存錢目標 reads of the book and changes in it. The app answers it
/// from its ledger (`app/ledger_goals.dart`), whose rules may refuse a
/// change: the pages make it through `GoalsLooks.refusalShown`.
abstract interface class GoalsBook {
  /// Every goal, in the order they were set.
  List<Goal> get goals;

  /// The goal [id]; null when it was taken away.
  Goal? goal(String id);

  /// The book's day today, as a UTC midnight.
  DateTime get today;

  /// An id for a new goal, never used before.
  String newId();

  /// Keeps [goal], new or changed.
  void save(Goal goal);

  /// Puts [amount] into the goal [id] today, or takes it out when below
  /// nothing; what takes it back (D82), or null when nothing was put.
  // Exception to undo rule: a declaration; the pages tell it with 復原.
  void Function()? put(String id, int amount);

  /// Takes [put] of the goal [id] away, as one written by mistake; what
  /// puts it back, or null when there is none such.
  // Exception to undo rule: a declaration; the pages tell it with 復原.
  void Function()? removePut(String id, GoalPut put);

  /// Ends the goal [id], or runs it again; what sets it back, or null
  /// when it already is so.
  // Exception to undo rule: a declaration; the pages tell it with 復原.
  void Function()? setClosed(String id, {required bool closed});

  /// Takes the goal [id] away; what puts it back, or null when there is
  /// none.
  // Exception to undo rule: a declaration; the pages tell it with 復原.
  void Function()? removeGoal(String id);
}
