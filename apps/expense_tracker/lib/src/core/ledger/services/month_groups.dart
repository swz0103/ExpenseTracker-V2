import '../models/models.dart';

// What [MonthTallies] groups and sums a month at a time, kept with the
// month's list, and puts together for the months asked of it (review 152
// R152-2, R152-3).

/// The ways entries are alike that 記一筆 offers to start from.
enum Alike {
  /// Spending of the same category, merchant and account: not a refund,
  /// a split, instalments or a home's share.
  spending,

  /// Income of the same category, merchant and account, refunds left out
  /// as [spending] leaves its kind out.
  income,

  /// Transfers between the same two accounts of the same amount.
  transfers;

  /// What [e] is alike others by under this kind; null leaves it out.
  /// Read from [e]'s fields, no date; a transfer's amount.
  static (Alike, Object)? keyOf(Entry e) => switch (e.type) {
    EntryType.expense || EntryType.income
        when e.refundOf != null ||
            e.parts.isNotEmpty ||
            e.installments > 1 ||
            e.home != null =>
      null,
    EntryType.expense => (spending, (e.category, e.merchant, e.account)),
    EntryType.income => (income, (e.category, e.merchant, e.account)),
    EntryType.transfer => switch (e.to) {
      final to? => (transfers, (e.account, to, e.amount)),
      null => null,
    },
    _ => null,
  };
}

/// Entries found alike: how many, the latest (of the latest day, the last
/// written) and where the first of them was written.
final class AlikeGroup {
  AlikeGroup(this._latest, this._day, this._place) : _first = _place;

  var _count = 1;
  Entry _latest;
  DateTime _day;
  int _place;
  int _first;

  /// How many are alike.
  int get count => _count;

  /// The latest: of the latest day, the last written.
  Entry get latest => _latest;

  /// Where the first of them stands in the order written.
  int get first => _first;

  /// Notes [e] too, of [day], at [place].
  void add(Entry e, DateTime day, int place) {
    _count++;
    _later(e, day, place);
    if (place < _first) _first = place;
  }

  void _later(Entry e, DateTime day, int place) {
    if (day.isAfter(_day) || (day == _day && place > _place)) {
      _latest = e;
      _day = day;
      _place = place;
    }
  }

  /// Takes [other]'s in as well.
  void join(AlikeGroup other) {
    _count += other._count;
    _later(other._latest, other._day, other._place);
    if (other._first < _first) _first = other._first;
  }

  /// A copy, to join others into.
  AlikeGroup copy() => AlikeGroup(_latest, _day, _place)
    .._count = _count
    .._first = _first;
}

/// A tag's entries seen as a project, of a run of them in the order kept
/// (newest first): the first and the last, of all, of those that count
/// and of those that count and are not refunds; what those that count
/// spent and earned, and spent by category in the order first met.
final class TagSums {
  /// The sums of [tagged], newest first, of those [counts] takes.
  TagSums.of(List<Entry> tagged, bool Function(Entry e) counts)
    : first = tagged.first,
      last = tagged.last {
    for (final e in tagged) {
      if (!counts(e)) continue;
      firstCounted ??= e;
      lastCounted = e;
      if (!e.isRefund) {
        firstBought ??= e;
        lastBought = e;
      }
      spent += e.spending;
      income += e.earning;
      for (final (name, value) in e.spendingParts) {
        byCategory[name] = (byCategory[name] ?? 0) + value;
      }
    }
  }

  TagSums._copy(TagSums of)
    : first = of.first,
      last = of.last,
      firstCounted = of.firstCounted,
      lastCounted = of.lastCounted,
      firstBought = of.firstBought,
      lastBought = of.lastBought,
      spent = of.spent,
      income = of.income,
      byCategory = {...of.byCategory};

  Entry first;
  Entry last;
  Entry? firstCounted;
  Entry? lastCounted;
  Entry? firstBought;
  Entry? lastBought;
  var spent = 0;
  var income = 0;
  Map<String, int> byCategory = {};

  /// A copy, to join others into.
  TagSums copy() => TagSums._copy(this);

  /// Takes in [older], the run that follows this one.
  void join(TagSums older) {
    last = older.last;
    firstCounted ??= older.firstCounted;
    lastCounted = older.lastCounted ?? lastCounted;
    firstBought ??= older.firstBought;
    lastBought = older.lastBought ?? lastBought;
    spent += older.spent;
    income += older.income;
    for (final MapEntry(:key, :value) in older.byCategory.entries) {
      byCategory[key] = (byCategory[key] ?? 0) + value;
    }
  }
}
