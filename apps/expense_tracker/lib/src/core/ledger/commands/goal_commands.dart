import 'package:ledger_entries/rules.dart' show goalIssues;

import '../cache/topic.dart';
import '../models/models.dart';
import '../persistence/write_batch.dart';
import '../repositories/goal_repository.dart';
import 'command_context.dart';
import 'command_exceptions.dart';
import 'undo.dart';

/// Writes the savings goals (存錢目標). No entry and no account's balance
/// changes with one: what a goal holds is a share of the money the
/// accounts have.
final class GoalCommands {
  GoalCommands({required this._context, required GoalRepository goalRepository})
    : _goals = goalRepository;

  final CommandContext _context;
  final GoalRepository _goals;

  /// Keeps [goal], new or changed; one the rules refuse throws a
  /// [RecordRefused].
  void save(Goal goal) {
    final issues = goalIssues(goal, currency: homeCode);
    if (issues.isNotEmpty) throw RecordRefused(issues);
    _keep(goal);
  }

  /// Puts [amount] into the goal [id] on [on] (today when not given), or
  /// takes it out when below nothing; the [Undo] takes that one put away
  /// again, whatever was put since. Throws a [RecordRefused] for more
  /// taken out than it held. Null when the book has no such goal, or
  /// [amount] is nothing.
  Undo? put(String id, int amount, {DateTime? on}) {
    final goal = _goals.byId(id);
    if (goal == null || amount == 0) return null;
    final put = GoalPut(on ?? _context.today, amount);
    save(goal.withPuts([...goal.puts, put]));
    return () => _drop(id, put);
  }

  /// Takes [put] away from the goal [id], as one written by mistake; the
  /// [Undo] puts it back. Throws a [RecordRefused] when what was taken
  /// out after it would leave the goal below nothing. Null when the goal
  /// has no such put.
  Undo? removePut(String id, GoalPut put) {
    if (!_drop(id, put)) return null;
    return () {
      final goal = _goals.byId(id);
      if (goal != null) save(goal.withPuts([...goal.puts, put]));
    };
  }

  /// Takes one [put] away from the goal [id]; whether it had one.
  bool _drop(String id, GoalPut put) {
    final goal = _goals.byId(id);
    if (goal == null || !goal.puts.contains(put)) return false;
    save(goal.withPuts([...goal.puts]..remove(put)));
    return true;
  }

  /// Ends the goal [id] today, its money no longer kept for it, or runs
  /// it again; the [Undo] sets it back. Null when there is none, or it
  /// already is so.
  Undo? setClosed(String id, {required bool closed}) {
    final goal = _goals.byId(id);
    if (goal == null || goal.closed == closed) return null;
    _keep(goal.closedAt(closed ? _context.today : null));
    return () {
      final now = _goals.byId(id);
      if (now != null) _keep(now.closedAt(goal.closedOn));
    };
  }

  /// Takes the goal [id] away; the [Undo] puts it back where it stood.
  /// Null when there is none.
  Undo? removeGoal(String id) {
    final goal = _goals.byId(id);
    final at = _goals.remove(id);
    if (goal == null || at == null) return null;
    _context.changed(const {Topic.goals});
    _context.keep(WriteBatch(dropped: [(Collection.goal, id)]));
    return () {
      if (_goals.byId(id) != null) return;
      _goals.putAt(at, goal);
      _context.changed(const {Topic.goals});
      _context.keep(WriteBatch(goals: [goal], putBack: true));
    };
  }

  void _keep(Goal goal) {
    _goals.put(goal);
    _context.changed(const {Topic.goals});
    _context.keep(WriteBatch(goals: [goal]));
  }
}
