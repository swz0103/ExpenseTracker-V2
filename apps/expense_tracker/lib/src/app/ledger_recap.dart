import 'package:core/foundation_values.dart' show YearMonth;
import 'package:ledger_goals/ledger_goals.dart';
import 'package:ledger_recap/ledger_recap.dart';

import '../core/ledger/ledger.dart';

/// The book as 月結回顧 reads it ([RecapReads]), over the app's [ledger];
/// a goal's figures are the goals module's own ([GoalPlan]).
final class LedgerRecap implements RecapReads {
  const LedgerRecap(this.ledger);

  final Ledger ledger;

  @override
  List<Entry> inMonth(int year, int month) =>
      // Exception to as-of-today: MonthFlow takes each entry through
      // countedOn.
      ledger.entries.inMonth(year, month);

  @override
  String? parentOf(String name) => ledger.categories.byName(name).parent;

  @override
  RecapCategory category(String name) {
    final c = ledger.category(name);
    return (icon: c.icon, color: c.color);
  }

  /// Each goal as the first of the month after found it, so what is put in
  /// since changes nothing: one set in later, or ended by then, is not
  /// among them.
  @override
  List<RecapGoal> goalsBy(YearMonth month) {
    final after = month.next.asUtcMidnight;
    final goals = GoalsMonth([
      for (final goal in ledger.goals.all)
        if (goal.since.isBefore(after) &&
            !(goal.closedOn?.isBefore(after) ?? false))
          goal.closedAt(null).withPuts([
            for (final put in goal.puts)
              if (put.on.isBefore(after)) put,
          ]),
    ], after);
    return [
      for (final plan in goals.running) _view(plan, month),
      // One that came to its target in the month is still news.
      for (final plan in goals.finished)
        if (plan.standing case GoalReached(:final on?)
            when YearMonth.of(on) == month)
          _view(plan, month),
    ];
  }

  RecapGoal _view(GoalPlan plan, YearMonth month) => RecapGoal(
    name: plan.goal.name,
    icon: plan.goal.icon,
    color: plan.goal.color,
    target: plan.target,
    saved: plan.saved,
    percent: plan.percent,
    put: [
      for (final put in plan.goal.puts)
        if (YearMonth.of(put.on) == month) put.amount,
    ].fold(0, (sum, amount) => sum + amount),
    monthly: plan.monthly,
    late: plan.standing is GoalOverdue,
  );
}
