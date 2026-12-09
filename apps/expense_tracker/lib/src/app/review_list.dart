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
/// costs the records listed, not the whole book; and a save of a record
/// not listed costs not even those (review 116, R116-1).
final class ReviewList {
  ReviewList._(this.toFix, this.autoFixed, this.count);

  factory ReviewList.of(Ledger ledger) => ledger.remember(
    (ReviewList, ledger.today, ledger.settings.autoFixes),
    () => ReviewList._make(ledger),
    reads: const {Topic.entries, Topic.accounts, Topic.categories},
  );

  factory ReviewList._make(Ledger ledger) {
    final fixes = ledger.settings.autoFixes;
    final read = _FixesRead.of(fixes);
    final listing = _ToFix.of(ledger, fixes, read);
    final listed = listing.listed;
    final since = ledger.today.subtract(const Duration(days: autoFixShownDays));
    final shownFixes = <String, List<AutoFix>>{};
    final firstFix = <String, AutoFix>{};
    for (final fix in fixes.reversed) {
      if (fix.on.isBefore(since)) {
        // Kept in the order made, the latest last: every fix before it is
        // older still (review 116, R116-6).
        if (read.ordered) break;
        continue;
      }
      if (fix.kind == AutoFixKind.moved) continue;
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
    return ReviewList._(listing.items, autoFixed, listing.count);
  }

  /// The records the person puts right, in the order the book keeps them.
  final List<ReviewItem> toFix;

  /// The records put right by themselves lately, the latest first.
  final List<ReviewItem> autoFixed;

  /// The red count of 更多 (D161): the records the person puts right, but
  /// those moved to 找不到的帳戶 they said 看過了 of. What the step put
  /// right by itself is not counted, seen or not.
  final int count;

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

/// What [ReviewList] reads off the book step's fixes, worked out once
/// for each list of them kept (a list kept is never changed: a fix marked
/// seen is kept in a new one).
final class _FixesRead {
  _FixesRead._(this.movedBy, {required this.ordered});

  factory _FixesRead.of(List<AutoFix> fixes) => _read[fixes] ??= () {
    final movedBy = <String, List<AutoFix>>{};
    var ordered = true;
    for (var i = 0; i < fixes.length; i++) {
      final f = fixes[i];
      if (f.kind == AutoFixKind.moved) (movedBy[f.entry] ??= []).add(f);
      if (i > 0 && f.on.isBefore(fixes[i - 1].on)) ordered = false;
    }
    return _FixesRead._(movedBy, ordered: ordered);
  }();

  static final _read = Expando<_FixesRead>();

  /// The fixes of each record moved to 找不到的帳戶, by its id.
  final Map<String, List<AutoFix>> movedBy;

  /// Whether no fix is of a day before one kept before it, as the book
  /// step adds them (all of the day it ran, after those of earlier runs):
  /// then the fixes of the last days are the last kept. A clock put back
  /// between two runs leaves them out of order, and all are read.
  final bool ordered;
}

/// [ReviewList.toFix] and its count, worked out once for each answer of
/// the records the ledger keeps (`ReviewIndex` gives the same lists
/// again until a record listed comes or goes) and each list of fixes: a
/// save of another record costs nothing of the records listed (review
/// 116, R116-1).
final class _ToFix {
  _ToFix._(this.moved, this.fixes, this.items, this.listed, this.count);

  factory _ToFix.of(Ledger ledger, List<AutoFix> fixes, _FixesRead read) {
    final records = ledger.recordsNeedingReview();
    final moved = ledger.recordsMovedAside();
    if (_made[records] case final kept?
        when identical(kept.moved, moved) && identical(kept.fixes, fixes)) {
      return kept;
    }
    final items = <ReviewItem>[];
    final listed = <String>{};
    for (final r in records) {
      final e = ledger.entries.byId(r.record);
      if (e == null) continue;
      items.add(
        ReviewItem(
          e,
          ReviewMessages.problemOf(r.shape),
          ReviewMessages.actionOf(r.shape),
        ),
      );
      listed.add(e.id);
    }
    for (final e in moved) {
      if (!listed.add(e.id)) continue;
      items.add(
        ReviewItem(
          e,
          ReviewMessages.movedProblem,
          ReviewMessages.movedAction,
          fixes: read.movedBy[e.id] ?? const [],
        ),
      );
    }
    final count = items.where((i) => !i.seen).length;
    return _made[records] = _ToFix._(
      moved,
      fixes,
      List.unmodifiable(items),
      listed,
      count,
    );
  }

  static final _made = Expando<_ToFix>();

  final List<Entry> moved;
  final List<AutoFix> fixes;
  final List<ReviewItem> items;
  final Set<String> listed;
  final int count;
}
