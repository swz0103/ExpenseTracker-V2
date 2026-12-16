import 'package:core/time/utc_days.dart' show monthStarts;

import '../models/models.dart';
import '../repositories/entry_repository.dart';
import 'month_groups.dart';

/// A month's income (dividends included), spending and dividends.
typedef MonthSums = ({int income, int expense, int dividends});

/// What the reads over the whole book (the merchants, the tags, when each
/// account was last used, the latest spending at each merchant) count,
/// counted a month at a time and kept with each month's list: a save makes
/// a new list of the months it touches only, so the reads after it count
/// those months again and add up the rest as kept (review 32 1.2), rather
/// than going through every entry.
///
/// Each read gives what one pass over the entries in the order written
/// gives, the order of first appearance included: each month's count
/// keeps where in that order each name first appears ([EntryReader.orderOf]),
/// and the months' counts are put together by it.
final class MonthTallies {
  MonthTallies(this._entries);

  final EntryReader _entries;

  /// Each month's counts, kept with the month's list.
  static final _kept = Expando<_Tally>('monthTally');

  /// Each month's counts as of [today], the oldest month first.
  List<_Tally> _months(DateTime today) => [
    // Exception to as-of-today: each month's counts take its entries
    // through countsOn themselves.
    for (final month in _entries.newestMonths) _tallyOf(month, today),
  ].reversed.toList();

  _Tally _tallyOf(List<Entry> month, DateTime today) {
    // A month is newest first: its first entry is its latest, its day
    // read once and kept with the month's counts (review 152 R152-2). A
    // month with none later than today counts the same on any day since.
    final kept = _kept[month];
    final newest = kept?.newest ?? month.first.date;
    final planned = newest.isAfter(today);
    if (kept != null && kept.today == (planned ? today : null)) return kept;
    return _kept[month] = _Tally(
      month,
      newest,
      planned ? today : null,
      _entries,
    );
  }

  /// The income, spending and dividends of [year]/[month], of its entries
  /// that count [today]: worked out in one pass and kept with the month's
  /// list, the one source of a month's three sums the screens read
  /// (review 148 R148-3). The same sums as the reports' tally of the month.
  MonthSums sumsOf(int year, int month, DateTime today) {
    // Exception to as-of-today: the tally takes its entries through
    // countsOn.
    final list = _entries.inMonth(year, month);
    if (list.isEmpty) return (income: 0, expense: 0, dividends: 0);
    return _tallyOf(list, today).sums;
  }

  /// The categories of [year]/[month]'s spending, or [income], with how
  /// many of its entries that count [today] are of each: kept with the
  /// month's list, so a save counts its month again, not the month before
  /// (review 152 R152-2).
  Map<String, int> usesOf(
    int year,
    int month,
    DateTime today, {
    required bool income,
  }) {
    // Exception to as-of-today: the tally takes its entries through
    // countsOn.
    final list = _entries.inMonth(year, month);
    if (list.isEmpty) return const {};
    return _tallyOf(list, today).uses[income ? 1 : 0];
  }

  /// The entries alike under [kind] (its [Alike.keyOf]) among those that
  /// count [today] from [since] on, each key with how many, the latest
  /// and where the first was written; the keys in the order first met
  /// going through the months oldest first, each in its own order. Put
  /// together from each month's groups, kept with the month's list (the
  /// month [since] falls in from [since] on, kept for that day), so a
  /// save groups its month again, not 90 days (review 152 R152-2).
  Map<Object, AlikeGroup> alikeSince(
    Alike kind,
    DateTime since,
    DateTime today,
  ) {
    final merged = <Object, AlikeGroup>{};
    for (final m in monthStarts(since, today)) {
      // Exception to as-of-today: the tally takes its entries through
      // countsOn.
      final month = _entries.inMonth(m.year, m.month);
      if (month.isEmpty) continue;
      final tally = _tallyOf(month, today);
      final groups = m.isBefore(since) ? tally.alikeSince(since) : tally.alike;
      for (final MapEntry(:key, :value) in groups[kind.index].entries) {
        final had = merged[key];
        if (had == null) {
          merged[key] = value.copy();
        } else {
          had.join(value);
        }
      }
    }
    return merged;
  }

  /// [part] of each month's counts as of [today] put together, by name.
  Map<String, _Seen> _merged(
    DateTime today,
    Map<String, _Seen> Function(_Tally tally) part,
  ) {
    final merged = <String, _Seen>{};
    for (final tally in _months(today)) {
      for (final MapEntry(:key, :value) in part(tally).entries) {
        final had = merged[key];
        if (had == null) {
          merged[key] = value.copy();
        } else {
          had.join(value);
        }
      }
    }
    return merged;
  }

  /// The names of [merged] in the order first written.
  static List<String> _inOrder(Map<String, _Seen> merged) =>
      merged.keys.toList()..sort((a, b) => merged[a]!.compareTo(merged[b]!));

  /// The last day each account was used on, as the one an entry is of or
  /// the one it moves money to, among the entries that count [today]; in
  /// the order each was first used.
  Map<String, DateTime> lastUsedOn(DateTime today) {
    final merged = _merged(today, (t) => t.lastUsed);
    return Map.unmodifiable({
      for (final id in _inOrder(merged)) id: merged[id]!.last!,
    });
  }

  /// Every merchant written, in the order first written, with how many
  /// entries that count [today] name it.
  Map<String, int> merchantUses(DateTime today) {
    final merged = _merged(today, (t) => t.merchants);
    return {for (final name in _inOrder(merged)) name: merged[name]!.count};
  }

  /// The latest spending at each merchant that counts [today]: of the
  /// latest day, the last written.
  Map<String, Entry> latestSpending(DateTime today) {
    final latest = <String, Entry>{};
    for (final tally in _months(today)) {
      // Months oldest first: a later month's latest is later.
      latest.addAll(tally.latest);
    }
    return latest;
  }

  /// Every tag on an entry that counts [today], with how many carry it and
  /// their spending, in the order first carried.
  List<(String, int, int)> tagUses(DateTime today) {
    final merged = _merged(today, (t) => t.tags);
    return [
      for (final tag in _inOrder(merged))
        (tag, merged[tag]!.count, merged[tag]!.sum),
    ];
  }

  /// Every tag written, on any entry, in the order first written.
  List<String> tagsWritten(DateTime today) =>
      _inOrder(_merged(today, (t) => t.known));

  /// Every tag written, on any entry, in the order first written, with
  /// the day of the latest entry that carries it: a refund's only when
  /// no other carries it, as a refund days later is no later use of a
  /// trip (review 88, R88-4).
  Map<String, DateTime> tagsLastWritten(DateTime today) {
    final merged = _merged(today, (t) => t.known);
    return {
      for (final tag in _inOrder(merged))
        tag: merged[tag]!.last ?? merged[tag]!.lastRefund!,
    };
  }

  /// Every entry carrying [tag], 預定 ones too, the newest months first.
  Iterable<Entry> tagged(String tag, DateTime today) sync* {
    for (final tally in _months(today).reversed) {
      yield* tally.tagged[tag] ?? const <Entry>[];
    }
  }

  /// The sums of [tag] as a project, of its entries that count [today]
  /// ([TagSums]); null when none carries it. Each month's kept with the
  /// month's list and put together newest month first, so a save sums its
  /// month again, not the whole tag (review 152 R152-3).
  TagSums? tagSums(String tag, DateTime today) {
    TagSums? merged;
    for (final tally in _months(today).reversed) {
      final sums = tally.tagSums(tag);
      if (sums == null) continue;
      merged == null ? merged = sums.copy() : merged.join(sums);
    }
    return merged;
  }

  /// Every entry naming [merchant], 預定 ones too, the newest months
  /// first.
  Iterable<Entry> visits(String merchant, DateTime today) sync* {
    for (final tally in _months(today).reversed) {
      yield* tally.visits[merchant] ?? const <Entry>[];
    }
  }

  /// The tag first on the latest entry that carries one and counts
  /// [today]; of a day's, the first written.
  String? latestTag(DateTime today) {
    for (final tally in _months(today).reversed) {
      if (tally.latestTagged case final e?) return e.tags.first;
    }
    return null;
  }

  /// Spending by merchant among the entries that count [today], with how
  /// many times each was paid: each merchant as a read of the months,
  /// oldest first and each in its own order, first finds it.
  List<(String, int, int)> merchantSpending(DateTime today) {
    final merged = <String, _Seen>{};
    for (final tally in _months(today)) {
      for (final MapEntry(:key, :value) in tally.spending.entries) {
        final had = merged[key];
        if (had == null) {
          merged[key] = value.copy();
        } else {
          had.join(value);
        }
      }
    }
    return [
      for (final MapEntry(:key, :value) in merged.entries)
        (key, value.count, value.sum),
    ];
  }
}

/// A name met in the entries: where first, in one pass over them in the
/// order written (the entry's place, [EntryReader.orderOf], then where in
/// the entry: its account before the one it moves money to, its tags in
/// turn), how many times, their sum and the latest day.
final class _Seen {
  _Seen(this.place, this.index);

  int place;
  int index;
  var count = 0;
  var sum = 0;
  DateTime? last;

  /// Notes one more, met at [place] and [index].
  void meet(int place, int index) {
    if (place < this.place || (place == this.place && index < this.index)) {
      this.place = place;
      this.index = index;
    }
  }

  /// The latest day of a refund met, for a name met on refunds only.
  DateTime? lastRefund;

  void day(DateTime date) {
    final had = last;
    if (had == null || date.isAfter(had)) last = date;
  }

  void refundDay(DateTime date) {
    final had = lastRefund;
    if (had == null || date.isAfter(had)) lastRefund = date;
  }

  _Seen copy() => _Seen(place, index)
    ..count = count
    ..sum = sum
    ..last = last
    ..lastRefund = lastRefund;

  /// Takes [other]'s in as well.
  void join(_Seen other) {
    meet(other.place, other.index);
    count += other.count;
    sum += other.sum;
    if (other.last case final date?) day(date);
    if (other.lastRefund case final date?) refundDay(date);
  }

  int compareTo(_Seen other) {
    final byPlace = place.compareTo(other.place);
    return byPlace != 0 ? byPlace : index.compareTo(other.index);
  }
}

/// One month's counts, each worked out on its first read: of the entries
/// that count on [today], or of all of them when none is later than any
/// day it is read on (null).
final class _Tally {
  _Tally(this._month, this.newest, this.today, this._entries);

  final List<Entry> _month;

  /// The day of the month's latest entry, its first.
  final DateTime newest;
  final DateTime? today;
  final EntryReader _entries;

  bool _counts(Entry e) => switch (today) {
    final day? => countsOn(e.date, day),
    null => true,
  };

  /// The month's income, spending and dividends, of the entries counted.
  late final MonthSums sums = () {
    var income = 0;
    var expense = 0;
    var dividends = 0;
    for (final e in _month) {
      if (!_counts(e)) continue;
      income += e.earning;
      expense += e.spending;
      dividends += e.dividendNet;
    }
    return (income: income, expense: expense, dividends: dividends);
  }();

  /// Where each entry stands in the order written, in the month's order.
  late final List<int> _places = [
    for (final e in _month) _entries.orderOf(e.id),
  ];

  /// [found]'s [name], met at [i] (and [index] within the entry).
  _Seen _meet(Map<String, _Seen> found, String name, int i, int index) {
    final had = found[name];
    if (had == null) return found[name] = _Seen(_places[i], index);
    return had..meet(_places[i], index);
  }

  /// Each account's first use and last day.
  late final Map<String, _Seen> lastUsed = () {
    final found = <String, _Seen>{};
    for (var i = 0; i < _month.length; i++) {
      final e = _month[i];
      if (!_counts(e)) continue;
      _meet(found, e.account, i, 0).day(e.date);
      if (e.to case final to?) _meet(found, to, i, 1).day(e.date);
    }
    return found;
  }();

  /// Each merchant's first place, of every entry, and its uses counted.
  late final Map<String, _Seen> merchants = () {
    final found = <String, _Seen>{};
    for (var i = 0; i < _month.length; i++) {
      final e = _month[i];
      if (e.merchant.isEmpty) continue;
      final seen = _meet(found, e.merchant, i, 0);
      if (_counts(e)) seen.count++;
    }
    return found;
  }();

  /// The latest spending at each merchant: the month is newest day first,
  /// the last written first within a day, so the first found.
  late final Map<String, Entry> latest = {
    for (final e in _month.reversed)
      if (e.merchant.isNotEmpty && e.type == EntryType.expense && _counts(e))
        e.merchant: e,
  };

  /// Each tag's first use, uses and spending, of the entries counted.
  late final Map<String, _Seen> tags = () {
    final found = <String, _Seen>{};
    for (var i = 0; i < _month.length; i++) {
      final e = _month[i];
      if (e.tags.isEmpty || !_counts(e)) continue;
      for (var k = 0; k < e.tags.length; k++) {
        _meet(found, e.tags[k], i, k)
          ..count += 1
          ..sum += e.spending;
      }
    }
    return found;
  }();

  /// Each tag's first use and latest day, of every entry; a refund's day
  /// kept apart (review 88, R88-4).
  late final Map<String, _Seen> known = () {
    final found = <String, _Seen>{};
    for (var i = 0; i < _month.length; i++) {
      final e = _month[i];
      for (var k = 0; k < e.tags.length; k++) {
        final seen = _meet(found, e.tags[k], i, k);
        e.isRefund ? seen.refundDay(e.date) : seen.day(e.date);
      }
    }
    return found;
  }();

  /// The entries carrying each tag, of every entry, in the month's order.
  late final Map<String, List<Entry>> tagged = () {
    final found = <String, List<Entry>>{};
    for (final e in _month) {
      for (final tag in e.tags.toSet()) {
        (found[tag] ??= []).add(e);
      }
    }
    return found;
  }();

  /// Each tag's sums as a project ([TagSums]), worked out on first ask.
  final _tagSums = <String, TagSums>{};

  /// [tag]'s sums as a project in the month; null when no entry carries
  /// it.
  TagSums? tagSums(String tag) {
    final entries = tagged[tag];
    if (entries == null) return null;
    return _tagSums[tag] ??= TagSums.of(entries, _counts);
  }

  /// The entries naming each merchant, of every entry, in the month's
  /// order.
  late final Map<String, List<Entry>> visits = () {
    final found = <String, List<Entry>>{};
    for (final e in _month) {
      if (e.merchant.isNotEmpty) (found[e.merchant] ??= []).add(e);
    }
    return found;
  }();

  /// The latest entry with a tag, of those counted and not a refund (a
  /// refund carries its purchase's tags, review 88, R88-4): of the latest
  /// day, the first written.
  late final Entry? latestTagged = () {
    Entry? latest;
    DateTime? latestDay;
    var place = 0;
    for (var i = 0; i < _month.length; i++) {
      final e = _month[i];
      if (e.tags.isEmpty || e.isRefund) continue;
      // Its date read once (review 152 R152-3).
      final day = e.date;
      if (today case final on? when !countsOn(day, on)) continue;
      final later = latestDay == null ? 1 : day.compareTo(latestDay);
      if (later > 0 || (later == 0 && _places[i] < place)) {
        latest = e;
        latestDay = day;
        place = _places[i];
      }
    }
    return latest;
  }();

  /// How many of the entries counted are of each category: spending
  /// first, then income.
  late final List<Map<String, int>> uses = () {
    final found = [<String, int>{}, <String, int>{}];
    for (final e in _month) {
      final side = switch (e.type) {
        EntryType.expense => 0,
        EntryType.income => 1,
        _ => null,
      };
      if (side == null || !_counts(e)) continue;
      found[side][e.category] = (found[side][e.category] ?? 0) + 1;
    }
    return found;
  }();

  /// The entries counted grouped as alike, each [Alike] by its key.
  late final List<Map<Object, AlikeGroup>> alike = _alikeFrom(null);

  /// The groups from a day on, and the day.
  (DateTime, List<Map<Object, AlikeGroup>>)? _since;

  /// The entries counted from [since] on grouped as alike: kept for the
  /// day, which moves once a day.
  List<Map<Object, AlikeGroup>> alikeSince(DateTime since) {
    if (_since case (final day, final groups) when day == since) return groups;
    final groups = _alikeFrom(since);
    _since = (since, groups);
    return groups;
  }

  List<Map<Object, AlikeGroup>> _alikeFrom(DateTime? since) {
    final found = [for (final _ in Alike.values) <Object, AlikeGroup>{}];
    for (var i = 0; i < _month.length; i++) {
      final e = _month[i];
      final (kind, key) = Alike.keyOf(e) ?? (null, null);
      if (kind == null || key == null) continue;
      // Its date read once, for whether it counts and how late it is.
      final day = e.date;
      if (today case final on? when !countsOn(day, on)) continue;
      if (since != null && day.isBefore(since)) continue;
      final groups = found[kind.index];
      final had = groups[key];
      if (had == null) {
        groups[key] = AlikeGroup(e, day, _places[i]);
      } else {
        had.add(e, day, _places[i]);
      }
    }
    return found;
  }

  /// Spending and payments at each merchant, of the entries counted, in
  /// the order the month lists them.
  late final Map<String, _Seen> spending = () {
    final found = <String, _Seen>{};
    for (final e in _month) {
      if (e.type != EntryType.expense || e.merchant.isEmpty) continue;
      if (!_counts(e)) continue;
      (found[e.merchant] ??= _Seen(0, 0))
        ..count += 1
        ..sum += e.spending;
    }
    return found;
  }();
}
