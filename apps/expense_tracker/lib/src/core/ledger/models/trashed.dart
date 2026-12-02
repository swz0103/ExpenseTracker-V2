import 'package:ledger_entries/model.dart' show Entry;

/// An entry deleted on [on], kept for a while to be restored.
final class Trashed {
  const Trashed(this.entry, this.on, {this.order, this.letGo, this.spentOn});

  final Entry entry;
  final DateTime on;

  /// Where the entry stood in the order written, for it to come back to
  /// (D75); null when not known, and it comes back last.
  final int? order;

  /// The day of its recurring item the entry settled when it was deleted,
  /// which the deletion let go; null when it settled none, or when it was
  /// deleted before this was kept. Putting the entry back takes that day
  /// off the let-go days again, and no other.
  final DateTime? letGo;

  /// For a refund, the day of its spending when the refund was deleted;
  /// null for anything else, or when it was deleted before this was kept.
  /// A refund already dated before it then may come back as it was
  /// (review 65 #1); one the spending has since moved past may not
  /// (review 68 #1).
  final DateTime? spentOn;
}
