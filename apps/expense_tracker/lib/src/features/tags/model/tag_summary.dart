import '../../../core/ledger/ledger.dart';

/// A tag seen as a project, such as a trip or a renovation: when it ran
/// (its first and last entry), what was spent and by which category.
final class TagSummary {
  const TagSummary({
    required this.tag,
    required this.from,
    required this.to,
    required this.spent,
    required this.income,
    required this.byCategory,
    required this.entries,
  });

  final String tag;

  /// The days of its first and last entry.
  final DateTime from;
  final DateTime to;
  final int spent;
  final int income;

  /// Spending by category, largest first.
  final List<(String, int)> byCategory;

  /// Its entries, newest first.
  final List<Entry> entries;

  /// Days from the first entry to the last, both counted.
  int get days => to.difference(from).inDays + 1;

  /// Spending a day over [days].
  int get perDay => spent ~/ days;

  /// Whether it brought money in and spent none, such as a side job's:
  /// its square then shows the income, not 0.
  bool get earnedOnly => spent == 0 && income > 0;
}

/// [tag] as a project on [today]; null when no entry carries it. Its
/// days are of its entries that are not refunds, its sums of all, of
/// those that count today ([countsOn]): a
/// 預定 one joins them on its day (D71), and stands in
/// [TagSummary.entries] from the start. With only 預定 entries, it runs
/// over their days and nothing is spent yet. Worked out once per list
/// [NameService.tagged] keeps, a change of the entries or the day: not a
/// pass over the book on every build (review 86, R86-3); its sums put
/// together from each month's ([NameService.tagProject]), so a save sums
/// its month again, not every entry of the tag (review 152 R152-3).
TagSummary? tagSummaryOf(NameService reports, String tag, DateTime today) {
  final entries = reports.tagged(tag);
  if (entries.isEmpty) return null;
  return _kept[entries] ??= _summary(tag, entries, reports, today)!;
}

/// Each summary, by the kept list it sums.
final _kept = Expando<TagSummary>('tagSummary');

TagSummary? _summary(
  String tag,
  List<Entry> entries,
  NameService reports,
  DateTime today,
) {
  // Exception to as-of-today: the list holds every entry carrying the
  // tag, 預定 ones marked; the sums take only those that count.
  final project = reports.tagProject(tag, today);
  if (project == null) return null;
  return TagSummary(
    tag: tag,
    from: project.from,
    to: project.to,
    spent: project.spent,
    income: project.income,
    byCategory: [...project.byCategory]..sort((a, b) => b.$2.compareTo(a.$2)),
    entries: entries,
  );
}
