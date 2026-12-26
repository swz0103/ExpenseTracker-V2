import 'package:core/foundation_values.dart' show YearMonth;
import 'package:domain/data_exchange.dart' show shopName;
import 'package:ledger_entries/model.dart';
import 'package:ledger_entries/rules.dart' show topOf;

import '../model/recap_reads.dart';
import '../model/words.dart';
import 'month_flow.dart';

/// One card of 月結回顧: one thing the month looked back on has to tell.
sealed class RecapStory {
  const RecapStory();
}

/// 存下多少: what was left of the month's income beside the month before,
/// and the days something was written down on.
final class SavedStory extends RecapStory {
  const SavedStory(this.now, this.before);

  final MonthFlow now;
  final MonthFlow before;
}

/// What a lunch of the month cost on average (`each`), and how many of
/// them the category most was spent on comes to (`count`).
typedef Lunches = ({int each, int count});

/// 最多花在: the category most was spent on, in lunches, or how much of
/// every 100 went there when too few lunches are written down to tell
/// what one costs; then the next few.
final class MostStory extends RecapStory {
  const MostStory._(
    this.name,
    this.spent,
    this.ofHundred,
    this.lunches,
    this.next,
  );

  /// The story of [now]; null when nothing was spent.
  static MostStory? of(MonthFlow now) {
    if (now.largest.isEmpty) return null;
    final (name, spent) = now.largest.first;
    // Of all spent under any category, so what was given back under one
    // takes nothing from the rest.
    final all = now.largest.fold(0, (sum, c) => sum + c.$2);
    final each = _lunch(now.entries);
    final count = each == null ? 0 : (spent / each).round();
    return MostStory._(
      name,
      spent,
      (spent * 100 / all).round(),
      each == null || count == 0 ? null : (each: each, count: count),
      List.unmodifiable(now.largest.skip(1).take(nextShown)),
    );
  }

  /// How many categories come after the first.
  static const nextShown = 3;

  /// The fewest lunches whose average says what one costs.
  static const fewestLunches = 3;

  final String name;
  final int spent;

  /// How much of every 100 spent went there.
  final int ofHundred;
  final Lunches? lunches;

  /// The next categories, with what was spent on each.
  final List<(String, int)> next;

  /// What a lunch cost on average: the spending written down as 午餐, in
  /// its note or as its category; null with fewer than [fewestLunches].
  static int? _lunch(List<Entry> entries) {
    var sum = 0;
    var count = 0;
    for (final e in entries) {
      final cost = _lunchIn(e);
      if (cost <= 0) continue;
      sum += cost;
      count++;
    }
    if (count < fewestLunches) return null;
    final each = (sum / count).round();
    return each > 0 ? each : null;
  }

  static int _lunchIn(Entry e) {
    if (e.type != EntryType.expense) return 0;
    if (e.note.contains(RecapWords.lunch)) return e.spending;
    return e.spendingParts
        .where((part) => part.$1.contains(RecapWords.lunch))
        .fold(0, (sum, part) => sum + part.$2);
  }
}

/// When a shop is mostly gone to.
enum VisitHabit { weekends, weekdays, both }

/// 最常去: the merchant paid most often, with the day of every visit.
final class VisitsStory extends RecapStory {
  const VisitsStory._(
    this.merchant,
    this.days,
    this.spent,
    this.habit,
    this.next,
  );

  /// The story of [now]; null when no merchant was paid twice.
  static VisitsStory? of(MonthFlow now) {
    final visits = <String, List<Entry>>{};
    for (final e in now.entries) {
      // As a report counts a merchant's times.
      if (e.type != EntryType.expense || e.merchant.isEmpty) continue;
      (visits[e.merchant] ??= []).add(e);
    }
    int spentAt(String merchant) =>
        visits[merchant]!.fold(0, (sum, e) => sum + e.spending);
    final often = visits.keys.toList()
      ..sort((a, b) {
        final byTimes = visits[b]!.length.compareTo(visits[a]!.length);
        if (byTimes != 0) return byTimes;
        final bySpent = spentAt(b).compareTo(spentAt(a));
        return bySpent != 0 ? bySpent : a.compareTo(b);
      });
    if (often.isEmpty || visits[often.first]!.length < fewestVisits) {
      return null;
    }
    final top = visits[often.first]!;
    return VisitsStory._(
      often.first,
      List.unmodifiable([for (final e in top) e.date]..sort()),
      spentAt(often.first),
      _habitOf(top),
      List.unmodifiable([
        for (final merchant in often.skip(1).take(nextShown))
          (merchant, visits[merchant]!.length, spentAt(merchant)),
      ]),
    );
  }

  /// How many merchants come after the first.
  static const nextShown = 2;

  /// The fewest visits worth a card of stamps.
  static const fewestVisits = 2;

  /// The fewest visits a habit is seen in.
  static const _fewestForHabit = 3;

  final String merchant;

  /// The day of each visit, in order.
  final List<DateTime> days;
  final int spent;

  /// Null when there are too few visits to tell.
  final VisitHabit? habit;

  /// The next merchants, how many times each was paid and how much.
  final List<(String, int, int)> next;

  int get each => (spent / days.length).round();

  /// More than half on weekends, or at most one in five.
  static VisitHabit? _habitOf(List<Entry> visits) {
    if (visits.length < _fewestForHabit) return null;
    final weekends = visits
        .where((e) => e.date.weekday >= DateTime.saturday)
        .length;
    if (weekends * 2 > visits.length) return VisitHabit.weekends;
    return weekends * 5 <= visits.length
        ? VisitHabit.weekdays
        : VisitHabit.both;
  }
}

/// How much less or more was spent on a category than the month before.
final class SpendingChange {
  const SpendingChange(this.category, this.by, [this.once]);

  final String category;

  /// Always above nothing: which way it went is the list it is in.
  final int by;

  /// The one large purchase that makes up most of a rise, and what it
  /// cost; null when no one purchase does.
  final (String, int)? once;
}

/// 跟上月比: each category that cost less than the month before, and each
/// that cost more. The month before less [lessBy], with [moreBy], is this
/// month, to the dollar.
final class VersusStory extends RecapStory {
  const VersusStory._(this.before, this.now, this.less, this.more);

  /// The story of [now] against [before]; null when nothing was spent the
  /// month before, or nothing changed.
  static VersusStory? of(MonthFlow now, MonthFlow before) {
    if (before.expense <= 0) return null;
    final less = <SpendingChange>[];
    final more = <SpendingChange>[];
    for (final name in {...now.byCategory.keys, ...before.byCategory.keys}) {
      final by = (now.byCategory[name] ?? 0) - (before.byCategory[name] ?? 0);
      if (by < 0) less.add(SpendingChange(name, -by));
      if (by > 0) {
        more.add(SpendingChange(name, by, _once(now, before, name, by)));
      }
    }
    if (less.isEmpty && more.isEmpty) return null;
    return VersusStory._(
      before.expense,
      now.expense,
      _bySize(less),
      _bySize(more),
    );
  }

  /// What was spent the month before, and in the month.
  final int before;
  final int now;

  /// The largest change first, a tie by name.
  final List<SpendingChange> less;
  final List<SpendingChange> more;

  int get lessBy => _sum(less);
  int get moreBy => _sum(more);

  static int _sum(List<SpendingChange> changes) =>
      changes.fold(0, (sum, c) => sum + c.by);

  static List<SpendingChange> _bySize(List<SpendingChange> changes) =>
      List.unmodifiable(
        changes..sort((a, b) {
          final bySize = b.by.compareTo(a.by);
          return bySize != 0 ? bySize : a.category.compareTo(b.category);
        }),
      );

  /// The purchase that makes up most of a rise of [by] on [category]: the
  /// month's largest there, when it is that much larger than the largest
  /// of the month before. A rent paid in both explains no rise.
  static (String, int)? _once(
    MonthFlow now,
    MonthFlow before,
    String category,
    int by,
  ) {
    final (entry, cost) = _largestOn(now, category);
    final (_, was) = _largestOn(before, category);
    if (entry == null || (cost - was) * 5 < by * 3) return null;
    final what = entry.merchant.isNotEmpty
        ? shopName(entry.merchant)
        : entry.note;
    return what.isEmpty ? null : (what, cost);
  }

  static (Entry?, int) _largestOn(MonthFlow flow, String category) {
    Entry? largest;
    var most = 0;
    for (final e in flow.entries) {
      var cost = 0;
      for (final (name, value) in e.spendingParts) {
        if (topOf(name, flow.parentOf) == category) cost += value;
      }
      if (cost > most) {
        most = cost;
        largest = e;
      }
    }
    return (largest, most);
  }
}

/// 存錢目標: how far on its way the first goal was as the month ended,
/// and the others.
final class GoalsStory extends RecapStory {
  const GoalsStory(this.main, this.others);

  final RecapGoal main;
  final List<RecapGoal> others;
}

/// The cards of [month] in [reads], as of [today], in their order; only
/// 存下多少 is always among them, the rest when the month has it to tell.
/// None for a month nothing was written down in.
List<RecapStory> recapOf(RecapReads reads, YearMonth month, DateTime today) {
  MonthFlow flowOf(YearMonth m) => MonthFlow.of(
    reads.inMonth(m.year, m.month),
    today,
    parentOf: reads.parentOf,
  );
  final now = flowOf(month);
  if (now.entries.isEmpty) return const [];
  final before = flowOf(month.previous);
  final goals = reads.goalsBy(month);
  return [
    SavedStory(now, before),
    ?MostStory.of(now),
    ?VisitsStory.of(now),
    ?VersusStory.of(now, before),
    if (goals.isNotEmpty) GoalsStory(goals.first, goals.sublist(1)),
  ];
}

/// Whether [month] has anything to look back on in [reads], as of
/// [today]: asked by 首頁 on every build, so only that.
bool hasRecap(RecapReads reads, YearMonth month, DateTime today) =>
    reads.inMonth(month.year, month.month).any((e) => !isPlanned(e, today));
