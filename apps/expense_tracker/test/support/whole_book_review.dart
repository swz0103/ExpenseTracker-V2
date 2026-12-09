import 'package:expense_tracker/src/core/ledger/journal/book_mapping.dart';
import 'package:expense_tracker/src/core/ledger/journal/review.dart';
import 'package:expense_tracker/src/core/ledger/models/models.dart';

/// Every record of [entries] in an old shape, in the order kept, each
/// reason once: read off each record as the journal maps it, and off the
/// trades the holdings leave out ([leftOut], `HoldingRepository`). The
/// whole-book reading `ReviewIndex` keeps change by change, and the
/// oracle it is held to (review 116, R116-5: no library reads it now).
List<NeedsReview> recordsNeedingReview({
  required List<Entry> entries,
  required Iterable<Account> accounts,
  required Iterable<Category> categories,
  List<String> leftOut = const [],
}) {
  final mapping = BookMapping(accounts: accounts, categories: categories);
  final out = {for (final id in leftOut) id};
  return [
    for (final (i, e) in entries.indexed) ...[
      for (final shape in mapping.map(e, i).shapes) reviewOf(shape, e.id),
      if (out.contains(e.id)) Oversold(e.id),
    ],
  ];
}
