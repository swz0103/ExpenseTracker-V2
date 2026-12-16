import 'package:ledger_entries/model.dart';

import 'import_lines.dart' show sameEntryKey;

/// The book's entries by month and by what makes two entries the same
/// for an import's duplicate check ([sameEntryKey]): each month's made
/// once, when a line of it is first looked for, so a file's lines are
/// matched with one key a book entry and one a look (review 155, R155-5),
/// not one a book entry a line.
///
/// Of a month, the entries the same as a key are in the order [inMonth]
/// hands them: walking them is walking the month and passing over every
/// entry not the same, so whatever a caller picks among them (the first
/// not yet claimed, the last so marked) it picks as the month's walk did.
/// The book is read as it is when a month is first looked in: an import
/// reads one book, unchanged while it reads.
final class SameEntries {
  SameEntries(this.inMonth);

  /// The book's entries of a month (`ImportBook.inMonth`).
  final List<Entry> Function(int year, int month) inMonth;

  final _months = <(int, int), Map<Object, List<Entry>>>{};

  /// The entries of [day]'s month the same as [key] (a [sameEntryKey]
  /// dated in that month), in [inMonth] order.
  List<Entry> of(DateTime day, Object key) =>
      (_months[(day.year, day.month)] ??= _index(day))[key] ?? const [];

  Map<Object, List<Entry>> _index(DateTime day) {
    final index = <Object, List<Entry>>{};
    // Exception to as-of-today: a duplicate check looks at every entry
    // written.
    for (final e in inMonth(day.year, day.month)) {
      (index[sameEntryKey(e)] ??= []).add(e);
    }
    return index;
  }
}
