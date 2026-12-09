import '../core/ledger/ledger.dart';
import '../core/messages/review_messages.dart';

/// One record 待檢查紀錄 lists: the record, what is wrong in plain words
/// and what the person does about it; and the book step's [fixes] behind
/// it, which 看過了 marks (D161).
final class ReviewItem {
  const ReviewItem(
    this.entry,
    this.problem,
    this.action, {
    this.fixes = const [],
  });

  final Entry entry;
  final String problem;
  final String action;

  /// The fixes of the book step that listed it, kept in the book: none
  /// for a record in an old shape the step left, which leaves the list
  /// only once put right, so cannot be marked seen.
  final List<AutoFix> fixes;

  /// Whether the person said 看過了 of it (D161): of each of its [fixes].
  /// Shown muted, and not counted in 更多. A fix made later, unseen, makes
  /// it count again.
  bool get seen => fixes.isNotEmpty && fixes.every((f) => f.seen);

  /// Whether 看過了 can be said of it: it rests on fixes, not all seen.
  bool get canBeSeen => fixes.isNotEmpty && !seen;
}

/// What 待檢查紀錄 lists (D153), read off the whole book as the journal
/// reads it, so put together here with the ledger: the records in an old shape for the
/// person to put right ([toFix]), each shape it has once, and those the
/// book step put right by itself in the last [autoFixShownDays] days, to
/// check ([autoFixed]). A record put right leaves [toFix] (the journal no
/// longer finds its shape); one moved to 找不到的帳戶 stays in it until it
/// is moved elsewhere, though the person may say 看過了 of it (D161).
/// Worked out once per change of the records it
/// rests on, as 更多 asks it at every change: from the records the ledger
/// keeps change by change (`ReviewIndex`, review 112, R112-4), so a save
/// costs the records listed, not the whole book.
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
    // The fixes are few (one per record the step changed), so grouped
    // here at each change; the records come from the kept index.
    final fixes = ledger.settings.autoFixes;
    final movedBy = <String, List<AutoFix>>{};
    for (final f in fixes) {
      if (f.kind == AutoFixKind.moved) (movedBy[f.entry] ??= []).add(f);
    }
    for (final e in ledger.recordsMovedAside()) {
      if (!listed.add(e.id)) continue;
      toFix.add(
        ReviewItem(
          e,
          ReviewMessages.movedProblem,
          ReviewMessages.movedAction,
          fixes: movedBy[e.id] ?? const [],
        ),
      );
    }
    final since = ledger.today.subtract(const Duration(days: autoFixShownDays));
    final shownFixes = <String, List<AutoFix>>{};
    final firstFix = <String, AutoFix>{};
    for (final fix in fixes.reversed) {
      if (fix.kind == AutoFixKind.moved || fix.on.isBefore(since)) continue;
      for (final id in [fix.entry, ?fix.made]) {
        if (listed.contains(id)) continue;
        (shownFixes[id] ??= []).add(fix);
        firstFix.putIfAbsent(id, () => fix);
      }
    }
    final autoFixed = <ReviewItem>[
      for (final MapEntry(key: id, value: fix) in firstFix.entries)
        if (ledger.entries.byId(id) case final e?)
          ReviewItem(
            e,
            ReviewMessages.autoFixedOf(fix.kind),
            ReviewMessages.autoFixedAction,
            fixes: shownFixes[id]!,
          ),
    ];
    return ReviewList._(toFix, autoFixed);
  }

  /// The records the person puts right, in the order the book keeps them.
  final List<ReviewItem> toFix;

  /// The records put right by themselves lately, the latest first.
  final List<ReviewItem> autoFixed;

  /// The red count of 更多 (D161): the records the person puts right, but
  /// those moved to 找不到的帳戶 they said 看過了 of. What the step put
  /// right by itself is not counted, seen or not.
  int get count => toFix.where((i) => !i.seen).length;

  /// How many records put right by themselves are yet to be checked.
  int get toCheck => autoFixed.where((i) => !i.seen).length;

  /// The fixes 看過了 on [autoFixed] marks: those of each record not seen.
  List<AutoFix> get autoFixedToSee => [
    for (final i in autoFixed)
      if (!i.seen) ...i.fixes.where((f) => !f.seen),
  ];

  /// Whether it lists nothing at all, seen or not.
  bool get isEmpty => toFix.isEmpty && autoFixed.isEmpty;
}
