import '../calc/report.dart';

/// A category as the report draws it: its [name], the key of its [icon]
/// and its [color] (ARGB).
final class ReportCategory {
  const ReportCategory(this.name, this.icon, this.color);

  final String name;
  final String icon;
  final int color;
}

/// What the report's page reads of the book besides a report's sums
/// ([ReportSource]): whether the book has changed, where it starts, its
/// tags and holdings, a month's totals for 更多 and a category's look.
/// The day and whether amounts are hidden are the page's `BookView`'s
/// (review 101, R101-7). The app implements it over its ledger, as it
/// does the loans module's reads.
abstract interface class ReportReads implements ReportSource {
  /// Moves on whenever the book's data changes: a report kept for a
  /// period is good while it stays.
  int get revision;

  /// The day of the earliest entry, or today in an empty book.
  DateTime get firstDay;

  /// Each tag with how many entries carry it and what they spent, as of
  /// today.
  List<(String, int, int)> get tagStats;

  /// Whether the book holds stocks, so net worth over time counts their
  /// past prices.
  bool get hasHoldings;

  /// Income and spending in the month of [year] and [month], as of today.
  (int, int) monthTotals(int year, int month);

  /// The category [name] as the report draws it.
  ReportCategory category(String name);
}
