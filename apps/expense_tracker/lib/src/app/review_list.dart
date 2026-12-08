import '../core/ledger/ledger.dart';
import '../core/messages/review_messages.dart';

/// One record 待檢查紀錄 lists: the record, what is wrong in plain words
/// and what the person does about it.
final class ReviewItem {
  const ReviewItem(this.entry, this.problem, this.action);

  final Entry entry;
  final String problem;
  final String action;
}

/// What 待檢查紀錄 lists (D153), read off the whole book as the journal
/// reads it, so put together here with the ledger: the records in an old shape for the
/// person to put right ([toFix]), each shape it has once, and those the
/// book step put right by itself in the last [autoFixShownDays] days, to
/// check ([autoFixed]). A record put right leaves [toFix] (the journal no
/// longer finds its shape); one moved to 找不到的帳戶 stays in it until it
/// is moved elsewhere. Worked out once per change of the records it
/// rests on, as 更多 asks it at every change.
final class ReviewList {
  ReviewList._(this.toFix, this.autoFixed);

  factory ReviewList.of(Ledger ledger) => ledger.remember(
    (ReviewList, ledger.today, ledger.settings.autoFixes),
    () => ReviewList._make(ledger),
    reads: const {Topic.entries, Topic.accounts, Topic.categories},
  );

  factory ReviewList._make(Ledger ledger) {
    final toFix = <ReviewItem>[];
    final listed = <String>{};
    for (final r in ledger.recordsNeedingReview()) {
      final e = ledger.entries.byId(r.record);
      if (e == null) continue;
      toFix.add(
        ReviewItem(
          e,
          ReviewMessages.problemOf(r.shape),
          ReviewMessages.actionOf(r.shape),
        ),
      );
      listed.add(e.id);
    }
    // The account each record moved to 找不到的帳戶 named, where kept.
    final from = <String, String>{
      for (final fix in ledger.settings.autoFixes)
        if (fix.kind == AutoFixKind.moved && fix.from != null)
          fix.entry: fix.from!,
    };
    // Exception to as-of-today: a record to put right is one whatever its
    // day.
    for (final e in ledger.entries.all) {
      if (listed.contains(e.id)) continue;
      if (e.account == missingAccountId || e.to == missingAccountId) {
        toFix.add(
          ReviewItem(
            e,
            ReviewMessages.movedProblemFrom(from[e.id]),
            ReviewMessages.movedAction,
          ),
        );
        listed.add(e.id);
      }
    }
    final since = ledger.today.subtract(const Duration(days: autoFixShownDays));
    final autoFixed = <ReviewItem>[];
    final shown = <String>{};
    for (final fix in ledger.settings.autoFixes.reversed) {
      if (fix.kind == AutoFixKind.moved || fix.on.isBefore(since)) continue;
      for (final id in [fix.entry, ?fix.made]) {
        if (listed.contains(id) || !shown.add(id)) continue;
        final e = ledger.entries.byId(id);
        if (e == null) continue;
        autoFixed.add(
          ReviewItem(
            e,
            ReviewMessages.autoFixedOf(fix.kind),
            ReviewMessages.autoFixedAction,
          ),
        );
      }
    }
    return ReviewList._(toFix, autoFixed);
  }

  /// The records the person puts right, in the order the book keeps them.
  final List<ReviewItem> toFix;

  /// The records put right by themselves lately, the latest first.
  final List<ReviewItem> autoFixed;

  /// How many records it lists.
  int get count => toFix.length + autoFixed.length;

  bool get isEmpty => count == 0;
}
