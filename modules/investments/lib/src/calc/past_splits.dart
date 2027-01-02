import 'dart:math' as math;

import 'package:core/foundation_values.dart' show BusinessDate;
import 'package:domain/investments.dart' show StockSplit, taiwanSplitsOf;
import 'package:ledger_entries/model.dart';

// Shares bought long ago are written as they were bought: 100 at 180. What
// a split made of them since is worked out here and kept beside them, as
// 分割 is for any trade, so they stand in today's shares at the same cost.

/// What the id of a split kept for past trades begins with.
const _kept = 'past-split-';

/// Whether [e] is a split [splitsKept] worked out, not one written by hand.
bool isKeptSplit(Entry e) => e.id.startsWith(_kept);

/// The splits known of [code] that past [trades] of it have been through,
/// oldest first.
List<StockSplit> splitsSince(
  String code,
  Iterable<Entry> trades, {
  required DateTime today,
}) => [
  for (final split in taiwanSplitsOf(code, until: today))
    if (trades.any(
      (e) => e.isPast && !isKeptSplit(e) && e.date.isBefore(split.day),
    ))
      split,
];

/// The splits to keep beside the past trades of [code], given all the
/// book's [trades] of it: for each split known they have been through,
/// the shares it added (or took) of those held then, less what the book
/// says of it already, as a trade's 分割. None when none is missing.
///
/// A change of par value is left out where the book has past trades from
/// before it ([standing], as it is before this change) and none kept for
/// them: written by a version that did not know of it, they may be in the
/// new shares already, which only the person can say.
List<Entry> splitsKept(
  String code,
  Iterable<Entry> trades, {
  required DateTime today,
  Iterable<Entry> standing = const [],
}) {
  final written = [
    for (final e in trades)
      if (!isKeptSplit(e)) e,
  ];
  final kept = <Entry>[];
  for (final split in splitsSince(code, written, today: today)) {
    if (split.parChange && _stoodWithout(split, standing)) continue;
    var held = 0;
    var booked = 0;
    for (final e in written.followedBy(kept)) {
      final moved = _moved(e);
      if (!isKeptSplit(e) && tellsOfChange(e, split.day)) {
        booked += moved;
      } else if (e.date.isBefore(split.day)) {
        held += moved;
      }
    }
    if (held <= 0) continue;
    final missing = split.after(held) - held - booked;
    final joins = split.to < split.from;
    if (joins ? missing >= 0 : missing <= 0) continue;
    kept.add(
      Entry(
        id: _idOf(split),
        // Before the day it trades again, whose trades are in the new
        // shares; nothing is traded in the days just before.
        date: split.day.subtract(const Duration(days: 1)),
        type: EntryType.dividend,
        amount: 0,
        account: pastInvestmentsId,
        category: dividendCategory,
        holding: code,
        shares: missing,
        split: !joins,
      ),
    );
  }
  return kept;
}

/// The id of the entry kept for [split].
String _idOf(StockSplit split) =>
    '$_kept${split.code}-${BusinessDate.of(split.day)}';

/// Whether [standing] has past trades from before [split] and nothing kept
/// for them.
bool _stoodWithout(StockSplit split, Iterable<Entry> standing) =>
    standing.any((e) => e.isPast && e.date.isBefore(split.day)) &&
    !standing.any((e) => e.id == _idOf(split));

/// The shares [e] adds to those held, or takes when below nothing.
int _moved(Entry e) => switch (e.type) {
  EntryType.buy || EntryType.dividend => e.shares,
  EntryType.sell => -e.shares,
  _ => 0,
};

/// Whether [e] is what the book says of a split on [day]: a change of
/// shares written from just before it to two months after it.
bool tellsOfChange(Entry e, DateTime day) =>
    e.type == EntryType.dividend &&
    e.shares != 0 &&
    !e.date.isBefore(day.subtract(const Duration(days: 10))) &&
    !e.date.isAfter(day.add(const Duration(days: 60)));

/// The day shares of [code] bought on a day not remembered are dated on.
/// They are today's shares, so after the last change of them the book
/// ([trades]) or the exchange tells of; with none, before anything else
/// in the book, which [began] then, so they were there all along.
DateTime undatedDay(
  String code,
  Iterable<Entry> trades, {
  required DateTime today,
  DateTime? began,
}) {
  const day = Duration(days: 1);
  final changes = [
    for (final split in taiwanSplitsOf(code, until: today)) split.day,
    for (final e in trades)
      if (e.type == EntryType.dividend && e.shares != 0) e.date,
  ];
  if (changes.isNotEmpty) {
    final last = changes.reduce((a, b) => a.isAfter(b) ? a : b).add(day);
    return last.isAfter(today) ? today : last;
  }
  final firsts = [
    today,
    ?began,
    for (final e in trades)
      if (!e.isUndated) e.date,
  ];
  return firsts.reduce((a, b) => a.isBefore(b) ? a : b).subtract(day);
}

/// The past shares of a stock still held: what its past [trades] leave, no
/// more than are [held] in all, as a later sale may have taken some.
int pastSharesHeld(Iterable<Entry> trades, int held) =>
    math.max(0, math.min(held, trades.fold(0, (sum, e) => sum + _moved(e))));
