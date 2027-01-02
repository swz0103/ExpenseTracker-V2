import 'package:core/time/utc_days.dart' show dayOf, monthStart;
import 'package:ledger_entries/rules.dart'
    show
        RecordIssue,
        RefundBeforeSpending,
        RefundedPurchaseGone,
        RefundsCarried,
        RefundsRefused,
        SaleExceedsHolding;

import '../cache/topic.dart';
import '../models/models.dart';
import '../portfolio.dart' show OversoldTrade;
import '../repositories/category_repository.dart';
import '../repositories/entry_repository.dart';
import '../repositories/holding_repository.dart';
import '../repositories/recurring_repository.dart';
import '../repositories/trash_repository.dart';
import '../services/entry_query_service.dart';
import '../services/entry_validator.dart';
import '../services/recurring_service.dart';
import 'command_context.dart';
import 'command_exceptions.dart';
import 'held_notices.dart';

/// The bookkeeping every write of the entries shares (`EntryCommands`,
/// `TrashCommands`, `EntryBulkEdits`): what the write rules refuse, the
/// trades worked out again and a refusal undone exactly, and the
/// recurring days a deletion lets go and a putting back takes again.
final class EntryBookkeeping {
  EntryBookkeeping({
    required this._context,
    required this._told,
    required this._entries,
    required this._holdings,
    required this._recurring,
    required this._trash,
    required this._categories,
    required this._recurringService,
    required this._validator,
    required this._entryQueries,
  });

  final CommandContext _context;
  final HeldNotices _told;
  final EntryRepository _entries;
  final HoldingRepository _holdings;
  final RecurringRepository _recurring;
  final TrashRepository _trash;
  final CategoryRepository _categories;
  final RecurringService _recurringService;
  final EntryValidator _validator;
  final EntryQueryService _entryQueries;

  /// [entries] as the book keeps them: a transfer with no category under
  /// [transferCategory], by the one rule the book is read with
  /// ([keptCategory]); and what the app books by itself under the category
  /// standing for its name ([CategoryReader.standing]) among those the book
  /// has and is [adding] with them.
  List<Entry> kept(List<Entry> entries, {List<Category> adding = const []}) {
    String standing(String name) =>
        adding.any((c) => c.name == name) ? name : _categories.standing(name);
    return [
      for (final e in entries)
        switch (keptCategory(e.type, e.category)) {
          final name when name != e.category => e.withCategory(name),
          _ => e,
        }.filed(standing),
    ];
  }

  /// [entries] with the refunds of each spending among them that the
  /// change carries along (`EntryQueryService.refundsAfter`): its
  /// category, split, tags, account and worth at home; and the ids of
  /// those refunds. Every edit of an entry comes through here, from the
  /// form or across many. A change that takes away what the refunds gave
  /// back is refused with a [RecordRefused], nothing changed.
  (List<Entry>, Set<String>) withRefunds(List<Entry> entries) {
    final ids = {for (final e in entries) e.id};
    final carried = <Entry>[];
    for (final e in entries) {
      switch (_entryQueries.refundsAfter(e, except: ids)) {
        case RefundsRefused(:final issue):
          throw RecordRefused([issue]);
        case RefundsCarried(:final changed):
          carried.addAll(changed);
      }
    }
    if (carried.isEmpty) return (entries, const {});
    return ([...entries, ...carried], {for (final r in carried) r.id});
  }

  /// [ids] and the refunds of each of them in the book: what goes to the
  /// trash together.
  Set<String> withRefundIds(Iterable<String> ids) => {
    ...ids,
    for (final id in ids)
      for (final r in _entries.refundsOf(id)) r.id,
  };

  /// What each deletion of more than one entry took away together, by
  /// the id of each, for the undo of `EntryCommands.remove` to put back
  /// that and nothing else. The toast of a delete carries
  /// its own list instead (`deleteEntries`, `restoreAll`). A unit is void
  /// once any member leaves the trash or goes again.
  final _units = <String, List<Entry>>{};

  /// Notes [removed] as taken away together; returns it.
  List<Entry> takenTogether(List<Entry> removed) {
    if (removed.length > 1) {
      for (final e in removed) {
        _units[e.id] = removed;
      }
    }
    return removed;
  }

  /// Forgets every unit a member of [ids] belongs to: deleted again, or
  /// out of the trash.
  void forget(Iterable<String> ids) {
    for (final id in ids) {
      for (final e in _units.remove(id) ?? const <Entry>[]) {
        _units.remove(e.id);
      }
    }
  }

  /// What was taken away together with the entry [id], it included,
  /// while every one of it is still in the trash; none when it went alone
  /// or any of it has left the trash since.
  List<Entry> takenWith(String id) {
    final unit = _units[id];
    if (unit == null) return const [];
    if (unit.every((e) => _trash.holds(e.id))) return unit;
    forget([id]);
    return const [];
  }

  /// Spending or income that is not a refund: what a batch may change.
  static bool plain(Entry e) =>
      (e.type == EntryType.expense || e.type == EntryType.income) &&
      !e.isRefund;

  /// What a form's save, putting [entries] in place of those of [was],
  /// lets go, worked out before it: the recurring items whose day an
  /// entry taken away ([gone]), or no longer booking its item, stood for,
  /// as a deletion lets it go. A purchase refunds still
  /// name is not taken away: [RefundedPurchaseGone] is thrown.
  List<Recurring> unbooked(
    List<Entry> entries, {
    required Set<String> was,
    required Set<String> gone,
  }) {
    if (gone.any(
      (id) => _entries.refundsOf(id).any((r) => !gone.contains(r.id)),
    )) {
      throw RecordRefused(const [RefundedPurchaseGone()]);
    }
    final kept = {for (final e in entries) e.id: e};
    return skipping(reopen: false, [
      for (final id in was)
        if (_entries.byId(id) case final old? when old.recurring != null)
          if (gone.contains(id) || kept[id]?.recurring != old.recurring) old,
    ]).$1;
  }

  /// The recurring items [removed] booked, each with the day it lets go:
  /// a booking deleted is a period skipped, not one to book again; and
  /// the day each entry of [removed] stood for, by its id. A deleted
  /// entry written by hand and linked by `RecurringCommands.bookDue`
  /// ([Recurring.byHand]) opens its day again instead, when [reopen]:
  /// the link was never the person's choice.
  (List<Recurring>, Map<String, DateTime>) skipping(
    List<Entry> removed, {
    bool reopen = true,
  }) {
    final changed = <String, Recurring>{};
    final days = <String, DateTime>{};
    for (final e in removed) {
      final day = _recurringService.dueDayOf(e);
      if (day == null) continue;
      // dueDayOf found the item, so it is held.
      final item = changed[e.recurring] ?? _recurring.byId(e.recurring!)!;
      // The day it stood for is kept either way: putting
      // the entry back then touches that day and no other.
      days[e.id] = day;
      if (reopen && item.byHand.contains(day)) {
        changed[item.id] = item.copyWith(byHand: {...item.byHand}..remove(day));
        continue;
      }
      // Let go: no longer a day the hand entry books.
      changed[item.id] = item.copyWith(
        skipped: {...item.skipped, day},
        byHand: {...item.byHand}..remove(day),
      );
    }
    return (changed.values.toList(), days);
  }

  /// Keeps [skipping] ([unbooked]) and the first bookings of [written]
  /// ([firstBookings]) with their items, and returns every item changed,
  /// for the write.
  List<Recurring> keepRecurring(List<Recurring> skipping, List<Entry> written) {
    _recurring.replaceExisting(skipping);
    final first = firstBookings(written);
    _recurring.replaceExisting(first);
    return {
      for (final r in [...skipping, ...first]) r.id: r,
    }.values.toList();
  }

  /// The recurring items [written], just kept, give their first booking:
  /// each with [Recurring.firstDue], the month of the day it settles,
  /// so moving that booking later does not move the
  /// item's first month. Items given it before keep it, and have their
  /// [Recurring.movedBack] worked out again ([_movedBack]).
  List<Recurring> firstBookings(List<Entry> written) {
    final changed = <String, Recurring>{};
    for (final e in written) {
      final id = e.recurring;
      if (id == null || changed.containsKey(id)) continue;
      final item = _recurring.byId(id);
      if (item == null) continue;
      final settles = _recurringService.dueDayOf(e);
      final first = item.firstDue;
      if (first == null) {
        final day = settles ?? e.date;
        changed[id] = item.copyWith(
          firstDue: _notAhead(DateTime.utc(day.year, day.month)),
        );
      } else {
        final back = _movedBack(item);
        if (back != item.movedBack) {
          changed[id] = item.copyWith(movedBack: back);
        }
      }
    }
    return changed.values.toList();
  }

  /// [month], the first month of a booking just written, no later than
  /// this month, the first an item never booked is asked for from: a first
  /// booking written ahead (預定) leaves the months up to it asked for.
  DateTime _notAhead(DateTime month) {
    final today = _context.today;
    final latest = DateTime.utc(today.year, today.month);
    return month.isAfter(latest) ? latest : month;
  }

  /// The month a booking of [item] dated before its [Recurring.firstDue]
  /// moves its first month back to: that of the earliest one
  /// not paid early for its first day due from [Recurring.firstDue] on,
  /// that is more than [RecurringService.slipDays] before it, or whose
  /// first day is already stood for by a booking of the first month on,
  /// so it settles its own month's day; null when none
  /// is. Worked out from the
  /// bookings and [Recurring.firstDue] alone: never from an earlier move
  /// back, so a booking moved before the first month and back again
  /// leaves no month before it asked for; nor from today,
  /// so a booking written later does not move it.
  DateTime? _movedBack(Recurring item) {
    final first = item.firstDue!;
    DateTime? due;
    for (var k = 0; k < 13 && due == null; k++) {
      final month = monthStart(first, k);
      due = item.dueIn(month.year, month.month).firstOrNull;
    }
    final bookings = _recurringService.bookingsOf(item);
    // A booking of the first month on stands for [due] already: one paid
    // before it cannot be paid early for it.
    final firstDay = due;
    final taken =
        firstDay != null &&
        bookings.any(
          (b) => !b.date.isBefore(first) && _standsFor(item, b, firstDay),
        );
    for (final e in bookings) {
      final month = DateTime.utc(e.date.year, e.date.month);
      if (!month.isBefore(first)) break;
      final early =
          due != null &&
          !taken &&
          due.difference(e.date).inDays <= RecurringService.slipDays;
      if (!early) return month;
    }
    return null;
  }

  /// Whether [b], a booking of [item], stands for its due day [due], as
  /// [RecurringService.settled] reads it, whatever the day today: dated
  /// on it; or, not dated on a due day of its own, in its month, or in the
  /// next at most [RecurringService.slipDays] after it.
  static bool _standsFor(Recurring item, Entry b, DateTime due) {
    if (b.date == due) return true;
    if (item.dueIn(b.date.year, b.date.month).contains(b.date)) return false;
    if (b.date.year == due.year && b.date.month == due.month) return true;
    return monthStart(b.date, -1) == DateTime.utc(due.year, due.month) &&
        b.date.difference(due).inDays <= RecurringService.slipDays;
  }

  /// The day each trashed entry of [ids] let go when it was deleted.
  Map<String, DateTime> letGoOf(Set<String> ids) => {
    for (final t in _trash.all)
      if (ids.contains(t.entry.id)) t.entry.id: ?t.letGo,
  };

  /// The recurring items [back] booked with the one day each let go
  /// taken out again: the day it stood for when it was deleted ([letGo],
  /// by entry id), and only if it is still let go. An entry deleted before
  /// that was kept stands for a let-go day of its own month, if any
  /// ([RecurringService.nearestDay]): never another month's.
  List<Recurring> unskipping(List<Entry> back, Map<String, DateTime> letGo) {
    final changed = <String, Recurring>{};
    for (final e in back) {
      final id = e.recurring;
      if (id == null) continue;
      final item = changed[id] ?? _recurring.byId(id);
      if (item == null) continue;
      final day =
          letGo[e.id] ??
          RecurringService.nearestDay(e.date, [
            for (final d in item.skipped)
              if (d.year == e.date.year && d.month == e.date.month) d,
          ]);
      if (day == null || !item.skipped.contains(day)) continue;
      changed[id] = item.copyWith(
        skipped: {...item.skipped}..remove(day),
        byHand: {...item.byHand}..remove(day),
      );
    }
    return changed.values.toList();
  }

  /// Refuses [entries] with a [RecordRefused] when the write rules find
  /// any wrong: each checked in place of the entry of its id that the
  /// ledger holds when [replacing] names it, with the accounts [opening]
  /// brings, [settling] the account they settle before it is archived
  /// (`EntryCommands.addSettlement`), [back] when they come back from the trash or an
  /// undo on the days the book held them on. A refund among them whose
  /// spending is among them too is checked against that spending as
  /// written. A refund of [backDated] keeps a day before its
  /// spending's. Shares are checked by replaying the trades afterwards.
  void check(
    Iterable<Entry> entries, {
    Iterable<String> replacing = const [],
    Iterable<Account> opening = const [],
    String? settling,
    bool back = false,
    Set<String> backDated = const {},
  }) {
    final replaced = {...replacing};
    final written = {for (final e in entries) e.id: e};
    // A refund written with its spending is checked against the spending
    // as it is written, with what its other refunds give back by then.
    ({Entry original, int left})? refunding(Entry e, Entry? was) {
      final original = written[e.refundOf];
      if (original == null) return null;
      var given = 0;
      for (final r in _entries.refundsOf(original.id)) {
        if (!written.containsKey(r.id)) given += r.amount;
      }
      for (final r in written.values) {
        if (r.refundOf == original.id && r.id != e.id) given += r.amount;
      }
      // The rules add back what the refund replaced gave of the same.
      final own = was?.refundOf == e.refundOf ? was!.amount : 0;
      return (original: original, left: original.amount - given - own);
    }

    final errors = <RecordIssue>[];
    for (final e in entries) {
      final was = replaced.contains(e.id) ? _entries.byId(e.id) : null;
      errors.addAll(
        refusals(
              e,
              replacing: was,
              opening: opening,
              settling: settling,
              back: back,
              backDated: backDated.contains(e.id),
              refunding: refunding(e, was),
            ) ??
            const [],
      );
    }
    if (errors.isNotEmpty) throw RecordRefused(errors);
  }

  /// The errors the write rules find with [e]; null when none.
  List<RecordIssue>? refusals(
    Entry e, {
    Entry? replacing,
    Iterable<Account> opening = const [],
    String? settling,
    bool back = false,
    bool backDated = false,
    ({Entry original, int left})? refunding,
  }) {
    final errors = [
      for (final issue in _validator.issues(
        e,
        replacing: replacing,
        holdings: false,
        opening: opening,
        refunding: refunding,
        settling: settling,
        back: back,
        backDated: backDated,
      ))
        if (issue.isError) issue,
    ];
    return errors.isEmpty ? null : errors;
  }

  /// [e], just deleted today, stamped [since] by the trash's count
  /// ([CommandContext.stampTrash]), as the trash keeps it: in its place
  /// written, with the day it let go, and for a refund its spending's day
  /// ([Trashed.spentOn]), the spending found in the book or
  /// [among] those deleted with it.
  Trashed trashed(
    Entry e,
    TrashStamp since,
    DateTime? letGo, [
    Iterable<Entry> among = const [],
  ]) => Trashed(
    e,
    _context.today,
    since: since,
    order: _entries.orderOf(e.id),
    letGo: letGo,
    spentOn: switch (e.refundOf) {
      final id? =>
        (_entries.byId(id) ?? among.where((o) => o.id == id).firstOrNull)?.date,
      null => null,
    },
  );

  /// [back] as it may come back: an entry linked to a recurring item
  /// whose day another entry has booked since comes back unlinked, the
  /// hand entry it was, so the day is not booked twice.
  List<Entry> unlinkedWhereBooked(List<Entry> back) => [
    for (final e in back) _bookedElsewhere(e) ? _unlinked(e) : e,
  ];

  bool _bookedElsewhere(Entry e) {
    final id = e.recurring;
    if (id == null) return false;
    // Out of the book, the day it stood for is the one its deletion kept.
    final day = letGoOf({e.id})[e.id] ?? dayOf(e.date);
    // Exception to as-of-today: a booking dated ahead books its day too.
    // Its item's bookings alone, not the whole book.
    return _entries
        .ofRecurring(id)
        .any((o) => o.id != e.id && _recurringService.dueDayOf(o) == day);
  }

  static Entry _unlinked(Entry e) =>
      e.withLinks(group: e.group, mark: e.mark, dayTrade: e.dayTrade);

  /// [check] for [back], coming back from the trash or an undo, telling a
  /// refusal through [CommandContext.report]; false when refused.
  /// A refund comes back on a day before its spending's only when it was
  /// already so when deleted, or deleted before that was kept:
  /// one the spending moved past while it was in the trash is
  /// refused with [RefundBeforeSpending].
  bool tryCheck(List<Entry> back) {
    final spentOn = {
      for (final t in _trash.all)
        if (t.entry.refundOf != null) t.entry.id: t.spentOn,
    };
    final backDated = {
      for (final e in back)
        if (e.refundOf != null)
          if (spentOn[e.id] case final was)
            if (was == null || dayOf(e.date).isBefore(dayOf(was))) e.id,
    };
    // Not linked again to a day booked since.
    back.setAll(0, unlinkedWhereBooked(back));
    try {
      check(back, back: true, backDated: backDated);
      return true;
    } on RecordRefused catch (refused) {
      // Said to the person through problem.
      _told.report(refused);
      return false;
    }
  }

  /// Works the holdings out again when [trades] were touched, then tells
  /// the screens the entries changed; an oversold trade is undone and
  /// refused with a [RecordRefused] of [SaleExceedsHolding], as the write
  /// rules refuse it: [SaleExceedsHolding.later] when the trade short is
  /// one the change left as it was.
  void replayOrUndo(void Function() undo, {bool trades = true}) {
    if (trades) {
      // Only the stocks whose trades changed.
      try {
        _holdings.replayChanged(_entries, today: _context.today);
      } on OversoldTrade catch (short) {
        undo();
        _holdings.replayChanged(_entries, today: _context.today);
        final untouched = identical(_entries.byId(short.entry.id), short.entry);
        throw RecordRefused([SaleExceedsHolding(later: untouched)]);
      }
    }
    _told.changed(const {Topic.entries});
  }

  /// [replayOrUndo], telling a refusal through [CommandContext.report]
  /// rather than throwing; false when refused.
  bool tryReplay(void Function() undo, {required bool trades}) {
    try {
      replayOrUndo(undo, trades: trades);
      return true;
    } on RecordRefused catch (short) {
      // Said to the person through problem.
      _told.report(short);
      _told.changed(Topic.all);
      return false;
    }
  }
}
