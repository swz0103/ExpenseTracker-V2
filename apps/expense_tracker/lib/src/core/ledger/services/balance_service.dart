import 'package:core/money/price.dart' show timesPrice;

import '../cache/query_cache.dart';
import 'tracked_readers.dart';
import '../card_cycle.dart';
import '../models/models.dart';
import '../repositories/account_repository.dart';
import '../repositories/entry_repository.dart';
import '../repositories/holding_repository.dart';
import '../repositories/market_data_repository.dart';
import 'dated_worth.dart';

import 'package:core/foundation_values.dart' show BusinessDate, startOfWeek;
import 'package:core/time/utc_days.dart';

/// Balances and worth: each account's on any day, what is owned and owed
/// in all, and how an account moved week by week.
final class BalanceService {
  BalanceService({
    required EntryReader entries,
    required AccountReader accounts,
    required HoldingReader holdings,
    required MarketDataReader market,
    required this._cache,
    required this._today,
  }) : _entries = TrackedEntryReader(entries, _cache),
       _accounts = TrackedAccountReader(accounts, _cache),
       _holdings = TrackedHoldingReader(holdings, _cache),
       _market = TrackedMarketDataReader(market, _cache);

  final EntryReader _entries;
  final AccountReader _accounts;
  final HoldingReader _holdings;
  final MarketDataReader _market;
  final QueryCache _cache;
  final DateTime Function() _today;

  /// What [e] does to [account]'s balance as of today.
  int effect(Entry e, String account) => _effect(e, account, _today());

  /// What [e] does to [account] by the end of [at].
  int _effect(Entry e, String account, DateTime at) =>
      _effectOn(_accounts.resolve(e.account), e, account, at);

  /// [_effect], with the account [e] is paid from, [from], already found.
  int _effectOn(Account from, Entry e, String account, DateTime at) {
    var change = 0;
    if (e.account == account) {
      change += switch (e.type) {
        EntryType.income => e.amount,
        EntryType.buy || EntryType.sell || EntryType.dividend => e.settlement,
        EntryType.transfer => -(e.amount + e.fee),
        EntryType.expense => -from.billed(e, at),
      };
      for (final (day, billed) in _cancelled(from, e)) {
        if (countsOn(day, at)) change -= billed;
      }
    }
    if (e.type == EntryType.transfer && e.to == account) change += e.arrived;
    return change;
  }

  /// What the refund [e], kept on [from], changes of what [from] is billed
  /// for the purchase in instalments it gives back (`cancelledBy`); empty
  /// for any other entry.
  List<(DateTime, int)> _cancelled(Account from, Entry e) {
    final of = e.refundOf;
    if (of == null || from.kind != AccountKind.card) return const [];
    final purchase = _entries.byId(of);
    if (purchase == null || purchase.installments < 2) return const [];
    return from.cancelledBy(e, purchase, _entries.refundsOf(of));
  }

  /// What of the purchase in instalments [e] is still to be billed after
  /// today, its refunds by today having cancelled what they did: what
  /// the card's balance today does not hold of it yet.
  int stillToBill(Entry e) => _accounts
      .resolve(e.account)
      .stillToBill(e, _entries.refundsOf(e.id), _today());

  /// What the next statement after today bills of the purchase in
  /// instalments [e], its refunds by today having cancelled what they
  /// did, as [stillToBill] reads them (review 48 #3).
  int nextBilled(Entry e) => _accounts
      .resolve(e.account)
      .nextBilled(e, _entries.refundsOf(e.id), _today());

  /// The balance of [account] at the end of [until], or of today.
  int balance(String account, {DateTime? until}) {
    final end = until ?? _today();
    return _cache.remember((
      'balance',
      account,
      end,
    ), () => _balanceOn(account, end));
  }

  /// The balance of [account] once every entry dated ahead has come: at
  /// the end of the last day an entry may be dated on ([latestEntryDay]),
  /// or of the day of its last entry when that is later still (review
  /// 36: a clock set forward and corrected, or a restore, can leave one
  /// beyond the cap). What archiving a person judges (DEB-01): a lend
  /// dated next week leaves money owed though today's balance is nothing.
  int finalBalance(String account) {
    final cap = latestEntryDay(_today());
    final last = _lastDay(account);
    return balance(
      account,
      until: last != null && last.isAfter(cap) ? last : cap,
    );
  }

  /// The day [account]'s last entry dated ahead is on, however far, or
  /// today when none is: the day a settlement before archiving is dated
  /// (D120), so it comes as a planned entry once what is dated ahead has
  /// come and today's balance never shows the opposite of what is left.
  DateTime lastDayAhead(String account) {
    final today = _today();
    final last = _lastDay(account);
    return last != null && last.isAfter(today) ? last : today;
  }

  /// The day of [account]'s last entry, either end of a transfer; null
  /// when it has none.
  DateTime? _lastDay(String account) =>
      // Exception to as-of-today: it looks for the entries dated ahead.
      _entries.ofAccount(account).lastOrNull?.date;

  /// The balance of [account] at the end of [end], as [balance] works it
  /// out, but not kept: for a pass over many days, such as the journal's
  /// check, which would fill the cache with answers no screen asks.
  int balanceThrough(String account, DateTime end) => _balanceOn(account, end);

  int _balanceOn(String account, DateTime end) {
    final running = _cache.remember((
      'running',
      account,
    ), () => _runningOf(account));
    var total = _accounts.resolve(account).opening;
    return total + running.until(end);
  }

  /// The entries paid from or into [account], newest first: from the
  /// index the entries keep by account, rather than a pass over every
  /// entry.
  List<Entry> entriesOf(String account) =>
      // Exception to as-of-today: the account's list shows 預定 entries marked.
      List.unmodifiable(_entries.ofAccount(account).reversed);

  /// The day of [loan]'s first payment (D131): as its terms keep it, else
  /// the day of the first payment into it; null without either.
  DateTime? loanStart(Account loan) =>
      _accounts.loanOf(loan.id)?.start ?? loanFirstPaid(loan.id);

  /// The day of the first payment into [loan]; null before any.
  DateTime? loanFirstPaid(String loan) {
    // Exception to as-of-today: a payment dated ahead still starts it.
    for (final e in _entries.ofAccount(loan)) {
      if (e.to == loan) return e.date;
    }
    return null;
  }

  /// The payments into [loan] booked by today with their interest apart
  /// (D131: the transfer's fee, spent under a category), each its day and the principal it
  /// paid back, in the loan's currency: what the months left of its term
  /// are counted from (review 62, 1; review 69, 1; review 73, 1).
  List<({DateTime day, int amount})> loanPaid(String loan) =>
      _loanPaid(loan, split: true);

  /// The payments into [loan] booked by today with no interest apart, as
  /// before D131 (review 76, 4): each its day and what it paid in, the
  /// interest perhaps inside, which the count estimates from the loan's
  /// schedule.
  List<({DateTime day, int amount})> loanPaidWhole(String loan) =>
      _loanPaid(loan, split: false);

  /// What the book says of [loan] today ([LoanStanding], D144), from
  /// which the loans module's `LoanProgress.of` makes the one count its
  /// page, its 每月約, the 記一筆還款 draft, the composer and the
  /// account form read. [terms], [start] and [borrowed] in place of the
  /// loan's own, as a form being filled in has them.
  LoanStanding loanStanding(
    Account loan, {
    LoanTerms? terms,
    DateTime? start,
    int? borrowed,
  }) {
    final kept = terms ?? _accounts.loanOf(loan.id);
    return LoanStanding(
      owed: -balance(loan.id),
      rate: kept?.rate,
      months: kept?.months,
      repay: kept?.repay ?? LoanRepay.even,
      start: start ?? loanStart(loan),
      today: _today(),
      anchor: kept?.anchor,
      marks: loanMarks(loan.id),
      unmarked: loanUnmarked(loan.id),
      paid: loanPaid(loan.id),
      whole: loanPaidWhole(loan.id),
      since: kept?.changedOn,
      borrowed: borrowed ?? loan.principal,
      prepay: kept?.prepay,
    );
  }

  /// The repayments into [loan] that say which period they paid (D144):
  /// each its day and that period. Those dated ahead are left to the
  /// count, which passes over them.
  List<({DateTime day, int period})> loanMarks(String loan) => [
    // Exception to as-of-today: the count passes over one dated ahead.
    for (final e in _entries.ofAccount(loan))
      if (e.to == loan && e.loanPeriod != null)
        (day: e.date, period: e.loanPeriod!),
  ];

  /// The repayments into [loan] that say no period (review 82, 1): each
  /// its day, what it paid back, and whether it was booked whole, its
  /// interest inside (no fee apart, review 84, 6); the count reads them
  /// by the month, a period for each period's worth.
  List<({DateTime day, int amount, bool whole})> loanUnmarked(String loan) => [
    // Exception to as-of-today: the count passes over one dated ahead.
    for (final e in _entries.ofAccount(loan))
      if (e.to == loan && e.loanPeriod == null)
        (day: e.date, amount: e.received ?? e.amount, whole: e.feeAs == null),
  ];

  List<({DateTime day, int amount})> _loanPaid(
    String loan, {
    required bool split,
  }) {
    final today = _today();
    return [
      // Exception to as-of-today: one dated ahead is passed over here.
      // The amount is the principal paid back (review 73, 1).
      for (final e in _entries.ofAccount(loan))
        if (e.to == loan &&
            !e.date.isAfter(today) &&
            (e.feeAs != null) == split)
          (day: e.date, amount: e.received ?? e.amount),
    ];
  }

  /// What came into [account] and what left it in [month] (the month of
  /// that day), each as a positive amount in its currency, as of today:
  /// the changes of its balance on the days of the month, so a purchase
  /// in instalments leaves as its statements bill it.
  ({int inflow, int outflow}) flowOf(String account, DateTime month) {
    final today = _today();
    return _cache.remember(
      ('flow', account, month.year, month.month, today),
      () {
        var inflow = 0;
        var outflow = 0;
        final first = DateTime.utc(month.year, month.month);
        final last = monthEnd(month.year, month.month);
        for (final (day, change) in _runningOf(
          account,
        ).changesIn(first, last)) {
          if (!countsOn(day, today)) continue;
          if (change > 0) {
            inflow += change;
          } else {
            outflow -= change;
          }
        }
        return (inflow: inflow, outflow: outflow);
      },
    );
  }

  /// Each account's [_Running] as last built, with the account and the
  /// version of its entries it was built from ([EntryReader.versionOf]).
  /// Any change to the entries throws away the cached answers of every
  /// account; this keeps those of the accounts the change did not touch,
  /// so a save costs the accounts it moves, not every account's entries
  /// again (with 100,000 entries, every account was rebuilt per save).
  final _built = <String, (int, Account, _Running)>{};

  /// [_Running] for [id], only for an account asked about: built from
  /// its entries already in date order the first time, then brought up
  /// to date with each change of them ([EntryReader.changesOf]), a change
  /// costing the changes dated after it rather than every entry of the
  /// account (review 93, R93-1: 36 ms a save at 100,000 entries). Built
  /// again when the changes were not followed, or one of them is a
  /// purchase in instalments or a card's refund, billed apart
  /// ([_buildRunning]).
  _Running _runningOf(String id) {
    final own = _accounts.resolve(id);
    final version = _entries.versionOf(id);
    if (_built[id] case (final was, final from, final kept)
        when identical(from, own)) {
      if (was == version) return kept;
      if (_entries.changesOf(id, was) case final changes?
          when _patch(kept, changes, id, own)) {
        _built[id] = (version, own, kept);
        return kept;
      }
    }
    final running = _buildRunning(id, own);
    _built[id] = (version, own, running);
    return running;
  }

  /// Brings [running], [id]'s as it stood, up to date with [changes], as
  /// [_buildRunning] would build it from the entries now: each entry's
  /// effect added on its day or taken away from it. False, with [running]
  /// left as it was, when one of them is billed apart (a purchase in
  /// instalments, a card's refund, which may cancel some) or its effect
  /// is not found to take away: [running] is built again then.
  bool _patch(
    _Running running,
    List<EntryChange> changes,
    String id,
    Account own,
  ) {
    final effects = <(int, int, bool)>[];
    for (final (:entry, :added) in changes) {
      final from = entry.account == id;
      final into = entry.type == EntryType.transfer && entry.to == id;
      if (!from && !into) continue;
      if (entry.type == EntryType.expense && entry.installments > 1) {
        if (from) return false;
        continue;
      }
      if (from && entry.refundOf != null && own.kind == AccountKind.card) {
        return false;
      }
      effects.add((
        entry.date.microsecondsSinceEpoch,
        _effectOn(own, entry, id, entry.date),
        added,
      ));
    }
    // Every removal found before any change is made.
    final undo = <void Function()>[];
    for (final (day, change, added) in effects) {
      if (added) {
        undo.add(running.add(day, change));
      } else if (running.take(day, change) case final back?) {
        undo.add(back);
      } else {
        for (final step in undo.reversed) {
          step();
        }
        return false;
      }
    }
    return true;
  }

  _Running _buildRunning(String id, Account own) {
    final days = <int>[];
    final changes = <int>[];
    // Instalments, each billed when its statement closes: few, and out of
    // the entries' order, so sorted apart and merged in.
    final steps = <(int, int)>[];
    // Exception to as-of-today: every change is kept on its day; a balance
    // counts those that count on its own ([_Running.until]).
    for (final e in _entries.ofAccount(id)) {
      final from = e.account == id;
      final into = e.type == EntryType.transfer && e.to == id;
      if (!from && !into) continue;
      if (e.type == EntryType.expense && e.installments > 1) {
        if (from) {
          for (final (day, share) in own.billingSteps(e)) {
            steps.add((day.microsecondsSinceEpoch, -share));
          }
        }
        continue;
      }
      // A refund cancelling instalments: what it cancels is billed on
      // the days the rule says, apart from the refund itself.
      final cancelled = from ? _cancelled(own, e) : const <(DateTime, int)>[];
      if (cancelled.isNotEmpty) {
        steps.add((e.date.microsecondsSinceEpoch, e.amount));
        for (final (day, billed) in cancelled) {
          steps.add((day.microsecondsSinceEpoch, -billed));
        }
        continue;
      }
      // Anything but an instalment purchase has its full effect at once.
      days.add(e.date.microsecondsSinceEpoch);
      changes.add(_effectOn(own, e, id, e.date));
    }
    steps.sort((a, b) => a.$1.compareTo(b.$1));
    final running = _Running();
    var total = 0;
    var i = 0;
    var k = 0;
    while (i < days.length || k < steps.length) {
      final int day;
      if (k == steps.length || (i < days.length && days[i] <= steps[k].$1)) {
        day = days[i];
        total += changes[i++];
      } else {
        day = steps[k].$1;
        total += steps[k++].$2;
      }
      running.days.add(day);
      running.totals.add(total);
    }
    return running;
  }

  /// The balance of [a] in whole NT$, held at the bank's buying rate and
  /// owed at its selling rate (D59); 0 for a foreign account without a
  /// rate, which [unrated] lists. [until] a day, at that day's rates
  /// (D58: that day's board, else the nearest earlier day's, else
  /// today's).
  int worthOf(Account a, {DateTime? until}) {
    final held = balance(a.id, until: until);
    return (until == null
            ? _market.valueAtHome(held, a.currency)
            : _market.valueAtHomeOn(held, a.currency, until)) ??
        0;
  }

  /// Counted foreign accounts left out of the totals for want of a rate;
  /// not an archived one holding nothing, which leaves nothing out
  /// (review 51 5).
  List<Account> get unrated => [
    for (final a in _accounts.all)
      if (a.foreign &&
          a.inNetWorth &&
          _market.rateOf(a.currency) == null &&
          !(a.archived && balance(a.id) == 0))
        a,
  ];

  /// What the book is worth at the end of [day], and what it is made of:
  /// the one net worth every screen shows (D63), the accounts' hero, its
  /// change since last month, the overview's chart and the reports. Each
  /// counted account stands on the side its balance is on, whatever its
  /// kind: a card or a loan paid past what it owed is money held, a bank
  /// account overdrawn is owed, and a foreign one counts at that day's
  /// rates (D58). The shares then held, those of a stock sold since
  /// included (D105), count at that day's close in that day's shares,
  /// else at the nearest earlier day's (D58, `datedWorth`); at today's
  /// price in today's shares when that is the latest close, or none so
  /// early is kept (D109).
  NetWorth netWorth(DateTime day) {
    var invested = 0;
    for (final h in _holdings.every) {
      invested +=
          datedWorth(
            holdings: _holdings,
            market: _market,
            code: h.code,
            day: day,
            counted: _holdings.sharesCountedOn(h.code, day),
          ) ??
          timesPrice(_holdings.sharesOn(h.code, day), h.price);
    }
    var saved = 0;
    var lent = 0;
    var owed = 0;
    final heldBy = <String, int>{};
    final owedBy = <String, int>{};
    for (final a in _accounts.all) {
      if (!a.inNetWorth) continue;
      final worth = worthOf(a, until: day);
      if (worth < 0) {
        owed -= worth;
        owedBy[a.id] = -worth;
      } else if (a.kind == AccountKind.receivable) {
        lent += worth;
        if (worth > 0) heldBy[a.id] = worth;
      } else {
        saved += worth;
        if (worth > 0) heldBy[a.id] = worth;
      }
    }
    return NetWorth(
      saved: saved,
      invested: invested,
      lent: lent,
      owed: owed,
      heldBy: heldBy,
      owedBy: owedBy,
    );
  }

  /// [netWorth] at the end of [day], as one sum.
  int netWorthAt(DateTime day) => netWorth(day).net;

  /// What every counted account holds today, plus investments: the
  /// held side of [netWorth].
  int get assets => netWorth(_today()).held;

  /// What is owed on cards today, as a positive amount: the cards' part
  /// of what [netWorth] counts owed.
  int get cardDebt => _owed(AccountKind.card);

  /// What is owed on loans today, as a positive amount: the loans' part
  /// of what [netWorth] counts owed.
  int get loanDebt => _owed(AccountKind.loan);

  /// What [netWorth] counts owed today on the accounts of [kind]: the
  /// one side rule (review 51 5).
  int _owed(AccountKind kind) {
    var total = 0;
    for (final MapEntry(key: id, value: owed) in netWorth(
      _today(),
    ).owedBy.entries) {
      if (_accounts.byId(id)?.kind == kind) total += owed;
    }
    return total;
  }

  /// The change of [account] in each of the [weeks] calendar weeks
  /// ending with this one, oldest first, with the Sunday each starts on.
  List<(DateTime, int)> weeklyChanges(String account, {int weeks = 4}) =>
      _cache.remember((
        'weekly',
        account,
        weeks,
        _today(),
      ), () => _weeklyChanges(account, weeks));

  /// How [account]'s balance moved in each week: from the end of the day
  /// before it to the end of its last day, or of today for this week.
  List<(DateTime, int)> _weeklyChanges(String account, int weeks) {
    final today = _today();
    final first = startOfWeek(BusinessDate.of(today)).asUtcMidnight
        .subtract(Duration(days: 7 * (weeks - 1)));
    final running = _runningOf(account);
    final result = <(DateTime, int)>[];
    for (var w = 0; w < weeks; w++) {
      final start = first.add(Duration(days: 7 * w));
      final last = start.add(const Duration(days: 6));
      final end = last.isAfter(today) ? today : last;
      final change =
          running.until(end) -
          running.until(start.subtract(const Duration(days: 1)));
      result.add((start, change));
    }
    return result;
  }
}

/// What a book is worth on a day ([BalanceService.netWorth]), by side:
/// what is held, in accounts ([saved]), in shares ([invested]) and lent
/// to people ([lent]), and what is [owed], each in whole NT$ and none
/// below zero.
final class NetWorth {
  const NetWorth({
    required this.saved,
    required this.invested,
    required this.lent,
    required this.owed,
    this.heldBy = const {},
    this.owedBy = const {},
  });

  final int saved;
  final int invested;
  final int lent;
  final int owed;

  /// What each counted account holding money holds, by its id: the
  /// accounts [saved] and [lent] are made of, whatever their kind, a card
  /// or loan paid past what it owed and an archived account included
  /// (review 51 2).
  final Map<String, int> heldBy;

  /// What each counted account owing money owes, as a positive amount, by
  /// its id: what [owed] is made of.
  final Map<String, int> owedBy;

  /// Everything held.
  int get held => saved + invested + lent;

  /// What is held less what is owed.
  int get net => held - owed;
}

/// One account's changes in date order with the balance up to each of
/// them, so a balance on any day is one search. A purchase in instalments
/// is a change on each day one of its statements closes.
final class _Running {
  /// Each change's day, as microseconds since the epoch, in order.
  final days = <int>[];
  final totals = <int>[];

  /// Each change's day and amount from [first] to [last], both days
  /// included, in order: found by a search, not a pass over every change.
  Iterable<(DateTime, int)> changesIn(DateTime first, DateTime last) sync* {
    final from = _firstAtOrAfter(first.microsecondsSinceEpoch);
    final to = _firstAtOrAfter(last.microsecondsSinceEpoch + 1);
    for (var i = from; i < to; i++) {
      yield (
        DateTime.fromMicrosecondsSinceEpoch(days[i], isUtc: true),
        totals[i] - (i == 0 ? 0 : totals[i - 1]),
      );
    }
  }

  /// Adds a change of [change] on [day] (microseconds), after those
  /// already on that day, and returns what takes it away again.
  void Function() add(int day, int change) {
    final at = _firstAtOrAfter(day + 1);
    days.insert(at, day);
    totals.insert(at, (at == 0 ? 0 : totals[at - 1]) + change);
    _shift(at + 1, change);
    return () {
      days.removeAt(at);
      totals.removeAt(at);
      _shift(at, -change);
    };
  }

  /// Takes away a change of [change] on [day] (microseconds), the last of
  /// that day's, and returns what puts it back; null when that day has
  /// none.
  void Function()? take(int day, int change) {
    final first = _firstAtOrAfter(day);
    for (var at = _firstAtOrAfter(day + 1) - 1; at >= first; at--) {
      if (totals[at] - (at == 0 ? 0 : totals[at - 1]) != change) continue;
      days.removeAt(at);
      totals.removeAt(at);
      _shift(at, -change);
      return () {
        days.insert(at, day);
        totals.insert(at, (at == 0 ? 0 : totals[at - 1]) + change);
        _shift(at + 1, change);
      };
    }
    return null;
  }

  /// Adds [change] to every total from [from] on.
  void _shift(int from, int change) {
    if (change == 0) return;
    for (var i = from; i < totals.length; i++) {
      totals[i] += change;
    }
  }

  /// The place of the first change on or after [day] (microseconds).
  int _firstAtOrAfter(int day) {
    var low = 0;
    var high = days.length;
    while (low < high) {
      final middle = (low + high) >> 1;
      if (days[middle] < day) {
        low = middle + 1;
      } else {
        high = middle;
      }
    }
    return low;
  }

  /// The change of the entries that count on [day] ([countsOn]): those
  /// on or before it, so a balance as of today leaves 預定 entries out
  /// until their day (D25).
  int until(DateTime day) {
    var low = 0;
    var high = days.length;
    while (low < high) {
      final middle = (low + high) >> 1;
      final at = DateTime.fromMicrosecondsSinceEpoch(days[middle], isUtc: true);
      if (!countsOn(at, day)) {
        high = middle;
      } else {
        low = middle + 1;
      }
    }
    return low == 0 ? 0 : totals[low - 1];
  }
}
