import '../models/models.dart';

import 'package:ledger_accounts/billing.dart';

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

/// [id]'s [RunningBalance] built from [entries], the entries paid from or
/// into it in date order. [effect] is what an entry does to the balance
/// on its day, and [cancelled] what a card's refund cancels of the
/// instalments its purchase is billed, by day.
RunningBalance buildRunning(
  String id,
  Account own,
  List<Entry> entries, {
  required int Function(Entry e) effect,
  required List<(DateTime, int)> Function(Entry e) cancelled,
}) {
  final days = <int>[];
  final changes = <int>[];
  // Instalments, each billed when its statement closes: few, and out of
  // the entries' order, so sorted apart and merged in.
  final steps = <(int, int)>[];
  // Exception to as-of-today: every change is kept on its day; a balance
  // counts those that count on its own ([RunningBalance.until]).
  for (final e in entries) {
    final from = e.account == id;
    final into = e.type == EntryType.transfer && e.to == id;
    if (!from && !into) continue;
    if (e.type == EntryType.expense && e.installments > 1) {
      if (from) {
        for (final (day, share) in own.billingSteps(e)) {
          steps.add((day.microsecondsSinceEpoch, -share));
        }
      }
      continue;
    }
    // A refund cancelling instalments: what it cancels is billed on the
    // days the rule says, apart from the refund itself.
    final cancels = from ? cancelled(e) : const <(DateTime, int)>[];
    if (cancels.isNotEmpty) {
      steps.add((e.date.microsecondsSinceEpoch, e.amount));
      for (final (day, billed) in cancels) {
        steps.add((day.microsecondsSinceEpoch, -billed));
      }
      continue;
    }
    // Anything but an instalment purchase has its full effect at once.
    days.add(e.date.microsecondsSinceEpoch);
    changes.add(effect(e));
  }
  steps.sort((a, b) => a.$1.compareTo(b.$1));
  final running = RunningBalance();
  var total = 0;
  var i = 0;
  var k = 0;
  while (i < days.length || k < steps.length) {
    final int day;
    if (k == steps.length || (i < days.length && days[i] <= steps[k].$1)) {
      day = days[i];
      total += changes[i++];
    } else {
      day = steps[k].$1;
      total += steps[k++].$2;
    }
    running.days.add(day);
    running.totals.add(total);
  }
  return running;
}
