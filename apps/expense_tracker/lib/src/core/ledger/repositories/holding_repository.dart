import 'package:core/money/price.dart' show timesPrice;
import 'package:core/time/utc_days.dart' show monthStarts;
import 'package:domain/investments.dart'
    show HoldingStatus, doubtfulMoveKeptDays, holdingStatus, worthBefore;

import 'dart:collection';

import '../models/models.dart';
import '../portfolio.dart';
import 'entry_reader.dart' show EntryReader;

/// The holdings split by [holdingStatus]: the one filter every list and
/// count of holdings uses.
extension HoldingsByStatus on HoldingReader {
  /// The stocks with shares still held.
  List<Holding> get held => [
    for (final h in all)
      if (holdingStatus(h.shares) == HoldingStatus.held) h,
  ];

  /// The stocks sold to the last share, kept for their history.
  List<Holding> get soldOut => [
    for (final h in all)
      if (holdingStatus(h.shares) == HoldingStatus.soldOut) h,
  ];
}

/// What the screens and queries may ask of the holdings.
abstract interface class HoldingReader {
  /// The holdings replayed from the starting positions and every trade,
  /// with the day's change where a close gave one; the list cannot be
  /// changed.
  List<Holding> get all;

  /// The holding of [code]; null when none is held or quoted.
  Holding? byCode(String code);

  /// Every stock held from the start or traded, as the trades leave it,
  /// those [all] does not list included: what net worth on a past day
  /// counts.
  List<Holding> get every;

  /// Whether [code] has a fetched close, rather than the price it was last
  /// bought at standing in for one.
  bool hasQuote(String code);

  /// Whether [code] was held from before the book began (a starting
  /// position with shares), sold since or not: what was paid for those
  /// shares, and when, is not known.
  bool startedWith(String code);

  /// The lots of [code] still held, oldest first.
  List<Lot> lotsOf(String code);

  /// What selling [shares] of [code] now would cost: the oldest lots
  /// first, or the average price.
  int saleCost(String code, int shares, {bool average = false});

  /// The shares of [code] held at the end of [day], in today's shares.
  int sharesOn(String code, DateTime day);

  /// [shares] of [code] as held at the end of [day], in today's shares:
  /// scaled by the splits and reductions since, as [sharesOn] is.
  int inTodaysShares(String code, DateTime day, int shares);

  /// The shares of [code] held at the end of [day], as counted that day.
  int sharesCountedOn(String code, DateTime day);

  /// [shares] of [code] as counted at the end of [day], in the shares of
  /// the earlier day [of], whose close values them: the splits and
  /// reductions after [of] up to [day] undone; those before the later
  /// day the close was [fetchedOn], when it was, counted as in it.
  int inSharesOf(
    String code,
    DateTime day,
    int shares,
    DateTime of, {
    DateTime? fetchedOn,
  });

  /// How many times the shares of [code] were multiplied by the splits,
  /// stock dividends and capital reductions the book holds after [day]
  /// (all, with no day); null when it holds none.
  double? reshapedBy(String code, DateTime? day);

  /// The stock [code] as the trades leave it, sold out or not: what a
  /// day it was held is valued by; null when never held.
  Holding? everByCode(String code);

  /// What selling [shares] of [code] would cost after the trades of
  /// [entries] alone, from the starting positions: the lots held then,
  /// not today. Null when fewer shares were held.
  int? saleCostWith(
    List<Entry> entries,
    String code,
    int shares, {
    bool average = false,
  });

  /// Whether [entries] can be the book's: none of their trades sells more
  /// shares than are held by then.
  bool holdsWith(List<Entry> entries);

  /// [holdsWith] of [kept], a list never changed once made (a stock's
  /// entries as `EntryReader.ofHolding` hands them out): answered once
  /// for each such list, until the starting positions change or a book
  /// is read again.
  bool holdsWithKept(List<Entry> kept);

  /// What the holdings are worth at their reference closes.
  int get marketValue;

  /// What the shares still held cost.
  int get costBasis;

  /// The holdings' change in value on the latest trading day: nothing of
  /// a stock whose kept close is older (`MarketDataReader.olderQuote`).
  int get dayChange;

  /// What the holdings of [dayChange] were worth before it, so what it is
  /// a share of: without a stock whose kept close is older, or whose move
  /// is not told ([moveTold]).
  int get worthBeforeDay;

  /// How many stocks held still wait for their close of the latest
  /// trading day, the exchange's list not out yet or not had: said beside
  /// [dayChange], which leaves them out. Not one whose kept close is more
  /// than [doubtfulMoveKeptDays] older, as of a stock no longer traded: it
  /// waits for none.
  int get lateCloses;

  /// Whether the move of [code] on the latest trading day is known. No
  /// exchange tells one on the day a stock goes without its dividend, as
  /// its price is then of something else than the day before's: no move
  /// kept is not a move of zero.
  bool moveTold(String code);

  /// Profit or loss of shares no longer held, of every stock
  /// ([Holding.realized]).
  int get realizedGain;

  /// Dividends received so far, of every stock.
  int get dividends;
}

/// The starting positions, with the stocks' reference prices and names,
/// and the holdings replayed from them and the trades. The screens see a
/// [HoldingReader].
final class HoldingRepository implements HoldingReader {
  /// [_moveOf] gives a stock's change per share on its last trading day
  /// and [_quoteDayOf] that day, so shares bought after it are not counted
  /// in its change and a split before it does not change its price again;
  /// [_daysBehind] says how much older than the latest day its close is,
  /// null for of that day;
  /// the holdings are replayed by [replay] before they are
  /// first read.
  HoldingRepository(
    Iterable<Holding> start, {
    required this._moveOf,
    DateTime? Function(String code)? quoteDayOf,
    int? Function(String code)? daysBehind,
  }) : _start = distinctStart(start),
       _quoteDayOf = quoteDayOf ?? ((_) => null),
       _daysBehind = daysBehind ?? ((_) => null);

  final List<Holding> _start;
  final double? Function(String code) _moveOf;
  final DateTime? Function(String code) _quoteDayOf;
  final int? Function(String code) _daysBehind;
  Portfolio? _portfolio;
  List<Holding>? _withChanges;

  Portfolio get _replayed =>
      _portfolio ?? (throw StateError('holdings read before replay'));

  /// The starting positions, as fetched and kept.
  List<Holding> get start => List.unmodifiable(_start);

  @override
  List<Holding> get every => _replayed.every;

  @override
  List<Holding> get all => UnmodifiableListView(
    // Built anew rather than changed, so a view handed out stays as it was.
    _withChanges ??= [
      for (final h in _replayed.holdings)
        if (_moveOf(h.code) case final move?) _moved(h, move) else h,
    ],
  );

  /// [h] with what its close's [move] did to the shares held at the end of
  /// that trading day: those bought later did not move with it. The move is
  /// of a share as counted that day, so a split booked since leaves the
  /// change as it was and spreads the move over the new shares.
  Holding _moved(Holding h, double move) {
    final day = _quoteDayOf(h.code);
    if (day == null) return h.withChange(timesPrice(h.shares, move));
    final counted = _replayed.sharesCountedOn(h.code, day);
    final now = _replayed.sharesOn(h.code, day);
    final change = timesPrice(counted, move);
    return h.withChange(
      change,
      move: now == 0 ? move : move * counted / now,
      before: timesPrice(now, h.price) - change,
    );
  }

  @override
  Holding? byCode(String code) {
    for (final h in all) {
      if (h.code == code) return h;
    }
    return null;
  }

  @override
  int get marketValue => all.fold(0, (sum, h) => sum + h.value);

  // Over [every], so a stock sold out with nothing realised still counts
  // its dividends; a reduction to nothing leaves no cost.
  @override
  int get costBasis => every.fold(0, (sum, h) => sum + h.cost);

  @override
  int get dayChange => all.fold(0, (sum, h) => sum + h.change);

  @override
  int get worthBeforeDay => worthBefore(
    all.where((h) => _daysBehind(h.code) == null && moveTold(h.code)),
  );

  @override
  int get lateCloses => [
    for (final h in held)
      if (_daysBehind(h.code) case final days?
          when days <= doubtfulMoveKeptDays)
        h,
  ].length;

  // A starting position may come with its change, as the demo book's do.
  @override
  bool moveTold(String code) =>
      _moveOf(code) != null || (byCode(code)?.change ?? 0) != 0;

  @override
  int get realizedGain => every.fold(0, (sum, h) => sum + h.realized);

  @override
  int get dividends => every.fold(0, (sum, h) => sum + h.dividends);

  @override
  bool hasQuote(String code) => _start.any((h) => h.code == code);

  @override
  bool startedWith(String code) =>
      _start.any((h) => h.code == code && h.shares > 0);

  @override
  List<Lot> lotsOf(String code) => _replayed.lotsOf(code);

  /// The trades the holdings leave out, by id: sales and reductions an
  /// older version let take more shares than were held.
  List<String> get leftOut => _replayed.leftOut;

  @override
  int saleCost(String code, int shares, {bool average = false}) =>
      _replayed.saleCost(code, shares, average: average);

  @override
  int sharesOn(String code, DateTime day) => _replayed.sharesOn(code, day);

  @override
  int inTodaysShares(String code, DateTime day, int shares) =>
      _replayed.inTodaysShares(code, day, shares);

  @override
  int sharesCountedOn(String code, DateTime day) =>
      _replayed.sharesCountedOn(code, day);

  @override
  int inSharesOf(
    String code,
    DateTime day,
    int shares,
    DateTime of, {
    DateTime? fetchedOn,
  }) => _replayed.inSharesOf(code, day, shares, of, fetchedOn: fetchedOn);

  @override
  double? reshapedBy(String code, DateTime? day) =>
      _replayed.reshapedBy(code, day);

  @override
  Holding? everByCode(String code) {
    for (final h in every) {
      if (h.code == code) return h;
    }
    return null;
  }

  @override
  int? saleCostWith(
    List<Entry> entries,
    String code,
    int shares, {
    bool average = false,
  }) {
    final then = Portfolio.replay(_start, entries, lenient: true);
    var held = 0;
    for (final h in then.holdings) {
      if (h.code == code) held = h.shares;
    }
    if (shares > held) return null;
    return then.saleCost(code, shares, average: average);
  }

  @override
  bool holdsWith(List<Entry> entries) => _newlyShort(entries) == null;

  @override
  bool holdsWithKept(List<Entry> kept) => _kept[kept] ??= holdsWith(kept);

  /// What [holdsWithKept] answered, by list.
  var _kept = Expando<bool>();

  /// The trades an old book let take more shares than were held, left out
  /// as it was read ([replay] with `lenient`): kept as they are, never
  /// held against a later change. Any other short trade is.
  final _tolerated = <String>{};

  /// The first trade of [entries], in date order, short of shares that
  /// the book did not already hold short as it was read; null when none.
  Entry? _newlyShort(List<Entry> entries) {
    final short = Portfolio.replay(_start, entries, lenient: true).leftOut;
    for (final id in short) {
      if (!_tolerated.contains(id)) {
        return entries.firstWhere((e) => e.id == id);
      }
    }
    return null;
  }

  /// Works the holdings out again from the starting positions and the
  /// trades of [entries] that count on [today] ([countsOn]): a trade an
  /// old book dated later, written before such trades were refused,
  /// joins on its day, when the ledger's day check replays again. An oversold
  /// trade throws a [StateError] and leaves the holdings as they were,
  /// one dated later included, so no change leaves a later sale short;
  /// with [lenient], as for a book just read, it is left out instead, and
  /// stays left out by every later replay ([_tolerated]): a change beside
  /// it is held only to the trades it makes short itself.
  void replay(
    List<Entry> entries, {
    required DateTime today,
    bool lenient = false,
  }) {
    _followed = null;
    if (lenient) {
      return adopt(readHoldings(_start, entries, today, pricedOn: _quoteDayOf));
    }
    if (_newlyShort(entries) case final short?) {
      // Every trade, the later ones too, must hold together; an old
      // book's short trade, left out as it was read, stays left out.
      throw OversoldTrade(short);
    }
    final counted = countedOn(entries, today).toList();
    _portfolio = Portfolio.replay(
      _start,
      counted,
      lenient: true,
      pricedOn: _quoteDayOf,
    );
    _withChanges = null;
  }

  /// The entries' [EntryReader.holdingsVersion] and the day [replayChanged]
  /// last left the holdings as a [replay] of every entry would; null when the holdings were since replaced otherwise.
  (int, DateTime)? _followed;

  /// [replay] of every entry of [entries] (not leniently), working out
  /// again only the stocks whose entries changed since the last call when
  /// it can (a trade's save replayed every stock's
  /// trades, twice, 40 ms at 100,000 entries): their trades alone are
  /// replayed, checked for a trade newly short, and spliced in
  /// ([Portfolio.spliced]). The same holdings, and the same [OversoldTrade]
  /// thrown, as the whole replay: the stocks left as they were held
  /// together already, every short trade among them tolerated, and one
  /// stock's trades never touch another's. The whole replay still runs
  /// for the first call after the holdings were read or replayed
  /// otherwise, a new day or starting positions, and a change of the
  /// entries not followed one by one.
  void replayChanged(EntryReader entries, {required DateTime today}) {
    final version = entries.holdingsVersion;
    final codes = switch (_followed) {
      (final since, final day) when day == today && _portfolio != null =>
        entries.holdingsChangedSince(since),
      _ => null,
    };
    if (codes == null) {
      replay(entries.all, today: today);
    } else if (codes.isNotEmpty) {
      _replayCodes(codes, entries, today);
    }
    _followed = (version, today);
  }

  /// The holdings as a [replay] with `lenient` of every entry of
  /// [entries] leaves them on [today], as the ledger's day turns (every holding
  /// was replayed from every entry, and the first trade saved after it replayed
  /// them all again). A new day changes only whether the trades dated between
  /// the two days count: when the holdings are those of every entry on an
  /// earlier or later day ([replayChanged] or this followed them since), only
  /// those trades' stocks are replayed, and the stocks of the short trades
  /// kept ([_tolerated]), which a lenient replay finds again: every short
  /// trade is among them, since none other was let in. Else every entry
  /// is replayed. Either way the next change is followed stock by stock.
  void turnDay(EntryReader entries, {required DateTime today}) {
    final version = entries.holdingsVersion;
    final followed = _followed;
    if (followed == null || followed.$1 != version || _portfolio == null) {
      replay(entries.all, today: today, lenient: true);
    } else {
      final was = followed.$2;
      final (from, to) = was.isBefore(today) ? (was, today) : (today, was);
      final codes = <String>{
        for (final month in monthStarts(from, to))
          // Exception to as-of-today: the trades whose counting the day's
          // turn changes, looked for.
          for (final e in entries.inMonth(month.year, month.month))
            if (e.holding case final code?
                when e.date.isAfter(from) && !e.date.isAfter(to))
              code,
        for (final id in _tolerated) ?entries.byId(id)?.holding,
      };
      _kept = Expando<bool>();
      _tolerated.clear();
      _withChanges = null;
      if (codes.isNotEmpty) {
        _replayCodes(codes, entries, today, lenient: true);
      }
    }
    _followed = (version, today);
  }

  /// [replay] of the trades of the stocks [codes] alone, spliced into
  /// the holdings kept; with [lenient], their short trades are kept
  /// ([_tolerated]) rather than refused.
  void _replayCodes(
    Set<String> codes,
    EntryReader entries,
    DateTime today, {
    bool lenient = false,
  }) {
    // In the order written, as the whole book holds them.
    // Exception to as-of-today: every trade is checked for one newly short,
    // as the whole replay does; those that count today are replayed below.
    final trades = [for (final code in codes) ...entries.ofHolding(code)]
      ..sort((a, b) => entries.orderOf(a.id).compareTo(entries.orderOf(b.id)));
    final start = [
      for (final h in _start)
        if (codes.contains(h.code)) h,
    ];
    final all = Portfolio.replay(
      start,
      trades,
      lenient: true,
      pricedOn: _quoteDayOf,
    );
    if (lenient) _tolerated.addAll(all.leftOut);
    for (final id in all.leftOut) {
      if (!_tolerated.contains(id)) {
        throw OversoldTrade(trades.firstWhere((e) => e.id == id));
      }
    }
    final counted = countedOn(trades, today).toList();
    final now = counted.length == trades.length
        ? all
        : Portfolio.replay(
            start,
            counted,
            lenient: true,
            pricedOn: _quoteDayOf,
          );
    _portfolio = Portfolio.spliced(_replayed, now, codes, _start, (a, b) {
      final byDate = a.date.compareTo(b.date);
      return byDate != 0
          ? byDate
          : entries.orderOf(a.id).compareTo(entries.orderOf(b.id));
    });
    _withChanges = null;
  }

  /// Takes [read] as the holdings: a book read elsewhere ([readHoldings],
  /// on the book's worker as it opens), as [replay] with `lenient`.
  void adopt(ReadHoldings read) {
    _followed = null;
    _tolerated
      ..clear()
      ..addAll(read.tolerated);
    _kept = Expando<bool>();
    _portfolio = read.portfolio;
    _withChanges = null;
  }

  /// Takes new starting positions; [replay] follows before the holdings
  /// are read again.
  void replaceStart(Iterable<Holding> start) {
    _followed = null;
    final copy = distinctStart(start);
    _start
      ..clear()
      ..addAll(copy);
    _kept = Expando<bool>();
    _withChanges = null;
  }
}

/// The holdings of a book just read, the trades it held short, and those
/// it could not work in at all ([Portfolio.faulty]), with what they threw.
typedef ReadHoldings = ({
  Portfolio portfolio,
  Set<String> tolerated,
  Map<String, Object> faulty,
});

/// The holdings of a book just read: replayed from [start] and the trades
/// of [entries] that count on [today], every short trade left out; and
/// those, kept as they are from then on ([HoldingRepository.adopt]). Pure
/// values, so the book's worker works them out as it opens. [pricedOn]
/// is the day a stock's starting price is of ([Portfolio.replay]).
ReadHoldings readHoldings(
  List<Holding> start,
  List<Entry> entries,
  DateTime today, {
  DateTime? Function(String code)? pricedOn,
}) {
  final all = Portfolio.replay(
    start,
    entries,
    lenient: true,
    pricedOn: pricedOn,
  );
  final counted = countedOn(entries, today).toList();
  return (
    portfolio: counted.length == entries.length
        ? all
        : Portfolio.replay(start, counted, lenient: true, pricedOn: pricedOn),
    tolerated: {...all.leftOut},
    faulty: all.faulty,
  );
}

/// [start] with each stock once: where an older or
/// damaged book names a code twice, the last position kept, in the place
/// of the first, as a replay of every trade has always read it (its map
/// by code). A stock listed twice would otherwise count twice once its
/// holdings were spliced.
List<Holding> distinctStart(Iterable<Holding> start) => [
  ...{for (final h in start) h.code: h}.values,
];
