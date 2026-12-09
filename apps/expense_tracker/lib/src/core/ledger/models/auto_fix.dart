// Exception to ledger words: the archived account book step 9 makes is
// written as data, with its name (missingAccountName), as a new book's
// first accounts are.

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
  /// archived account kept for such records (JRN-09): [AutoFix.from] is
  /// the account it named.
  moved,
}

/// What tells one fix from another, seen or not ([AutoFix.key]).
typedef AutoFixKey = ({
  String entry,
  AutoFixKind kind,
  DateTime on,
  String? made,
  String? from,
});

/// One record put right by the book step of D153.
final class AutoFix {
  const AutoFix({
    required this.entry,
    required this.kind,
    required this.on,
    this.made,
    this.from,
    this.seen = false,
  });

  /// The id of the record changed.
  final String entry;

  final AutoFixKind kind;

  /// The day the book was put right, from which it is shown for a while.
  final DateTime on;

  /// The id of a record made beside it, the fee's spending of [AutoFixKind.fee].
  final String? made;

  /// The id of the account a record of [AutoFixKind.moved] named before
  /// it was moved; null when not known (moved before it was kept, R112-3).
  final String? from;

  /// Whether the person said 看過了 of it on 待檢查紀錄 (D161): kept with
  /// the fix, so it holds for this fix only. A fix made later, of the same
  /// record or another, is not seen until the person says so again.
  final bool seen;

  /// This fix, seen (D161).
  AutoFix get asSeen => AutoFix(
    entry: entry,
    kind: kind,
    on: on,
    made: made,
    from: from,
    seen: true,
  );

  /// What makes this fix the one it is, seen or not ([sameFix]): kept in
  /// a set, a fix is found among many at once (review 117, R117-1).
  AutoFixKey get key =>
      (entry: entry, kind: kind, on: on, made: made, from: from);

  /// Whether [other] is the same fix, seen or not: what 看過了 is kept
  /// against in the book's row of fixes.
  bool sameFix(AutoFix other) => other.key == key;

  @override
  bool operator ==(Object other) =>
      other is AutoFix && sameFix(other) && other.seen == seen;

  @override
  int get hashCode => Object.hash(key, seen);

  @override
  String toString() => 'AutoFix(${kind.name} $entry)';
}

/// The id of the archived account kept for records naming an account the
/// book does not keep (JRN-09, D153).
const missingAccountId = 'missing-accounts';

/// The name of the archived account of [missingAccountId], written into
/// the book as data with the account; 待檢查紀錄 names it by this too.
const missingAccountName = '找不到的帳戶';

/// How long a record put right by itself is shown for the person to check.
const autoFixShownDays = 30;
