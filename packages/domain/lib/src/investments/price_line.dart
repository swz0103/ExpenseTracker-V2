import 'dart:collection';

/// A holding's daily closes, for its chart: what the exchanges answered,
/// kept on the phone once read. The preview has none. `onPartial` is
/// given the line as it fills, the kept part first.
abstract interface class PriceHistory {
  Future<PriceLine> history(
    String code,
    DateTime from, {
    void Function(PriceLine closes)? onPartial,
  });
}

/// A chart's line, oldest first: daily closes and, for a month whose days
/// are not yet read, one point at the month's start, its weighted average
/// price from TWSE's year report ([averages]). Such a point is drawn
/// and read as the month's 均價, never as a day's close.
final class PriceLine extends UnmodifiableListView<(DateTime, double)> {
  PriceLine(super.source, {this.averages = const {}, this.splits = const []});

  /// No line at all.
  static final none = PriceLine(const []);

  /// The days of the points that are a month's average, not a close.
  final Set<DateTime> averages;

  /// The splits [splitAdjusted] read off the prices alone, the book saying
  /// none, oldest first: a guess, to be asked about and never booked by
  /// itself. Shares put together are left out, as a capital reduction
  /// looks the same.
  final List<PricedSplit> splits;
}

/// A split the prices tell of: one share became [into] on [day], the first
/// traded in the new ones.
typedef PricedSplit = ({DateTime day, int into});

/// [line] in the shares of its last day: every close before a split, a
/// reverse split or a capital reduction divided by how many shares one
/// became, so the line shows how the holding moved and not that its
/// shares were cut up (0050, split into four in June 2025, read
/// as −51% to someone up 74%).
///
/// The exchanges' closes do not say it. [booked] says how many times the
/// book multiplied the shares after the first day up to the second (1 for
/// none); a jump near that is it. Without, a jump no day's trading makes,
/// near a whole number of shares for one or one for a whole number, is
/// read as a split.
///
/// A month's average holds closes from both sides of a split, so a line
/// that jumps at one starts after it, until that month's days are read.
PriceLine splitAdjusted(
  PriceLine line, {
  double Function(DateTime after, DateTime to)? booked,
}) {
  if (line.length < 2) return line;
  bool average(int i) => line.averages.contains(line[i].$1);
  var start = 0;
  for (var i = 1; i < line.length; i++) {
    if ((average(i - 1) || average(i)) &&
        _jumped(line[i - 1].$2, line[i].$2, _splitJump)) {
      start = i;
    }
  }
  var by = 1.0;
  final points = <(DateTime, double)>[];
  final splits = <PricedSplit>[];
  for (var i = line.length - 1; i >= start; i--) {
    final (day, close) = line[i];
    if (i < line.length - 1 && !average(i) && !average(i + 1)) {
      final (next, after) = line[i + 1];
      final said = booked?.call(day, next) ?? 1;
      final became = _multiplied(close, after, said);
      by *= became;
      if (became > 1 && became != said) {
        splits.add((day: next, into: became.round()));
      }
    }
    points.add((day, by == 1 ? close : close / by));
  }
  return PriceLine(
    points.reversed.toList(),
    averages: line.averages,
    splits: splits.reversed.toList(),
  );
}

/// The least a close moves by over one day for it to be read as a split
/// with none booked: no share halves in a day of trading.
const _splitJump = 1.5;

/// The most a share of the Taiwanese exchanges moves in a day (漲跌幅
/// 10%), with a little for rounding: beyond it, a booked change of the
/// shares is looked for.
const _dayJump = 1.11;

/// How far a jump may be from a whole number of shares and still be the
/// split and that day's trading.
const _splitSlack = 1.15;

bool _jumped(double before, double after, double by) =>
    before > 0 && after > 0 && (before / after > by || after / before > by);

/// How many shares one became between a close of [before] and the next of
/// [after]: [booked] when the jump is near it, else the whole number near
/// it; 1 for none.
double _multiplied(double before, double after, double booked) {
  bool near(double by) => !_jumped(before / after, by, _splitSlack);
  if (!_jumped(before, after, _dayJump)) return 1;
  if (booked != 1 && near(booked)) return booked;
  if (!_jumped(before, after, _splitJump)) return 1;
  final ratio = before / after;
  final whole = ratio > 1
      ? ratio.roundToDouble()
      : 1 / (after / before).roundToDouble();
  return near(whole) ? whole : 1;
}
