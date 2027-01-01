import 'package:core/percent/percent.dart' show divideRounded;
import 'package:core/time/utc_days.dart';

import '../cache/topic.dart';
import '../models/models.dart';
import '../repositories/account_repository.dart';
import '../repositories/entry_repository.dart';
import '../repositories/market_data_repository.dart';
import 'balance_service.dart';

/// The net worth at the end of a day.
typedef WorthPoint = ({DateTime day, int value});

/// Keeps what is worked out under a key until a topic it read changes:
/// `Ledger.remember`.
typedef Remember = T Function<T>(
  Object key,
  T Function() make, {
  required Set<Topic> reads,
});

/// The net worth over time: the line of 淨資產, why it moved over a
/// stretch of days, and how fast it grows.
///
/// Every value is [BalanceService.netWorth] on its day, the one net worth
/// the accounts page and the reports show; nothing here values an account
/// or a share again. What moved it is read from the entries, a month at a
/// time and kept with the month's list, so a save reads its month again
/// and not the whole book.
final class WorthTrend {
  const WorthTrend({
    required this.balances,
    required this.today,
    required this._entries,
    required this._accounts,
    required this._market,
    required this._remember,
  });

  final BalanceService balances;
  final DateTime today;
  final EntryReader _entries;
  final AccountReader _accounts;
  final MarketDataReader _market;
  final Remember _remember;

  /// What every answer here rests on.
  static const _reads = {Topic.entries, Topic.accounts, Topic.market};

  /// Up to this many days a line has a point for each day.
  static const _daily = 100;

  /// Up to this many days it has one a week, then one a month: at most
  /// about a hundred points, but for a book of over ten years.
  static const _weekly = 800;

  static const _day = Duration(days: 1);

  /// Where the line of 全部 starts: the day before the first entry, so
  /// its change holds that entry too; a month back for a younger book.
  DateTime get start {
    final month = monthsAfter(today, -1);
    final first = _entries.firstDate;
    if (first == null) return month;
    final before = first.subtract(_day);
    return before.isBefore(month) ? before : month;
  }

  /// The net worth at the end of [start], of each month since and of
  /// today, oldest first: the months the reports count it at.
  List<WorthPoint> get months => _remember(('worthMonths', today), () {
    final from = start;
    return List<WorthPoint>.unmodifiable([
      _at(from),
      for (final m in monthStarts(from, today))
        if (monthEnd(m.year, m.month) case final end
            when end.isAfter(from) && end.isBefore(today))
          _at(end),
      _at(today),
    ]);
  }, reads: _reads);

  /// What the net worth did from the end of [from] to the end of today.
  WorthPeriod since(DateTime from) => _remember(
    ('worthPeriod', from, today),
    () => WorthPeriod(
      before: balances.netWorth(from),
      now: balances.netWorth(today),
      change: _changeSince(from),
      points: _pointsFrom(from),
    ),
    reads: _reads,
  );

  /// How fast the net worth moved over the last year, or over the whole
  /// months of a younger book; null before the book is a month old.
  WorthPace? get pace => _remember(('worthPace', today), () {
    final first = _entries.firstDate;
    if (first == null) return null;
    for (var months = 12; months > 0; months--) {
      final from = monthsAfter(today, -months);
      if (from.isBefore(first)) continue;
      return WorthPace(
        months: months,
        change: balances.netWorthAt(today) - balances.netWorthAt(from),
      );
    }
    return null;
  }, reads: _reads);

  WorthPoint _at(DateTime day) => (day: day, value: balances.netWorthAt(day));

  List<WorthPoint> _pointsFrom(DateTime from) {
    final days = today.difference(from).inDays;
    if (days > _weekly) {
      return [
        _at(from),
        for (final p in months)
          if (p.day.isAfter(from)) p,
      ];
    }
    final step = days <= _daily ? 1 : 7;
    // Counted back from today, so the last point is always today's; the
    // first is [from] itself, however short of a week it comes.
    return List.unmodifiable([
      _at(from),
      for (var back = (days - 1) ~/ step * step; back >= 0; back -= step)
        _at(today.subtract(Duration(days: back))),
    ]);
  }

  WorthChange _changeSince(DateTime from) {
    final flows = _flowsAfter(from);
    var instalments = 0;
    var exchange = 0;
    for (final a in _accounts.all) {
      if (!a.inNetWorth) continue;
      // What the account's worth did beyond its entries of these days: of
      // a card, what its statements billed later or earlier than it was
      // spent; of a foreign account, what the rates did to it. A card kept
      // in a foreign currency (the app makes none) has both under the
      // rates.
      final beyond =
          balances.worthOf(a, until: today) -
          balances.worthOf(a, until: from) -
          (flows.of[a.id] ?? 0);
      if (a.foreign) {
        exchange += beyond;
      } else {
        instalments += beyond;
      }
    }
    return WorthChange(
      saved: flows.saved,
      prices:
          balances.netWorth(today).invested -
          balances.netWorth(from).invested +
          flows.traded,
      unpriced: balances.unpricedOn(from),
      reconciled: flows.reconciled,
      exchange: exchange,
      instalments: instalments,
      uncounted: flows.uncounted,
      past: flows.past,
    );
  }

  /// What the entries after [from], up to today, moved.
  _Flows _flowsAfter(DateTime from) {
    final kept = _remember(('worthFlows', today), () {
      return _MonthFlows(_accounts, _market, today);
    }, reads: const {Topic.accounts, Topic.market});
    final total = _Flows();
    final first = from.add(_day);
    for (final m in monthStarts(first, today)) {
      // Exception to as-of-today: the last month is cut at today below.
      final month = _entries.inMonth(m.year, m.month);
      if (month.isEmpty) continue;
      final whole = !m.isBefore(first) && monthStart(m, 1).isBefore(today);
      total.join(
        whole
            ? kept.of(month)
            : kept.sum([
                for (final e in countedOn(month, today))
                  if (e.date.isAfter(from)) e,
              ]),
      );
    }
    // 過往投資 bought within these days: no month has it, and its shares
    // joined with the money that had paid for them, not as a price's rise.
    final past = kept.sum([
      for (final e in countedOn(_entries.ofAccount(pastInvestmentsId), today))
        if (e.date.isAfter(from)) e,
    ]);
    total
      ..traded += past.traded
      ..past += past.uncounted;
    return total;
  }
}

/// What the net worth was made of at both ends of a stretch of days, the
/// points between, and what moved it.
final class WorthPeriod {
  const WorthPeriod({
    required this.before,
    required this.now,
    required this.change,
    required this.points,
  });

  /// At the end of the day the period starts from.
  final NetWorth before;

  /// At the end of today.
  final NetWorth now;

  final WorthChange change;

  /// Oldest first; the first is the day it starts from, the last today.
  final List<WorthPoint> points;

  /// How much the net worth moved: the figure on the page's pill, which
  /// [change]'s parts add up to.
  int get moved => now.net - before.net;
}

/// Why the net worth moved over a stretch of days, in whole NT$: its
/// parts add up to exactly how much it did ([total]).
///
/// The first three are what moves most books. The others are nothing in a
/// book that needs none of them, and are said when they are something
/// rather than put under one of the three, where they would be untrue.
final class WorthChange {
  const WorthChange({
    required this.saved,
    required this.prices,
    this.unpriced = 0,
    required this.reconciled,
    required this.exchange,
    required this.instalments,
    required this.uncounted,
    this.past = 0,
  });

  /// 收支結餘: income and dividends less spending, transfer fees and
  /// refunds counted as the reports count them, of the accounts the net
  /// worth counts. A purchase in instalments counts whole on its day.
  final int saved;

  /// 股價漲跌: what the shares held gained or lost, sold ones included,
  /// less the fees and taxes of the trades.
  final int prices;

  /// How many stocks held when the days start had no close kept by then:
  /// what they gained or lost is not in [prices], which says so.
  final int unpriced;

  /// 對帳調整: what reconciling put right.
  final int reconciled;

  /// 匯率變動: what foreign accounts gained or lost against NT$ beside
  /// what went in and out of them.
  final int exchange;

  /// 分期: spending already in [saved] that the cards have not billed
  /// yet, so the net worth does not owe it yet; less than nothing when
  /// they billed what was spent before.
  final int instalments;

  /// Money that came from the accounts the net worth leaves out, less
  /// what went to them.
  final int uncounted;

  /// 過往投資: what shares bought in these days outside the book cost,
  /// less what those sold brought in, as no account paid or took it.
  final int past;

  int get total =>
      saved + prices + reconciled + exchange + instalments + uncounted + past;
}

/// How much the net worth moved in the last [months] months.
final class WorthPace {
  const WorthPace({required this.months, required this.change});

  /// The whole months looked back over: 12, fewer for a younger book.
  final int months;
  final int change;

  /// What a month of it comes to.
  int get perMonth => divideRounded(change, months);

  /// The whole months it takes to gain [gap] at this pace; null when it
  /// gains nothing, so no time can be said.
  int? monthsFor(int gap) =>
      perMonth <= 0 ? null : (gap + perMonth - 1) ~/ perMonth;
}

/// What entries moved, in whole NT$.
final class _Flows {
  int saved = 0;
  int reconciled = 0;

  /// What trades paid (below nothing) and brought in, whichever account
  /// they were paid from.
  int traded = 0;
  int uncounted = 0;
  int past = 0;

  /// What each counted account took in less what it gave, a purchase in
  /// instalments whole.
  final of = <String, int>{};

  void move(String account, int change) =>
      of[account] = (of[account] ?? 0) + change;

  void join(_Flows other) {
    saved += other.saved;
    reconciled += other.reconciled;
    traded += other.traded;
    uncounted += other.uncounted;
    other.of.forEach(move);
  }
}

/// What the entries of each month moved, kept with the month's list: made
/// anew when the accounts or the market change, which decide which
/// accounts count and what foreign money is worth.
final class _MonthFlows {
  _MonthFlows(this._accounts, this._market, DateTime today)
    : _counted = {
        for (final a in _accounts.all)
          // One with no rate is worth nothing in the net worth, which says
          // so beside it: its entries count as an account left out.
          if (a.inNetWorth &&
              (!a.foreign || _market.rateOn(a.currency, today) != null))
            a.id,
      };

  final AccountReader _accounts;
  final MarketDataReader _market;
  final Set<String> _counted;
  final _kept = Expando<_Flows>('worthFlows');

  /// What [month]'s entries moved, all of them by today.
  _Flows of(List<Entry> month) => _kept[month] ??= sum(month);

  _Flows sum(Iterable<Entry> entries) {
    final flows = _Flows();
    for (final e in entries) {
      switch (e.type) {
        case EntryType.income || EntryType.expense:
          _cash(e, flows);
        case EntryType.dividend when !e.isReduction:
          if (!_counted.contains(e.account)) continue;
          flows.saved += e.settlement;
          flows.move(e.account, e.settlement);
        // Shares count whichever account paid for them.
        case EntryType.buy || EntryType.sell || EntryType.dividend:
          flows.traded += e.settlement;
          if (_counted.contains(e.account)) {
            flows.move(e.account, e.settlement);
          } else {
            flows.uncounted -= e.settlement;
          }
        case EntryType.transfer:
          _transfer(e, flows);
      }
    }
    return flows;
  }

  void _cash(Entry e, _Flows flows) {
    if (!_counted.contains(e.account)) return;
    final from = _accounts.resolve(e.account);
    final worth = from.foreign ? e.home ?? _home(e.amount, from, e) : e.amount;
    final change = e.type == EntryType.income ? worth : -worth;
    flows.move(e.account, change);
    if (e.isReconciliation) {
      flows.reconciled += change;
    } else {
      flows.saved += change;
    }
  }

  void _transfer(Entry e, _Flows flows) {
    final from = _accounts.resolve(e.account);
    final to = _accounts.resolve(e.to ?? '');
    // Both ends of a transfer with foreign money are worth what its NT$
    // end moved, or what the day's rate makes of what left; what the
    // money is worth after that is the rates' doing.
    final left = !from.foreign
        ? e.amount
        : to.foreign
        ? _home(e.amount, from, e)
        : e.arrived;
    if (_counted.contains(from.id)) {
      final fee = from.foreign ? _home(e.fee, from, e) : e.fee;
      flows
        ..saved -= fee
        ..uncounted -= left
        ..move(from.id, -left - fee);
    }
    if (_counted.contains(to.id)) {
      final came = to.foreign ? left : e.arrived;
      flows
        ..uncounted += came
        ..move(to.id, came);
    }
  }

  int _home(int minor, Account account, Entry e) =>
      _market.toHomeOn(minor, account.currency, e.date) ?? 0;
}
