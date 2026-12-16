import 'package:ledger_entries/rules.dart' show RecordIssue;

import '../../diagnostics/app_fault.dart';

/// What went wrong with a change of the ledger, for the screens to tell:
/// a change refused, or one the data source could not keep. Every case
/// the ledger can report is one of these, so a screen that tells them all
/// apart can be checked by the compiler.
sealed class LedgerProblem implements AppFault {
  const LedgerProblem();
}

/// A record the ledger's write rules refuse (package ledger_entries):
/// [issues] say why, the errors of each record refused in turn. Every
/// command that writes throws it before it changes anything, whoever
/// calls it: a form, an import, a booking; undo and the trash, with no
/// form to answer, tell it through the ledger's problem instead.
final class RecordRefused extends LedgerProblem {
  RecordRefused(Iterable<RecordIssue> issues)
    : issues = List.unmodifiable(issues) {
    if (this.issues.isEmpty) throw ArgumentError.value(issues, 'issues');
  }

  final List<RecordIssue> issues;

  /// The reason to tell first.
  RecordIssue get first => issues.first;

  @override
  // Exception to error data: each issue says its type alone
  // (RecordIssue.toString).
  String toString() => 'RecordRefused(${issues.join(', ')})';
}

/// A category was not added or renamed: its name is empty, taken, or one
/// the ledger keeps for itself.
final class NameTaken extends LedgerProblem {
  const NameTaken();

  @override
  String toString() => 'NameTaken';
}

/// A change made on screen could not be kept by the data source; the book
/// is read back as it was kept.
final class KeepFailed extends LedgerProblem implements CarriedFault {
  const KeepFailed(this.cause);

  /// What the data source threw.
  @override
  final Object cause;

  @override
  String toString() => 'KeepFailed($cause)';
}

/// An undo could not put back [count] entries: they were emptied from
/// the trash since, so they are gone for good (review 65 #3).
/// Told with it, in one note, any [also] that kept others of the same
/// undo out (review 68 #2): a refusal, or a [StayedInTrash].
final class GoneForGood extends LedgerProblem {
  GoneForGood(this.count, {this.also});

  /// How many entries are gone.
  final int count;

  /// What else the same undo was told, after these were found gone.
  final LedgerProblem? also;

  @override
  // Exception to error data: a count and an app fault, whose own words
  // the rule reads where it is declared.
  String toString() => 'GoneForGood($count${also == null ? '' : ', $also'})';
}

/// An undo put back only part of what was deleted, or none of it: [count]
/// entries stay in the trash, because something stands in their way that
/// the person decides on there, one by one (D78): an account closed since,
/// or a refund's purchase not in the book.
final class StayedInTrash extends LedgerProblem {
  StayedInTrash(this.count);

  /// How many entries stayed.
  final int count;

  @override
  String toString() => 'StayedInTrash($count)';
}

/// An undo of an import left [count] of its entries in the book: each
/// was changed since, or a refund the book keeps names it as its
/// purchase, so taking it away would lose that change or leave the refund
/// without what it refunds.
/// With [marks], the purchases it marked as booked from a line that stay
/// marked, changed since (review 94, R94-3).
final class StayedInBook extends LedgerProblem {
  StayedInBook(this.count, {this.marks = 0});

  /// How many entries stayed.
  final int count;

  /// How many purchases stayed marked 改記支出.
  final int marks;

  @override
  String toString() => 'StayedInBook($count, marks: $marks)';
}

/// After a change could not be kept, the book could not be read back
/// either; what the screens show may differ from what is kept.
final class ReloadFailed extends LedgerProblem implements CarriedFault {
  const ReloadFailed(this.cause);

  /// What the data source threw.
  @override
  final Object cause;

  @override
  String toString() => 'ReloadFailed($cause)';
}
