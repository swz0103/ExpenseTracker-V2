import 'package:ledger_entries/rules.dart';

import '../../models/models.dart';
import '../write_batch.dart' show Collection;
import 'book_settings_json.dart';
import 'capture_json.dart';
import 'category_refs.dart';
import 'goal_json.dart';
import 'record_json.dart';
import 'recurring_json.dart';

/// Reads [row], a record of [collection] as a backup carries it, brought
/// up to this version: a [FormatException] when it cannot be read, or
/// when [shapeIssues] finds it wrong.
void checkRecord(String collection, Map<String, Object?> row) {
  // Out of context, a category's id is as good as its name.
  final refs = CategoryRefs();
  final issues = shapeIssues(switch (Collection.values
      .asNameMap()[collection]) {
    Collection.account => (accountFromJson(row), loanTermsFromJson(row)),
    Collection.category => categoryFromJson(row, refs),
    Collection.entry => entryFromJson(row, refs),
    Collection.budget => budgetFromJson(row, refs),
    Collection.recurring => recurringFromJson(row, refs),
    Collection.trash => trashedFromJson(row, refs),
    Collection.goal => goalFromJson(row),
    Collection.capture => captureFromJson(row),
    // The book's settings: no shape beyond their fields.
    _ when collection == settingShelf => brokerSettingsFromJson(row),
    _ => throw FormatException('Unknown collection $collection'),
  });
  if (shapeProblem(issues) case final problem?) {
    throw FormatException(problem);
  }
}

/// What [issues] found wrong with a record's shape, in the program's
/// words, as restoring a backup refuses it and opening the book sets it
/// aside: one wording for both. Null when nothing is.
String? shapeProblem(List<RecordIssue> issues) =>
    issues.isEmpty ? null : issues.join(', ');

/// What is wrong with [record], read back from elsewhere such as a
/// backup, or as the book opens, that no version of the app would have
/// written and the ledger could not work with: a recurring item every 0
/// months or on day 40, a card closing on day 0, a negative amount,
/// limit or loan rate, an amount or shares beyond the most kept, a sale of fewer than
/// no shares, a transfer to nowhere. The shape rules of package
/// ledger_entries; an old record a newer write rule would refuse, such as
/// an amount of nothing, still reads. None for a record of another kind.
List<RecordIssue> shapeIssues(Object record) => switch (record) {
  // The schedule a card kept before is checked as it is read.
  (Account a, LoanTerms? loan) => accountShapeIssues(
    closingDay: a.closingDay,
    dueDay: a.dueDay,
    limit: a.limit,
    opening: a.opening,
    loanRate: loan?.rate,
  ),
  Entry e => entryShapeIssues(e),
  Trashed t => entryShapeIssues(t.entry),
  Budget b => budgetIssues(limit: b.limit, warning: b.warning),
  Recurring r => recurringShapeIssues(
    amount: r.amount,
    every: r.every,
    day: r.day,
  ),
  Goal g => goalShapeIssues(g),
  Capture c => captureIssues(c),
  _ => const [],
};
