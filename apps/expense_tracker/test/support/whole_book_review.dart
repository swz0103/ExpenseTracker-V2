import 'package:expense_tracker/src/core/ledger/review/old_shapes.dart';
import 'package:expense_tracker/src/core/ledger/review/review.dart';
import 'package:expense_tracker/src/core/ledger/models/models.dart';

/// Every record of [entries] in an old shape, in the order kept, each
/// reason once: read off each record ([OldShapes]), and off the
/// trades the holdings leave out ([leftOut], `HoldingRepository`). The
/// whole-book reading `ReviewIndex` keeps change by change, and the
/// oracle it is held to (review 116, R116-5: no library reads it now).
List<NeedsReview> recordsNeedingReview({
  required List<Entry> entries,
  required Iterable<Account> accounts,
  required Iterable<Category> categories,
  List<String> leftOut = const [],
}) {
  final shapes = OldShapes(accounts: accounts, categories: categories);
  final out = {for (final id in leftOut) id};
  return [
    for (final e in entries) ...[
      for (final shape in shapes.of(e)) reviewOf(shape, e.id),
      if (out.contains(e.id)) Oversold(e.id),
    ],
  ];
}
