import 'dart:collection';

/// A holding's daily closes, for its chart: what the exchanges answered,
/// kept on the phone once read. The preview has none. `onPartial` is
/// given the line as it fills, the kept part first (D137).
abstract interface class PriceHistory {
  Future<PriceLine> history(
    String code,
    DateTime from, {
    void Function(PriceLine closes)? onPartial,
  });
}

/// A chart's line, oldest first: daily closes and, for a month whose days
/// are not yet read, one point at the month's start, its weighted average
/// price from TWSE's year report ([averages]; D137). Such a point is drawn
/// and read as the month's 均價, never as a day's close.
final class PriceLine extends UnmodifiableListView<(DateTime, double)> {
  PriceLine(super.source, {this.averages = const {}});

  /// No line at all.
  static final none = PriceLine(const []);

  /// The days of the points that are a month's average, not a close.
  final Set<DateTime> averages;
}
