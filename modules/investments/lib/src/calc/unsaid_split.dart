import 'package:core/time/utc_days.dart' show dayOf;
import 'package:domain/investments.dart' show PricedSplit;
import 'package:ledger_entries/model.dart';

import 'past_splits.dart' show tellsOfChange;

// A company that changes its par value cuts its shares up as an ETF's split
// does, but not every one is in a list the app carries. The prices tell of
// it; whether the shares written are those before it only the person knows,
// so it is asked and nothing is worked out of it.

/// A split to ask about: what one share became and on which day, and whether
/// every share from before it is 過往投資.
typedef UnsaidSplit = ({DateTime day, int into, bool past});

/// The first of [splits], read off the [closes] of a stock, that its
/// [trades] neither say nor have taken in; null when there is none to ask
/// about. A buy from before one, at about the close of its own day, is of
/// a share not yet cut up; one written as what it became is at a part of
/// it, and one of a day without a close tells neither.
UnsaidSplit? unsaidSplit(
  Iterable<(DateTime, double)> closes,
  Iterable<PricedSplit> splits,
  Iterable<Entry> trades,
) {
  if (splits.isEmpty) return null;
  final closed = {for (final (day, close) in closes) day: close};
  for (final (:day, :into) in splits) {
    if (trades.any((e) => tellsOfChange(e, day))) continue;
    final before = [
      for (final e in trades)
        if (e.date.isBefore(day)) e,
    ];
    if (before.any((e) => _whole(e, closed[dayOf(e.date)]))) {
      return (day: day, into: into, past: before.every((e) => e.isPast));
    }
  }
  return null;
}

/// How far the price of a buy may be from its day's close: a share moves a
/// tenth a day, and a share cut up is at half of it at most.
const _within = 1.25;

/// Whether [e] is a buy at about [close], that of its own day.
bool _whole(Entry e, double? close) {
  if (e.type != EntryType.buy || e.isUndated) return false;
  if (close == null || close <= 0 || e.shares <= 0) return false;
  final price = e.amount / e.shares;
  return price * _within >= close && price <= close * _within;
}
