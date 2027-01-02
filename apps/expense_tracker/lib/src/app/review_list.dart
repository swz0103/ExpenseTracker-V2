import '../core/ledger/ledger.dart';
import '../core/messages/review_messages.dart';

/// One record 待檢查紀錄 lists: the record, what is wrong in plain words
/// and what the person does about it; and the book step's [fixes] behind
/// it, which 看過了 marks.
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

  /// Whether the person said 看過了 of it: of each of its [fixes].
  /// Shown muted, and not counted in 更多. A fix made later, unseen, makes
  /// it count again.
  bool get seen => fixes.isNotEmpty && fixes.every((f) => f.seen);

  /// Whether 看過了 can be said of it: it rests on fixes, not all seen.
  bool get canBeSeen => fixes.isNotEmpty && !seen;
}

/// What 待檢查紀錄 lists, read off the whole book, so put
/// together here with the ledger: the records in an old shape for the
/// person to put right ([toFix]), each shape it has once, and those the
/// book step put right by itself in the last [autoFixShownDays] days, to
/// check ([autoFixed]). A record put right leaves [toFix] (its shape is
/// no longer found); one moved to 找不到的帳戶 stays in it until it
/// is moved elsewhere, though the person may say 看過了 of it.
/// Worked out once per change of the records it
/// rests on, as 更多 asks it at every change: from the records the ledger
/// keeps change by change (`ReviewIndex`), so a save
/// costs the records listed, not the whole book; and a save of a record
/// not listed costs not even those.
///
/// A category the book no longer has is listed once, with how much is
/// under it ([loose]), not once for each record: one new category of the
/// name puts them all right.
final class ReviewList {
  ReviewList._(
    this.toFix,
    this.autoFixed,
    this.loose, {
    required int records,
    required this.toCheck,
  }) : count = records + loose.length;

  factory ReviewList.of(Ledger ledger) => ledger.remember(
    (ReviewList, ledger.today, ledger.settings.autoFixes),
    () => ReviewList._make(ledger),
    reads: reads,
  );

  /// The parts of the book it is read off.
  static const reads = {
    Topic.entries,
    Topic.accounts,
    Topic.categories,
    Topic.recurring,
    Topic.budgets,
  };

  factory ReviewList._make(Ledger ledger) {
    final fixes = ledger.settings.autoFixes;
    final read = _FixesRead.of(fixes);
    final listing = _ToFix.of(ledger, fixes, read);
    final shown = _AutoFixed.of(fixes, read, listing.listed, ledger.today);
    final (autoFixed, toCheck) = shown.itemsIn(ledger.entries);
    return ReviewList._(
      listing.items,
      autoFixed,
      looseCategoriesOf(
        used: ledger.review.namesUsed,
        categories: ledger.categories.all,
        recurring: ledger.recurring.all,
        budgets: ledger.budgets.all,
      ),
      records: listing.count,
      toCheck: toCheck,
    );
  }

  /// The records the person puts right, in the order the book keeps them.
  final List<ReviewItem> toFix;

  /// The records put right by themselves lately, the latest first.
  final List<ReviewItem> autoFixed;

  /// The categories no longer kept that records are under, to make again.
  final List<LooseCategory> loose;

  /// The red count of 更多: the records the person puts right, but
  /// those moved to 找不到的帳戶 they said 看過了 of, and each category of
  /// [loose]. What the step put right by itself is not counted, seen or
  /// not.
  final int count;

  /// How many records put right by themselves are yet to be checked.
  final int toCheck;

  /// The fixes 看過了 on [autoFixed] marks: those of each record not seen.
  List<AutoFix> get autoFixedToSee => [
    for (final i in autoFixed)
      if (!i.seen) ...i.fixes.where((f) => !f.seen),
  ];

  /// Whether it lists nothing at all, seen or not.
  bool get isEmpty => toFix.isEmpty && autoFixed.isEmpty && loose.isEmpty;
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
/// save of another record costs nothing of the records listed.
final class _ToFix {
  _ToFix._(this.moved, this.fixes, this.items, this.listed, this.count);

  factory _ToFix.of(Ledger ledger, List<AutoFix> fixes, _FixesRead read) {
    final records = ledger.recordsNeedingReview();
    final moved = ledger.review.moved;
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

/// [ReviewList.autoFixed] and how many of it are yet to be checked,
/// worked out once for each list of fixes, records listed to put right
/// ([_ToFix.listed]) and day: the fixes of the last [autoFixShownDays]
/// days by record, which just after the upgrade are every fix step 9
/// made, tens of thousands in a long book. At each ask only each record
/// is looked up again, its item made again only when one of them changed
/// or went, so a save of another record makes none.
final class _AutoFixed {
  _AutoFixed._(this.listed, this.today, this.ids, this.first, this.shown);

  factory _AutoFixed.of(
    List<AutoFix> fixes,
    _FixesRead read,
    Set<String> listed,
    DateTime today,
  ) {
    if (_made[fixes] case final kept?
        when identical(kept.listed, listed) && kept.today == today) {
      return kept;
    }
    final since = today.subtract(const Duration(days: autoFixShownDays));
    final shown = <String, List<AutoFix>>{};
    final first = <String, AutoFix>{};
    for (final fix in fixes.reversed) {
      if (fix.on.isBefore(since)) {
        // Kept in the order made, the latest last: every fix before it is
        // older still.
        if (read.ordered) break;
        continue;
      }
      if (fix.kind == AutoFixKind.moved) continue;
      for (final id in [fix.entry, ?fix.made]) {
        if (listed.contains(id)) continue;
        (shown[id] ??= []).add(fix);
        first.putIfAbsent(id, () => fix);
      }
    }
    return _made[fixes] = _AutoFixed._(
      listed,
      today,
      List.unmodifiable(first.keys),
      [for (final id in first.keys) first[id]!],
      [for (final id in first.keys) shown[id]!],
    );
  }

  static final _made = Expando<_AutoFixed>();

  final Set<String> listed;
  final DateTime today;

  /// Each record shown, the latest put right first; the first (latest)
  /// fix of it, and every fix of it shown, by the same place.
  final List<String> ids;
  final List<AutoFix> first;
  final List<List<AutoFix>> shown;

  /// The entry each of [ids] was found as when [_items] were made; null
  /// for one not kept.
  List<Entry?>? _found;
  (List<ReviewItem>, int)? _items;

  /// The items of the records shown still kept in [entries], and how
  /// many are not seen: those made before while each record is the same.
  (List<ReviewItem>, int) itemsIn(EntryReader entries) {
    if ((_found, _items) case (final before?, final items?)
        when _same(before, entries)) {
      return items;
    }
    final found = [for (final id in ids) entries.byId(id)];
    final items = <ReviewItem>[
      for (var i = 0; i < ids.length; i++)
        if (found[i] case final e?)
          ReviewItem(
            e,
            ReviewMessages.autoFixedOf(first[i].kind),
            ReviewMessages.autoFixedAction,
            fixes: shown[i],
          ),
    ];
    _found = found;
    return _items = (
      List.unmodifiable(items),
      items.where((i) => !i.seen).length,
    );
  }

  /// Whether each of [ids] is found in [entries] as it was [before].
  bool _same(List<Entry?> before, EntryReader entries) {
    for (var i = 0; i < ids.length; i++) {
      if (!identical(entries.byId(ids[i]), before[i])) return false;
    }
    return true;
  }
}
