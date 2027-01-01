import 'package:core/foundation_values.dart';

/// One month's figure in a year report: its weighted average price, the
/// one price TWSE's year report gives per month (it has no close).
final class MonthFigure {
  const MonthFigure(this.year, this.month, this.decimalPrice);

  final int year;
  final int month;
  final String decimalPrice;

  @override
  bool operator ==(Object other) =>
      other is MonthFigure &&
      other.year == year &&
      other.month == month &&
      other.decimalPrice == decimalPrice;

  @override
  int get hashCode => Object.hash(year, month, decimalPrice);

  @override
  String toString() => 'MonthFigure($year-$month, $decimalPrice)';
}

/// One trading day's close in a month report.
final class DayClose {
  const DayClose(this.date, this.decimalPrice);

  final BusinessDate date;

  /// The close as the exchange writes it, such as `2330.00`.
  final String decimalPrice;
}

/// One day's closing price from TWSE or TPEx.
final class StockClose {
  const StockClose({
    required this.symbol,
    required this.decimalPrice,
    required this.asOf,
    required this.fetchedAt,
    this.name,
    this.decimalChange,
  });

  final String symbol;

  /// The listed name, such as 台積電; null when the snapshot has none.
  final String? name;

  /// The change from the close before, signed, as published, such as
  /// `-1.50`; null when not given.
  final String? decimalChange;

  /// Exact positive NT$ price per share, as published; never a double.
  final String decimalPrice;
  final BusinessDate asOf;
  final UtcInstant fetchedAt;
}
