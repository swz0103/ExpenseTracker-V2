import '../cache/query_cache.dart';
import 'tracked_readers.dart';
import '../cache/topic.dart';
import '../models/models.dart';
import '../repositories/account_repository.dart';
import '../repositories/entry_repository.dart';
import '../repositories/market_data_repository.dart';
import '../repositories/recurring_repository.dart';

import 'package:core/fx/dated_figures.dart' show FoundOn;
import 'package:core/time/utc_days.dart';
import 'package:domain/data_exchange.dart' show ShopMatch;

/// What falls due next for each recurring item, what it has booked and
/// the entry that would book it.
final class RecurringService {
  RecurringService({
    required EntryReader entries,
    required AccountReader accounts,
    required RecurringReader recurring,
    required MarketDataReader market,
    required this._cache,
    required this._today,
  }) : _entries = TrackedEntryReader(entries, _cache),
       _accounts = TrackedAccountReader(accounts, _cache),
       _market = TrackedMarketDataReader(market, _cache),
       _recurring = TrackedRecurringReader(recurring, _cache);

  final EntryReader _entries;
  final AccountReader _accounts;
  final RecurringReader _recurring;
  final MarketDataReader _market;
  final QueryCache _cache;
  final DateTime Function() _today;

  /// The first month whose days [item] can still be due on: that of the
  /// day its first booking settled when it was written
  /// ([Recurring.firstDue]), which an item saved by
  /// this version has from the day it was made and an item kept before is
  /// given by book step 8, else that of its earliest booking,
  /// else this month (an item read with neither, as a test's book or
  /// the preview's makes it), or that of a day 恢復 brought back before
  /// them ([Recurring.openFrom]). A day before it was never asked for,
  /// and is not now; every day from it on that is neither booked nor let
  /// go is, however long ago (a day 恢復 brings back included).
  DateTime firstOpenMonth(Recurring item) {
    // Exception to as-of-today: a booking written ahead, 預定, still books
    // its day.
    final booked = _entries.ofRecurring(item.id);
    var from =
        item.firstMonth ?? (booked.isEmpty ? _today() : booked.first.date);
    final back = item.openFrom;
    if (back != null && back.isBefore(from)) from = back;
    return DateTime.utc(from.year, from.month);
  }

  /// The day each booking of [item] settles, by the booking's id: the
  /// days it falls due (those let go left out) from its first open month
  /// to the month after the later of its latest booking and today, each
  /// taken by one booking at most. In turn, so no booking takes the day
  /// another is nearer to:
  /// - one dated on a day it falls due takes it;
  /// - one dated in the month of a day left, paid early or late, takes the
  ///   earliest, or one of the month before when it slipped past its end
  ///   ([slipDays]);
  /// - any other, the day it was paid ahead for in the month after, or the
  ///   nearest left before it ([_furtherOff]).
  ///
  /// A booking with none left settles nothing ([unmatched]): one too many,
  /// or one of a schedule the item had before, never takes a day the next
  /// period still has to pay.
  Map<String, DateTime> settled(Recurring item) => _cache.remember(
    ('settled', item, _today()),
    () => _settled(item),
    // The item comes in as an argument: its own changes are not read.
    reads: const {Topic.recurring},
  );

  Map<String, DateTime> _settled(Recurring item) {
    // Exception to as-of-today: a booking written ahead, 預定, still books
    // its day.
    final booked = _entries.ofRecurring(item.id);
    if (booked.isEmpty) return const {};
    final first = firstOpenMonth(item);
    final latest = booked.last.date.isAfter(_today())
        ? booked.last.date
        : _today();
    final open = <DateTime>{
      for (final m in monthStarts(first, monthStart(latest, 1)))
        ...item.dueIn(m.year, m.month),
    };
    // Most are, so these are looked up, not searched for.
    final taken = {
      for (final e in booked)
        if (open.remove(e.date)) e.id: e.date,
    };
    final left = _without(booked, taken);
    final near = _each(
      left,
      open,
      (date, day) =>
          _sameMonth(date, day) ||
          (monthStart(day) == monthStart(date, -1) &&
              date.difference(day).inDays <= slipDays),
    );
    return {...taken, ...near, ..._furtherOff(_without(left, near), open)};
  }

  static bool _sameMonth(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month;

  /// The day of [open] each booking of [left] settles in another month: the
  /// one it was paid ahead for, when it is dated in the last [slipDays]
  /// days of the month before, less than a month ahead, and that day has
  /// come; else the nearest before it. Paid ahead only when every one of
  /// [left] then finds its day: bookings that stand for nothing beside it
  /// say the item had another schedule, and one of that schedule paid
  /// nothing ahead.
  Map<String, DateTime> _furtherOff(List<Entry> left, Set<DateTime> open) {
    bool before(DateTime date, DateTime day) => day.isBefore(date);
    final free = open.toSet();
    final ahead = _each(
      left,
      free,
      (date, day) =>
          monthStart(day) == monthStart(date, 1) &&
          monthStart(day).difference(date).inDays <= slipDays &&
          day.difference(date).inDays < 28 &&
          !day.isAfter(_today()),
    );
    final rest = _without(left, ahead);
    final late = _each(rest, free, before);
    return late.length == rest.length
        ? {...ahead, ...late}
        : _each(left, open, before);
  }

  /// The day of [open] nearest each of [bookings] in order ([nearestDay]),
  /// by its id, of those it [may] settle, taken out of [open].
  static Map<String, DateTime> _each(
    List<Entry> bookings,
    Set<DateTime> open,
    bool Function(DateTime date, DateTime day) may,
  ) {
    final found = <String, DateTime>{};
    for (final e in bookings) {
      final day = nearestDay(e.date, open.where((d) => may(e.date, d)));
      if (day == null) continue;
      open.remove(day);
      found[e.id] = day;
    }
    return found;
  }

  static List<Entry> _without(
    List<Entry> bookings,
    Map<String, DateTime> found,
  ) => [
    for (final e in bookings)
      if (!found.containsKey(e.id)) e,
  ];

  /// The bookings of [item] that settle none of its days ([settled]),
  /// oldest first.
  List<Entry> unmatched(Recurring item) {
    final taken = settled(item);
    return [
      for (final e in bookingsOf(item))
        if (!taken.containsKey(e.id)) e,
    ];
  }

  /// How many days into the next month a booking may slip and still
  /// stand for a day of the month before: a charge taken on
  /// the next business day.
  static const slipDays = 7;

  /// Of [days], the one a booking dated [date] stands for: [date] itself,
  /// else one of the month before at most [slipDays] earlier (it slipped
  /// past the month's end), else the earliest in its month, else the
  /// nearest (the earlier of two as near); null when there are none.
  static DateTime? nearestDay(DateTime date, Iterable<DateTime> days) {
    DateTime? best;
    final before = monthStart(date, -1);
    int rank(DateTime d) {
      if (d == date) return 0;
      if (d.year == before.year &&
          d.month == before.month &&
          date.difference(d).inDays <= slipDays) {
        return 1;
      }
      return d.year == date.year && d.month == date.month ? 2 : 3;
    }

    for (final d in days) {
      final b = best;
      if (b == null) {
        best = d;
        continue;
      }
      final (rd, rb) = (rank(d), rank(b));
      if (rd != rb) {
        if (rd < rb) best = d;
        continue;
      }
      final gap = rd == 2
          ? d.compareTo(b)
          : d.difference(date).abs().compareTo(b.difference(date).abs());
      if (gap < 0 || (gap == 0 && d.isBefore(b))) best = d;
    }
    return best;
  }

  /// Every entry booking [item], oldest day first and within a day in
  /// the order written ([EntryReader.ofRecurring]).
  List<Entry> bookingsOf(Recurring item) =>
      // Exception to as-of-today: a booking written ahead, 預定, among them.
      _entries.ofRecurring(item.id);

  /// The days [item] falls due that a booking settles, each with it.
  Map<DateTime, Entry> bookedDays(Recurring item) {
    final byId = {
      // Exception to as-of-today: looked up by id.
      for (final e in _entries.ofRecurring(item.id)) e.id: e,
    };
    return {
      for (final MapEntry(key: id, value: day) in settled(item).entries)
        day: byId[id]!,
    };
  }

  /// The first day [item] falls due and is not yet booked or let go,
  /// from its first open month to the end of this one: every period
  /// missed while the app was not opened, however long, and none from
  /// before what was first booked.
  DateTime? pendingDate(Recurring item) => _cache.remember(
    ('pending', item, _today()),
    () {
      if (!item.active) return null;
      final end = monthEnd(_today().year, _today().month);
      final days = unpostedDates(item, from: firstOpenMonth(item), to: end);
      return days.isEmpty ? null : days.first;
    },
    // The item comes in as an argument: its own changes are not read.
    reads: const {Topic.recurring},
  );

  /// Every day from [from] to [to] (both counted) [item] falls due and is
  /// not booked, let go or already entered by hand ([enteredByHand]),
  /// earliest first; none for a paused item, and none before its first
  /// open month. The same days [pendingDate] counts, so what the
  /// reminders and the calendar say is still to book is what the
  /// recurring page says.
  List<DateTime> unpostedDates(
    Recurring item, {
    required DateTime from,
    required DateTime to,
  }) {
    if (!item.active) return const [];
    final open = firstOpenMonth(item);
    final booked = settled(item).values.toSet();
    final found = <DateTime>[];
    for (final month in monthStarts(from.isBefore(open) ? open : from, to)) {
      for (final d in item.dueIn(month.year, month.month)) {
        if (!d.isBefore(from) &&
            !d.isAfter(to) &&
            !booked.contains(d) &&
            enteredByHand(item, d) == null) {
          found.add(d);
        }
      }
    }
    return found;
  }

  /// The entry written by hand on [day] that stands for [item]'s booking
  /// of it: linked to no recurring item, on the item's account, of
  /// its kind (spending or income), amount and category, and of its shop
  /// when it names one, dated that very day. The shop is compared as a
  /// search compares words ([ShopMatch.typed]), and an
  /// entry naming no shop stands for an item naming one too, at the
  /// lowest rank, as before the shop was compared: a
  /// month written by hand that way still counts. Each entry stands for
  /// one item's day only: the items due that day and not
  /// yet booked take them in a fixed order, those running before paused
  /// ones, those naming a shop first, then by id; an entry naming no
  /// shop goes to an item naming one only once every item has taken its
  /// own. Null when there is none: the day is still to book.
  Entry? enteredByHand(Recurring item, DateTime day) => _byHand(day)[item.id];

  /// Which entry written by hand on [day] stands for which item's
  /// booking ([enteredByHand]), by item id.
  Map<String, Entry> _byHand(DateTime day) {
    final hand = [
      // Exception to as-of-today: a booking written ahead, 預定, still
      // books its day.
      for (final e in _entries.onDay(day))
        if (e.recurring == null) e,
    ];
    if (hand.isEmpty) return const {};
    hand.sort((a, b) => a.id.compareTo(b.id));
    int rank(Recurring r) => (r.active ? 0 : 2) + (r.merchant.isEmpty ? 1 : 0);
    final items =
        [
          for (final r in _recurring.all)
            if (r.dueIn(day.year, day.month).contains(day) &&
                !settled(r).values.contains(day))
              r,
        ]..sort((a, b) {
          final byRank = rank(a).compareTo(rank(b));
          return byRank != 0 ? byRank : a.id.compareTo(b.id);
        });
    final claimed = <String, Entry>{};
    final taken = <String>{};
    // First each item's own entries; then, lowest, an entry naming no
    // shop for an item naming one.
    for (final loose in [false, true]) {
      for (final r in items) {
        if (claimed.containsKey(r.id)) continue;
        if (loose && r.merchant.isEmpty) continue;
        final type = r.income ? EntryType.income : EntryType.expense;
        for (final e in hand) {
          if (!taken.contains(e.id) &&
              e.type == type &&
              e.account == r.account &&
              e.amount == r.amount &&
              e.category == r.category &&
              (loose
                  ? ShopMatch.typed.same(e.merchant, '')
                  : ShopMatch.typed.same(r.merchant, '') ||
                        ShopMatch.typed.same(e.merchant, r.merchant))) {
            claimed[r.id] = e;
            taken.add(e.id);
            break;
          }
        }
      }
    }
    return claimed;
  }

  /// The entries written by hand that stand for days of [item] from its
  /// first open month up to [to] ([enteredByHand]), earliest first: what
  /// `RecurringCommands.bookDue` links to it.
  List<Entry> enteredByHandUpTo(Recurring item, DateTime to) => [
    for (final month in monthStarts(firstOpenMonth(item), to))
      for (final d in item.dueIn(month.year, month.month))
        if (!d.isAfter(to)) ?enteredByHand(item, d),
  ];

  /// The next day [item] falls due, this month or later: however far
  /// apart its dates are.
  DateTime? nextDate(Recurring item) {
    final pending = pendingDate(item);
    if (pending != null) return pending;
    if (!item.active) return null;
    final next = monthStart(_today(), 1);
    for (final d in item.datesFrom(next, count: 2)) {
      if (!item.skipped.contains(d)) return d;
    }
    return null;
  }

  /// Active items whose day has come but are not yet booked.
  List<Recurring> get due => [
    for (final r in _recurring.all)
      if (pendingDate(r) case final d? when !d.isAfter(_today())) r,
  ];

  /// Active items still to come this month, soonest first.
  List<Recurring> get upcoming {
    final rows = [
      for (final r in _recurring.all)
        if (pendingDate(r) case final d? when d.isAfter(_today())) (r, d),
    ]..sort((a, b) => a.$2.compareTo(b.$2));
    return [for (final (r, _) in rows) r];
  }

  /// The day of its recurring item [e] settles ([settled]); null for an
  /// entry booking none, or none of the days it falls due.
  DateTime? dueDayOf(Entry e) {
    final id = e.recurring;
    if (id == null) return null;
    final item = _recurring.byId(id);
    if (item == null) return null;
    return settled(item)[e.id];
  }

  /// Whether [item] has a rate to count it in NT$ by: one kept in NT$,
  /// or in a currency with a rate for today ([worth]).
  bool rated(Recurring item) => _atHomeToday(item) != null;

  /// [item]'s amount in whole NT$ at today's rate; 0 without one. The
  /// rate is the one net worth counts a balance of it at today
  /// (`MarketDataReader.rateOn`): today's board, else the nearest
  /// earlier day's kept, else the last kept, so a currency only the
  /// dated table still keeps is counted here as it is there.
  int worth(Recurring item) => _atHomeToday(item) ?? 0;

  int? _atHomeToday(Recurring item) => _market.toHomeOn(
    item.amount,
    _accounts.resolve(item.account).currency,
    _today(),
  );

  /// The entry that books [item] on [day] (the day 入帳 was
  /// pressed for on the calendar), else on its pending day, or today if
  /// that is later, for the composer to show before it is saved. A
  /// foreign one is worth at home what the rate of its day makes it:
  /// that day's board, else the nearest earlier day's kept, else,
  /// booked today, today's. A day gone by before any board kept is left
  /// without, for the person to fill in, and the automatic booking
  /// leaves it to them.
  Entry booking(Recurring item, {DateTime? day}) {
    final date = _bookedOn(item, day);
    final currency = _accounts.resolve(item.account).currency;
    final rate = rateFound(item, day: day);
    return Entry(
      id: '',
      date: date,
      type: item.income ? EntryType.income : EntryType.expense,
      amount: item.amount,
      account: item.account,
      category: item.category,
      note: item.name,
      recurring: item.id,
      merchant: item.merchant,
      home: switch (rate) {
        null => null,
        final found when found.isTodays && date != _today() => null,
        _ => _market.toHomeOn(item.amount, currency, date),
      },
    );
  }

  /// How the rate [booking] works [item] out at on [day] was found
  /// (`MarketDataReader.rateOn`); null for an item in NT\$ or
  /// without any rate. [FoundOn.todayEarlierTooOld] for a day gone by
  /// whose nearest earlier board is too old to take: the booking is left
  /// without its worth at home, and why is said.
  FoundOn? rateFound(Recurring item, {DateTime? day}) {
    final currency = _accounts.resolve(item.account).currency;
    if (currency == homeCode) return null;
    return _market.rateOn(currency, _bookedOn(item, day))?.found;
  }

  /// The day [booking] books [item] on: [day], else its pending day, else
  /// today, never after today.
  DateTime _bookedOn(Recurring item, DateTime? day) {
    final pending = day ?? pendingDate(item) ?? _today();
    return pending.isAfter(_today()) ? _today() : pending;
  }
}
