/// What the book step of D153 put right by itself in a record of an old
/// shape, kept so the person can see it and check it.
enum AutoFixKind {
  /// Foreign spending or income given its worth at home at that day's
  /// rate (JRN-01).
  home,

  /// A transfer across currencies given what arrived at that day's rate
  /// (JRN-02).
  received,

  /// A transfer's fee paid in a foreign currency taken out of it and kept
  /// as spending of its own, worth at home at that day's rate (JRN-05):
  /// [AutoFix.made] is the spending.
  fee,

  /// A record naming an account the book does not keep moved to the
  /// archived account kept for such records (JRN-09).
  moved,
}

/// One record put right by the book step of D153.
final class AutoFix {
  const AutoFix({
    required this.entry,
    required this.kind,
    required this.on,
    this.made,
  });

  /// The id of the record changed.
  final String entry;

  final AutoFixKind kind;

  /// The day the book was put right, from which it is shown for a while.
  final DateTime on;

  /// The id of a record made beside it, the fee's spending of [AutoFixKind.fee].
  final String? made;

  @override
  bool operator ==(Object other) =>
      other is AutoFix &&
      other.entry == entry &&
      other.kind == kind &&
      other.on == on &&
      other.made == made;

  @override
  int get hashCode => Object.hash(entry, kind, on, made);

  @override
  String toString() => 'AutoFix(${kind.name} $entry)';
}

/// The id of the archived account kept for records naming an account the
/// book does not keep (JRN-09, D153).
const missingAccountId = 'missing-accounts';

/// How long a record put right by itself is shown for the person to check.
const autoFixShownDays = 30;
