import 'package:core/foundation_values.dart' show YearMonth;
import 'package:ledger_entries/model/goal.dart';

/// Where a goal stands against its plan: the same amount every month,
/// from the month it was set in to the month it is due, both counted.
sealed class GoalStanding {
  const GoalStanding();
}

/// Ended (`Goal.closedOn`).
final class GoalClosed extends GoalStanding {
  const GoalClosed(this.on);

  final DateTime on;
}

/// It holds its target; [on] is the day it came to it, null when it did
/// from the start.
final class GoalReached extends GoalStanding {
  const GoalReached(this.on);

  final DateTime? on;
}

/// No month in mind: nothing to keep up with.
final class GoalOpenEnded extends GoalStanding {
  const GoalOpenEnded();
}

/// Its month is over and [left] is still to go.
final class GoalOverdue extends GoalStanding {
  const GoalOverdue(this.left);

  final int left;
}

/// As much as the plan had by the end of last month, or more; or set only
/// last month, which is not judged by itself ([GoalPlan.isJudged]).
final class GoalOnTrack extends GoalStanding {
  const GoalOnTrack();
}

/// [by] less than the plan had by the end of last month.
final class GoalBehind extends GoalStanding {
  const GoalBehind(this.by);

  final int by;
}

/// A quarter of the way to the target: [percent] of it, [level], the
/// month the plan has it by, and the day it was come to.
final class GoalMark {
  const GoalMark({
    required this.percent,
    required this.level,
    required this.planned,
    required this.reached,
    required this.reachedOn,
    required this.late,
  });

  final int percent;
  final int level;

  /// The month the plan comes to it by the end of; null with no due
  /// month.
  final YearMonth? planned;

  /// Whether the goal holds it now.
  final bool reached;

  /// The day it was last come to; null when it is not held, or was from
  /// the start.
  final DateTime? reachedOn;

  /// Not held, its month over, and the goal judged ([GoalPlan.isJudged]).
  final bool late;
}

/// What a month put away on average, over so many whole months.
typedef GoalPace = ({int months, int perMonth});

/// A goal worked out as of a day: how far it is, what it needs a month
/// and whether it keeps up. Whole months count: what the month under way
/// still needs is never held against the goal until the month is over.
final class GoalPlan {
  GoalPlan(this.goal, DateTime today) : now = YearMonth.of(today);

  final Goal goal;

  /// The month it is worked out in.
  final YearMonth now;

  /// The marks on the way, in percent of the target.
  static const marksAt = [25, 50, 75, 100];

  /// The most months whose average is the pace ([pace]).
  static const paceMonths = 3;

  /// The furthest ahead an [estimate] is given, in months: past fifty
  /// years it says nothing.
  static const furthest = 600;

  int get target => goal.target;

  late final int saved = goal.saved;

  /// What is still to go; never below nothing.
  int get left => saved >= target ? 0 : target - saved;

  /// How much of the target it holds, 0 to 1.
  double get share => target <= 0 ? 0 : (saved / target).clamp(0.0, 1.0);

  /// [share] as a whole percent, rounded down: 100 only once it is there.
  int get percent => target <= 0 || saved <= 0
      ? 0
      : saved >= target
      ? 100
      : saved * 100 ~/ target;

  YearMonth get since => YearMonth.of(goal.since);

  YearMonth? get due => switch (goal.due) {
    final due? => YearMonth.of(due),
    null => null,
  };

  /// What was put in this month, less what was taken out.
  late final int putThisMonth = _sumOf(now);

  /// [putThisMonth], nothing when more was taken out than put in: what
  /// was taken is gone from [_base], and is not owed on top.
  int get _putIn => _atLeastNone(putThisMonth);

  /// What this month's share is worked out from: what it held as the
  /// month began, or what is there now when more was taken out since.
  int get _base => saved - _putIn;

  /// Whether it still asks for money: not ended, and short of its target
  /// as the month began.
  bool get asks => !goal.closed && _base < target;

  /// The months left to put money in, this one counted; 0 once its month
  /// is over, null with none.
  int? get monthsLeft => switch (due) {
    final due? => _atLeastNone(now.monthsUntil(due) + 1),
    null => null,
  };

  /// What each month left needs to come to the target in time, this one
  /// counted, rounded up; the same all month, whatever is put in
  /// meanwhile. Null with no month due or once it is over; 0 when it
  /// asks for nothing.
  int? get monthly => switch (monthsLeft) {
    null || 0 => null,
    final months => asks ? (target - _base + months - 1) ~/ months : 0,
  };

  /// What this month still needs ([monthly] less what was put in); 0 when
  /// it needs nothing more.
  int get leftThisMonth => _atLeastNone((monthly ?? 0) - _putIn);

  /// What was put in a month on average over the last whole months, at
  /// most [paceMonths], from the one it was set in on; null before a
  /// month is over.
  late final GoalPace? pace = _pace();

  GoalPace? _pace() {
    final over = since.monthsUntil(now);
    if (over <= 0) return null;
    final months = over < paceMonths ? over : paceMonths;
    var sum = 0;
    for (var i = 1; i <= months; i++) {
      sum += _sumOf(now.addMonths(-i));
    }
    return (months: months, perMonth: (sum / months).round());
  }

  /// The month it would come to its target in at its [pace], this month's
  /// share put in when it is not yet; null when it is there already, with
  /// no pace, or one that never gets there.
  YearMonth? get estimate {
    final perMonth = pace?.perMonth ?? 0;
    if (left == 0 || perMonth <= 0) return null;
    final after = target - _base - (perMonth > _putIn ? perMonth : _putIn);
    final months = after <= 0 ? 0 : (after + perMonth - 1) ~/ perMonth;
    return months > furthest ? null : now.addMonths(months);
  }

  /// How many months after its own the [estimate] is; null when it is in
  /// time, or either is not known.
  int? get monthsLate => switch ((due, estimate)) {
    (final due?, final estimate?) when due.monthsUntil(estimate) > 0 =>
      due.monthsUntil(estimate),
    _ => null,
  };

  /// What the plan has saved by the end of [month]; null with no month
  /// due.
  int? plannedBy(YearMonth month) {
    final due = this.due;
    if (due == null) return null;
    final months = since.monthsUntil(due) + 1;
    final over = (since.monthsUntil(month) + 1).clamp(0, months);
    return goal.opening + (target - goal.opening) * over ~/ months;
  }

  /// Whether what the plan had is held against it: once a whole month
  /// beside the one it was set in is over, or its last is. Only the month
  /// it was set in is kept, not the day, and one set on the 31st would be
  /// a whole month behind on the 1st.
  bool get isJudged => since.monthsUntil(now) > 1 || monthsLeft == 0;

  late final GoalStanding standing = _standing();

  GoalStanding _standing() {
    if (goal.closedOn case final on?) return GoalClosed(on);
    if (saved >= target) return GoalReached(_heldSince(target));
    final planned = plannedBy(now.previous);
    if (planned == null) return const GoalOpenEnded();
    if (monthsLeft == 0) return GoalOverdue(left);
    return isJudged && saved < planned
        ? GoalBehind(planned - saved)
        : const GoalOnTrack();
  }

  /// The day it came to its target, ended since or not; null when it does
  /// not hold it, or did from the start.
  late final DateTime? reachedOn = left == 0 ? _heldSince(target) : null;

  /// 25%, 50%, 75% and 100% of the target ([marksAt]).
  late final List<GoalMark> marks = [
    for (final percent in marksAt) _mark(percent),
  ];

  GoalMark _mark(int percent) {
    // Rounded up: the mark is held only once the whole share is.
    final level = (target * percent + 99) ~/ 100;
    final planned = _plannedMonth(level);
    final reached = saved >= level;
    return GoalMark(
      percent: percent,
      level: level,
      planned: planned,
      reached: reached,
      reachedOn: reached ? _heldSince(level) : null,
      late:
          !reached &&
          isJudged &&
          planned != null &&
          planned.monthsUntil(now) > 0,
    );
  }

  /// The first month the plan has [level] by the end of.
  YearMonth? _plannedMonth(int level) {
    final due = this.due;
    if (due == null) return null;
    final months = since.monthsUntil(due);
    for (var i = 0; i < months; i++) {
      final month = since.addMonths(i);
      if (plannedBy(month)! >= level) return month;
    }
    return due;
  }

  /// The day it last came to [level], which it holds now; null when it
  /// has from the start.
  DateTime? _heldSince(int level) {
    var held = goal.opening;
    DateTime? since;
    for (final put in goal.puts) {
      final before = held;
      held += put.amount;
      if (before < level && held >= level) since = put.on;
      if (held < level) since = null;
    }
    return since;
  }

  /// What was put in in [month], less what was taken out.
  int _sumOf(YearMonth month) => goal.puts.fold(
    0,
    (sum, put) => YearMonth.of(put.on) == month ? sum + put.amount : sum,
  );

  static int _atLeastNone(int value) => value < 0 ? 0 : value;
}
