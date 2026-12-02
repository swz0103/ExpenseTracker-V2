import '../models/models.dart';

/// One account's changes in date order with the balance up to each of
/// them, so a balance on any day is one search. A purchase in instalments
/// is a change on each day one of its statements closes.
final class RunningBalance {
  /// Each change's day, as microseconds since the epoch, in order.
  final days = <int>[];
  final totals = <int>[];

  /// Each change's day and amount from [first] to [last], both days
  /// included, in order: found by a search, not a pass over every change.
  Iterable<(DateTime, int)> changesIn(DateTime first, DateTime last) sync* {
    final from = _firstAtOrAfter(first.microsecondsSinceEpoch);
    final to = _firstAtOrAfter(last.microsecondsSinceEpoch + 1);
    for (var i = from; i < to; i++) {
      yield (
        DateTime.fromMicrosecondsSinceEpoch(days[i], isUtc: true),
        totals[i] - (i == 0 ? 0 : totals[i - 1]),
      );
    }
  }

  /// Adds a change of [change] on [day] (microseconds), after those
  /// already on that day, and returns what takes it away again.
  void Function() add(int day, int change) {
    final at = _firstAtOrAfter(day + 1);
    days.insert(at, day);
    totals.insert(at, (at == 0 ? 0 : totals[at - 1]) + change);
    _shift(at + 1, change);
    return () {
      days.removeAt(at);
      totals.removeAt(at);
      _shift(at, -change);
    };
  }

  /// Takes away a change of [change] on [day] (microseconds), the last of
  /// that day's, and returns what puts it back; null when that day has
  /// none.
  void Function()? take(int day, int change) {
    final first = _firstAtOrAfter(day);
    for (var at = _firstAtOrAfter(day + 1) - 1; at >= first; at--) {
      if (totals[at] - (at == 0 ? 0 : totals[at - 1]) != change) continue;
      days.removeAt(at);
      totals.removeAt(at);
      _shift(at, -change);
      return () {
        days.insert(at, day);
        totals.insert(at, (at == 0 ? 0 : totals[at - 1]) + change);
        _shift(at + 1, change);
      };
    }
    return null;
  }

  /// Adds [change] to every total from [from] on.
  void _shift(int from, int change) {
    if (change == 0) return;
    for (var i = from; i < totals.length; i++) {
      totals[i] += change;
    }
  }

  /// The place of the first change on or after [day] (microseconds).
  int _firstAtOrAfter(int day) {
    var low = 0;
    var high = days.length;
    while (low < high) {
      final middle = (low + high) >> 1;
      if (days[middle] < day) {
        low = middle + 1;
      } else {
        high = middle;
      }
    }
    return low;
  }

  /// The change of the entries that count on [day] ([countsOn]): those
  /// on or before it, so a balance as of today leaves 預定 entries out
  /// until their day (D25).
  int until(DateTime day) {
    var low = 0;
    var high = days.length;
    while (low < high) {
      final middle = (low + high) >> 1;
      final at = DateTime.fromMicrosecondsSinceEpoch(days[middle], isUtc: true);
      if (!countsOn(at, day)) {
        high = middle;
      } else {
        low = middle + 1;
      }
    }
    return low == 0 ? 0 : totals[low - 1];
  }
}
