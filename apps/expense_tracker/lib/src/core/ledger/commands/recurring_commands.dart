import 'package:core/fx/dated_figures.dart' show FoundOn;
import 'package:core/time/utc_days.dart';
import 'package:ledger_entries/rules.dart' show RecordIssue, recurringIssues;

import '../cache/topic.dart';
import '../models/models.dart';
import '../persistence/write_batch.dart';
import '../repositories/account_repository.dart';
import '../repositories/category_repository.dart';
import '../repositories/recurring_repository.dart';
import '../services/entry_validator.dart';
import '../services/recurring_service.dart';
import 'command_context.dart';
import 'command_exceptions.dart';
import 'entry_commands.dart';
import 'schedule_change.dart';
import 'undo.dart';

/// Writes the recurring items and books what falls due.
final class RecurringCommands {
  RecurringCommands({
    required this._context,
    required RecurringRepository recurringRepository,
    required this._accounts,
    required this._categories,
    required this._recurringService,
    required this._entryCommands,
    required EntryValidator entryValidator,
  }) : _validator = entryValidator,
       _recurring = recurringRepository;

  final CommandContext _context;
  final RecurringRepository _recurring;
  final AccountReader _accounts;
  final CategoryReader _categories;
  final RecurringService _recurringService;
  final EntryCommands _entryCommands;
  final EntryValidator _validator;

  /// The hand entries whose link [bookDue] was refused this session:
  /// not tried, nor reported, again until the book is
  /// opened anew.
  final _refusedLinks = <String>{};

  /// Takes [day] out of [item]'s skipped days, so it is booked again: 恢復
  /// on the calendar.
  void unskip(Recurring item, DateTime day) {
    if (!item.skipped.contains(day)) return;
    final from = item.openFrom;
    saveRecurring(
      item.copyWith(
        skipped: {...item.skipped}..remove(day),
        byHand: {...item.byHand}..remove(day),
        // Asked for again, even with no booking left from before it.
        openFrom: from == null || day.isBefore(from) ? day : from,
      ),
    );
  }

  /// Lets [day] of [item] go without booking it: 略過 on a due day, the
  /// same let-go day a deleted booking leaves ([Recurring.skipped]), which
  /// 恢復 ([unskip]) brings back. Nothing for a day it does not fall on
  /// or already let go.
  void skip(Recurring item, DateTime day) => skipAll(item, [day]);

  /// Lets every one of [days] of [item] go, in one save: 全部略過 on the
  /// question about what is waiting.
  void skipAll(Recurring item, Iterable<DateTime> days) {
    final more = {
      for (final d in days)
        if (item.fallsOn(d) && !item.skipped.contains(d)) d,
    };
    if (more.isEmpty) return;
    saveRecurring(
      item.copyWith(
        skipped: {...item.skipped, ...more},
        byHand: item.byHand.difference(more.toSet()),
      ),
    );
  }

  /// Turns the paused [item] back on (恢復 on the paused list): each day
  /// it fell due before today and is not booked is let go in the same
  /// save, so the months it was paused are not asked for;
  /// today's and later days are due as usual, and each day let go can be
  /// brought back one by one ([unskip]).
  ///
  /// An item never booked is asked for from this month instead:
  /// its first month moves up, as a first save gives it, and only this
  /// month's days gone by are let go; the days before stay 不用記, not
  /// hundreds of days written into [Recurring.skipped].
  void resume(Recurring item) {
    var on = item.copyWith(active: true);
    if (on.movedBack == null && _recurringService.bookingsOf(on).isEmpty) {
      final today = _context.today;
      final first = _firstFrom(on, DateTime.utc(today.year, today.month));
      final kept = on.firstDue;
      if (kept == null || kept.isBefore(first)) {
        on = on.copyWith(firstDue: first);
      }
    }
    final yesterday = _context.today.subtract(const Duration(days: 1));
    final missed = _recurringService.unpostedDates(
      on,
      from: DateTime.utc(1),
      to: yesterday,
    );
    saveRecurring(
      on.copyWith(
        skipped: {...item.skipped, ...missed},
        byHand: on.byHand.difference(missed.toSet()),
      ),
    );
  }

  /// Why booking [item] on [day] (its pending day unless given) would be
  /// refused, as [confirm] would throw it; null when it would not.
  RecordIssue? refusalOf(Recurring item, {DateTime? day}) =>
      _validator.validate(_recurringService.booking(item, day: day));

  /// Books [item] on [day] (the day pressed on the calendar), else on
  /// its pending day; a booking the ledger refuses, such as one in
  /// another currency with no rate for its day, throws a [RecordRefused].
  ///
  /// Only a day still open is booked: [day] one [item]
  /// falls due on and has not booked or let go, or, with none given, its
  /// pending day. With none open nothing is booked, and false is
  /// returned: never a second booking dated today.
  bool confirm(Recurring item, {DateTime? day}) {
    final open = day == null
        ? _recurringService.pendingDate(item) != null
        : _recurringService.unpostedDates(item, from: day, to: day).isNotEmpty;
    if (!open) return false;
    _entryCommands.add(
      _recurringService.booking(item, day: day).withId(_context.newId()),
    );
    return true;
  }

  /// Most days of one item [bookDays] books in one go: what a daily item
  /// left for months would otherwise write at once. The rest stay due,
  /// and are listed again.
  static const bookedAtOnce = 62;

  /// Books the day of each item marked [Recurring.auto] that has come and
  /// is not booked yet, on its own day, all in one change, when it is
  /// that item's only one: run when the ledger opens and when the day
  /// turns, so no background work is needed. An item with more than one
  /// day waiting, after a restore or a long absence, is not booked but
  /// listed ([AutoBooking.held]) for the person to confirm first,
  /// through [bookDays]; and a day it cannot book by itself, such as one
  /// in another currency with no rate for that day or into an
  /// account since closed, waits, listed with why. So is a single day of
  /// before the item's schedule changed ([Recurring.earlierDays]), which
  /// it may have been paid for another way since ([_withWaiting]).
  ///
  /// First each day of an active item found entered by hand up to today
  /// ([RecurringService.enteredByHand]) is linked to the item, so the
  /// entry books it from then on: an amount corrected later does not
  /// open the day again. Each link is saved by itself:
  /// one refused is reported once a session and left
  /// out, the rest kept. The day is noted as linked by itself
  /// ([Recurring.byHand]): deleting the entry opens it again.
  ///
  /// Before anything, each item read without a first month is given one
  /// ([pinFirstMonths]).
  AutoBooking bookDue() {
    pinFirstMonths();
    for (final item in _recurring.all.toList()) {
      if (!item.active) continue;
      final days = <DateTime>{};
      for (final e in _recurringService.enteredByHandUpTo(
        item,
        _context.today,
      )) {
        if (_refusedLinks.contains(e.id)) continue;
        final link = e.withLinks(
          group: e.group,
          recurring: item.id,
          mark: e.mark,
          dayTrade: e.dayTrade,
        );
        try {
          // Saved as a form keeps it, so an item never booked before
          // takes its first month from it.
          _entryCommands.save([link], replacing: [e.id]);
          days.add(_recurringService.dueDayOf(link) ?? e.date);
        } on RecordRefused catch (refused) {
          // Said to the person through problem, once; the entry is left
          // as it was, still matched by hand while it stays the same.
          _refusedLinks.add(e.id);
          _context.report(refused);
        }
      }
      if (days.isEmpty) continue;
      final now = _recurring.byId(item.id)!;
      saveRecurring(now.copyWith(byHand: {...now.byHand, ...days}));
    }
    final booked = <Entry>[];
    final held = <HeldBooking>[];
    for (final kept in _recurring.all.toList()) {
      if (!kept.auto || !kept.active) continue;
      final days = _recurringService.unpostedDates(
        kept,
        from: DateTime.utc(1),
        to: _context.today,
      );
      if (days.isEmpty) continue;
      final item = _withWaiting(kept);
      final day = days.first;
      final closed = _closed(item);
      final refusal = closed ? null : refusalOf(item, day: day);
      if (days.length > 1 ||
          item.earlierDays.contains(day) ||
          closed ||
          refusal != null) {
        held.add(
          HeldBooking(
            item,
            days,
            refusal: refusal,
            closed: closed,
            boardTooOld:
                refusal != null &&
                _recurringService.rateFound(item, day: day) ==
                    FoundOn.todayEarlierTooOld,
          ),
        );
        continue;
      }
      booked.add(
        _recurringService.booking(item, day: day).withId(_context.newId()),
      );
    }
    if (booked.isNotEmpty) _entryCommands.addAll(booked);
    // A day the item books itself is not one a hand entry books.
    for (final e in booked) {
      final item = _recurring.byId(e.recurring!);
      final day = _recurringService.dueDayOf(e);
      if (item != null && day != null && item.byHand.contains(day)) {
        saveRecurring(item.copyWith(byHand: {...item.byHand}..remove(day)));
      }
    }
    return AutoBooking(booked.length, held);
  }

  /// [item], a day of it waiting, with every day come so far kept as an
  /// earlier one when it has a booking that settles none of its days: one
  /// too many, or one of a schedule it had before, changed by a version
  /// that kept no earlier days and passed the days it then lost over in
  /// silence. Whether such a booking paid the day waiting cannot be told,
  /// so the person is asked this once; the days after are booked as
  /// usual.
  Recurring _withWaiting(Recurring item) {
    final known = item.scheduledFrom;
    final odd = _recurringService
        .unmatched(item)
        .any((e) => known == null || !e.date.isBefore(known));
    if (!odd) return item;
    final today = _context.today;
    final first = _recurringService.firstOpenMonth(item);
    saveRecurring(
      item.copyWith(
        earlierDays: {
          for (final month in monthStarts(first, today))
            for (final d in item.datesIn(month.year, month.month))
              if (!d.isAfter(today)) d,
        },
        scheduledFrom: today,
      ),
    );
    return _recurring.byId(item.id)!;
  }

  /// Whether [item]'s account is closed (archived): nothing is booked
  /// into it by itself.
  bool _closed(Recurring item) =>
      _accounts.byId(item.account)?.archived ?? false;

  /// Books [days] of [item] as the person confirmed them, each on its own
  /// day, all in one change: at most [bookedAtOnce], the earliest first.
  /// Days the ledger would refuse (another currency with no rate for the
  /// day) are left, for the person to book by hand; how many were booked.
  int bookDays(Recurring item, List<DateTime> days) {
    final booked = <Entry>[
      for (final day in days.take(bookedAtOnce))
        if (refusalOf(item, day: day) == null)
          _recurringService.booking(item, day: day).withId(_context.newId()),
    ];
    if (booked.isNotEmpty) _entryCommands.addAll(booked);
    return booked.length;
  }

  /// Puts [item] in place of the one with the same id, or adds it; one
  /// the ledger's write rules refuse throws a [RecordRefused]. One booked
  /// or let go before, whose schedule changed, keeps the days it had
  /// until now ([changeSchedule]).
  void saveRecurring(Recurring item) {
    final issues = _issuesOf(item);
    if (issues.isNotEmpty) throw RecordRefused(issues);
    item = _rescheduled(item);
    // A day let go that the item, as changed, no longer falls on is
    // forgotten: it would hide a day it falls on later.
    final kept = {
      for (final d in item.skipped)
        if (item.fallsOn(d)) d,
    };
    if (kept.length != item.skipped.length) {
      item = item.copyWith(skipped: kept);
    }
    item = _pinned(item);
    _recurring.put(item);
    _context.changed(const {Topic.recurring});
    _context.keep(WriteBatch(recurring: [item]));
  }

  /// [item] after the days its schedule gave until now, when it differs
  /// from the one kept ([changeSchedule]); as it is when it does not, or
  /// when no day of it was booked or let go yet: then it is set up anew
  /// ([_pinned]).
  Recurring _rescheduled(Recurring item) {
    final old = _recurring.byId(item.id);
    if (old == null || !scheduleChanged(old, item)) return item;
    final first = _recurringService.firstOpenMonth(old);
    final done = {
      ..._recurringService.settled(old).values,
      ...old.skipped,
      for (final e in _recurringService.enteredByHandUpTo(old, _context.today))
        e.date,
    };
    final untouched =
        old.scheduledFrom == null &&
        old.openFrom == null &&
        _recurringService.bookingsOf(old).isEmpty &&
        done.every((d) => d.isBefore(first));
    if (untouched) return item;
    return changeSchedule(
      old,
      item,
      today: _context.today,
      first: first,
      done: done,
    );
  }

  /// Why the ledger's write rules would refuse [item], its amount in
  /// its account's currency.
  List<RecordIssue> _issuesOf(Recurring item) => recurringIssues(
    amount: item.amount,
    every: item.every,
    day: item.day,
    start: item.start,
    end: item.end,
    currency: _accounts.byId(item.account)?.currency,
  );

  /// Gives each item never booked that has a start but no first month
  /// one, saved: an item an app from before first months were kept added to a
  /// book already brought up by step 8, which step 8 will not see. It is
  /// pinned as a new item is, from the later of its start and the first
  /// of this month, the first time this app reads it (the automatic
  /// booking runs as the ledger opens): the day it was added is not kept,
  /// so a period it missed before this month cannot be told from one set
  /// back, and none is asked for; from then on its first month does not
  /// roll. An item with no start is pinned at its first save.
  void pinFirstMonths() {
    final today = _context.today;
    final month = DateTime.utc(today.year, today.month);
    for (final item in _recurring.all.toList()) {
      if (item.firstDue != null ||
          item.start == null ||
          _recurringService.bookingsOf(item).isNotEmpty ||
          _issuesOf(item).isNotEmpty) {
        continue;
      }
      saveRecurring(item.copyWith(firstDue: _firstFrom(item, month)));
    }
  }

  /// [item] as it is saved, with the first month it is asked for
  /// ([Recurring.firstDue]):
  /// - first saved: that of its first day due from the later of its start
  ///   and the first of this month. A period missed before the
  ///   month turns stays asked for, and a start set back before the day
  ///   it was made asks for nothing before this month;
  /// - never booked, with its start, day or rhythm changed: worked out
  ///   again the same way from the earlier of the month it had and this
  ///   month, so a day the change brings into this month (or
  ///   back to its first month) is asked for, and none before;
  /// - never booked and still without one, as an item kept before items
  ///   had a start or one an older app added: as first saved;
  /// - otherwise as it is: an item booked keeps the month its first
  ///   booking gave it, one with earlier days theirs.
  Recurring _pinned(Recurring item) {
    final today = _context.today;
    final month = DateTime.utc(today.year, today.month);
    final old = _recurring.byId(item.id);
    if (old == null) {
      return item.firstDue != null
          ? item
          : item.copyWith(firstDue: _firstFrom(item, month));
    }
    final first = item.firstDue;
    if (item.movedBack != null ||
        item.scheduledFrom != null ||
        (first != null && !_rhythmChanged(old, item)) ||
        _recurringService.bookingsOf(item).isNotEmpty) {
      return item;
    }
    final floor = first == null || month.isBefore(first) ? month : first;
    return item.copyWith(firstDue: _firstFrom(item, floor));
  }

  /// The month of [item]'s first day due from the later of its start and
  /// [floor]; [floor] for one that never falls due from then on.
  static DateTime _firstFrom(Recurring item, DateTime floor) {
    final start = item.start;
    final from = start == null || start.isBefore(floor) ? floor : start;
    return item.firstMonthFrom(from) ?? floor;
  }

  /// Whether [now] falls due on other days than [before]: its start, end,
  /// day or rhythm changed.
  static bool _rhythmChanged(Recurring before, Recurring now) =>
      before.end != now.end || scheduleChanged(before, now);

  /// Takes away the item [id]; what it booked stays. The [Undo] puts it
  /// back where it stood, under its category as that is called then
  /// ([CategoryReader.follow]). Null when there is none.
  Undo? removeRecurring(String id) {
    final removed = _recurring.remove(id);
    if (removed == null) return null;
    _context.changed(const {Topic.recurring});
    _context.keep(WriteBatch(dropped: [(Collection.recurring, removed.id)]));
    final under = _categories.follow(removed.category);
    return () {
      final back = removed.copyWith(category: under());
      if (!_recurring.putBack(back)) return;
      _context.changed(const {Topic.recurring});
      _context.keep(WriteBatch(recurring: [back], putBack: true));
    };
  }
}

/// What [RecurringCommands.bookDue] did: how many days it booked, and the
/// items it left for the person to confirm.
final class AutoBooking {
  const AutoBooking(this.booked, this.held);

  /// Nothing booked, nothing left.
  static const none = AutoBooking(0, []);

  final int booked;
  final List<HeldBooking> held;
}

/// An item marked to book itself that [RecurringCommands.bookDue] left:
/// more than one day waiting ([days], the earliest first), or one it
/// cannot book by itself: its account [closed], or what the ledger would
/// refuse ([refusal], such as no rate for a foreign day).
final class HeldBooking {
  const HeldBooking(
    this.item,
    this.days, {
    this.refusal,
    this.closed = false,
    this.boardTooOld = false,
  });

  final Recurring item;
  final List<DateTime> days;
  final RecordIssue? refusal;
  final bool closed;

  /// Whether [refusal] is for want of a rate because the nearest board
  /// kept before the day is too old to take, not because none is.
  final bool boardTooOld;

  /// Whether it is left only to be confirmed: the person may book it as
  /// it is.
  bool get confirmable => refusal == null && !closed;
}
