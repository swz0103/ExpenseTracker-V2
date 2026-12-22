/// A savings goal as the book keeps it (存錢目標, D209): shared by the
/// app's ledger, which keeps and writes it, and the goals module, which
/// works out its figures. Whether one may be kept is `goalIssues`.
library;

/// Money set aside for something, in the home currency: what it should
/// come to, by when, and what was put into it and taken out.
///
/// It is a share of the money the accounts already hold, told apart in
/// the head: putting into a goal writes no entry and moves no balance.
final class Goal {
  const Goal({
    required this.id,
    required this.name,
    required this.icon,
    required this.color,
    required this.target,
    required this.since,
    this.due,
    this.opening = 0,
    this.puts = const [],
    this.closedOn,
  });

  /// What the goal is known by for good: its name can change.
  final String id;
  final String name;

  /// The name of its icon and its colour, as a category keeps them.
  final String icon;
  final int color;

  /// What it should come to; above nothing.
  final int target;

  /// The first day of the month it was set in: where its plan starts.
  final DateTime since;

  /// The first day of the month it should be reached by the end of; null
  /// for one with no month in mind, such as money for a rainy day.
  final DateTime? due;

  /// What was already saved for it when it was set.
  final int opening;

  /// What was put in and taken out since, the earliest first.
  final List<GoalPut> puts;

  /// The day it was ended: its money spent on what it was for, or no
  /// longer kept for it. Null while it runs.
  final DateTime? closedOn;

  /// What it holds: what it started with, and all put in less what was
  /// taken out.
  int get saved => puts.fold(opening, (sum, p) => sum + p.amount);

  /// Whether it has come to its target.
  bool get reached => saved >= target;

  /// Whether it was ended ([closedOn]).
  bool get closed => closedOn != null;

  /// This goal with [puts] in place of its own, the earliest first: those
  /// of one day in the order given.
  Goal withPuts(Iterable<GoalPut> puts) {
    final placed = [for (final (i, put) in puts.indexed) (i, put)]
      ..sort((a, b) {
        final byDay = a.$2.on.compareTo(b.$2.on);
        return byDay != 0 ? byDay : a.$1 - b.$1;
      });
    return _with(
      puts: List.unmodifiable([for (final (_, put) in placed) put]),
      closedOn: closedOn,
    );
  }

  /// This goal ended on [day], or running again with none.
  Goal closedAt(DateTime? day) => _with(puts: puts, closedOn: day);

  Goal _with({required List<GoalPut> puts, required DateTime? closedOn}) =>
      Goal(
        id: id,
        name: name,
        icon: icon,
        color: color,
        target: target,
        since: since,
        due: due,
        opening: opening,
        puts: puts,
        closedOn: closedOn,
      );
}

/// Money put into a goal on a day; taken out of it when [amount] is
/// below nothing.
final class GoalPut {
  const GoalPut(this.on, this.amount);

  /// The day, as a UTC midnight.
  final DateTime on;
  final int amount;

  @override
  bool operator ==(Object other) =>
      other is GoalPut && other.on == on && other.amount == amount;

  @override
  int get hashCode => Object.hash(on, amount);
}
