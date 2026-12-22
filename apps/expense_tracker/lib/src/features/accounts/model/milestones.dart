import 'package:core/percent/percent.dart' show divideRounded;
import 'package:core/time/utc_days.dart' show monthStart;

import '../../../core/ledger/services/worth_trend.dart';

/// A net worth passed on the way: when it was first reached.
final class ReachedMilestone {
  const ReachedMilestone(this.level, this.month);

  final int level;

  /// Any day of the month it was first reached in; null when the book
  /// started above it, so no month can be said.
  final DateTime? month;
}

/// How long the next milestone may take, at the pace of the last year.
enum MilestoneOutlook {
  /// Some months, said as [Milestones.months].
  months,

  /// More than [Milestones.farthest] months: too far for a month to mean
  /// anything.
  far,

  /// The net worth did not grow, so no time can be said.
  still,

  /// The book is younger than a month: no pace is known yet.
  young,
}

/// The ruler of the net worth: a mark at each whole [step], those it
/// passed with the month it first did, the next one with how far it is
/// and about when, and the ones after.
///
/// The next one is the first whole step above the net worth now. One
/// passed before that the net worth fell under again is the next once
/// more: it is what is ahead now.
final class Milestones {
  const Milestones._({
    required this.step,
    required this.net,
    required this.reached,
    required this.next,
    required this.later,
    required this.outlook,
    required this.pace,
    required this.months,
    required this.estimate,
  });

  /// The marks around [net] today, [history] being the net worth at each
  /// month's end, oldest first, today last ([WorthTrend.months]).
  factory Milestones.of({
    required int step,
    required List<WorthPoint> history,
    required WorthPace? pace,
  }) {
    final today = history.last.day;
    final net = history.last.value;
    // Whole steps below nothing count too, so a book that owes more than
    // it holds has a next one as well.
    final next = nextOver(net, step);
    final under = next - step;
    final reached = <ReachedMilestone>[];
    for (var level = under; reached.length < shown; level -= step) {
      final month = _firstAt(level, history);
      // Zero and what is under it are no milestone to a book that never
      // owed more than it held.
      if (month == null && level <= 0) break;
      reached.insert(0, ReachedMilestone(level, month));
      if (month == null) break;
    }
    final months = pace?.monthsFor(next - net);
    final outlook = switch ((pace, months)) {
      (null, _) => MilestoneOutlook.young,
      (_, null) => MilestoneOutlook.still,
      (_, final months?) when months > farthest => MilestoneOutlook.far,
      _ => MilestoneOutlook.months,
    };
    return Milestones._(
      step: step,
      net: net,
      reached: List.unmodifiable(reached),
      next: next,
      later: next + step,
      outlook: outlook,
      pace: pace,
      months: months,
      estimate: outlook == MilestoneOutlook.months
          ? monthStart(today, months!)
          : null,
    );
  }

  /// How many marks passed are shown.
  static const shown = 2;

  /// The most months an estimate is said for: ten years.
  static const farthest = 120;

  /// The step a book starts with: every NT$100,000.
  static const defaultStep = 100000;

  /// The steps to choose from.
  static const steps = [50000, defaultStep, 200000, 500000, 1000000];

  /// A step typed by hand is held to whole 萬, as the marks are written,
  /// from one of them up.
  static const unit = 10000;

  /// The first whole [step] above [net].
  static int nextOver(int net, int step) => ((net / step).floor() + 1) * step;

  /// [typed] as a step: to the nearest whole [unit], at least one.
  static int stepOf(int typed) {
    final units = divideRounded(typed, unit);
    return (units < 1 ? 1 : units) * unit;
  }

  final int step;

  /// The net worth now.
  final int net;

  /// The last few marks passed, lowest first.
  final List<ReachedMilestone> reached;

  final int next;

  /// The mark after [next].
  final int later;

  final MilestoneOutlook outlook;
  final WorthPace? pace;

  /// How many months [next] is away at [pace]; null when none can be said.
  final int? months;

  /// The month [next] is estimated in; null unless [outlook] says months.
  final DateTime? estimate;

  /// How far [next] is.
  int get gap => next - net;

  /// The day of the first of [history] at [level] or above; null when it
  /// started there.
  static DateTime? _firstAt(int level, List<WorthPoint> history) {
    if (history.first.value >= level) return null;
    for (final p in history) {
      if (p.value >= level) return p.day;
    }
    return history.last.day;
  }
}
