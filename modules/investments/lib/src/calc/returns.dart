import 'package:core/percent/percent.dart' show divideRounded;
import 'package:core/time/utc_days.dart' show monthsAfter, yearBefore;

import 'dart:math';

import 'package:domain/investments.dart' show Holding;
import 'package:ledger_entries/model.dart';

import '../model/trade_reads.dart';

/// The yearly rate at which [flows] (money in positive, money out
/// negative, by day) come to nothing: the money-weighted return, as
/// spreadsheets' XIRR gives it. Null when there is no such rate: flows of
/// one sign only, fewer than two, or over less than [shortestYearly] from
/// the first to the last, too short a time for a yearly rate to mean
/// anything (a zero-fee buy valued at what it cost read
/// 年化 +4950%; One bought yesterday, up 1%, read
/// +3,678%). The pages then show 「—」, and why ([tooShortForYearly]).
double? xirr(List<(DateTime, int)> flows) {
  if (!_bothWays(flows)) return null;
  final (first, last) = _span(flows);
  if (last.difference(first) < shortestYearly) return null;
  double worth(double rate) {
    var sum = 0.0;
    for (final (day, amount) in flows) {
      final years = day.difference(first).inDays / 365;
      sum += amount / pow(1 + rate, years);
    }
    return sum;
  }

  // Halving between a loss of almost everything and a hundredfold gain:
  // slower than Newton's method, but it never runs off.
  var low = -0.9999;
  var high = 100.0;
  var atLow = worth(low);
  if (atLow.isNaN || atLow * worth(high) > 0) return null;
  for (var i = 0; i < 200 && high - low > 1e-10; i++) {
    final middle = (low + high) / 2;
    final atMiddle = worth(middle);
    if (atMiddle == 0) return middle;
    if (atMiddle * atLow < 0) {
      high = middle;
    } else {
      low = middle;
      atLow = atMiddle;
    }
  }
  return (low + high) / 2;
}

/// Whether [flows] have no yearly rate ([xirr]) only because they are over
/// too short a time: less than [shortestYearly], or less than a year for
/// so great a gain or loss that a year of it is past any rate given.
bool tooShortForYearly(List<(DateTime, int)> flows) {
  if (!_bothWays(flows) || xirr(flows) != null) return false;
  final (first, last) = _span(flows);
  return last.difference(first) < const Duration(days: 365);
}

/// Whether money went out and came back in [flows].
bool _bothWays(List<(DateTime, int)> flows) =>
    flows.any((f) => f.$2 < 0) && flows.any((f) => f.$2 > 0);

/// The first and the last day of [flows], of which there is one at least.
(DateTime, DateTime) _span(List<(DateTime, int)> flows) {
  final days = flows.map((f) => f.$1);
  return (
    days.reduce((a, b) => a.isBefore(b) ? a : b),
    days.reduce((a, b) => a.isAfter(b) ? a : b),
  );
}

/// The shortest time from the first flow to the last that [xirr] gives a
/// yearly rate for.
const shortestYearly = Duration(days: 30);

/// A dividend expected in `month`, from what `code` paid a year before.
typedef DividendGuess = ({
  String code,
  String name,
  DateTime month,
  int amount,
});

/// What was made on investments, from the entries, the holdings and the
/// trades of each ([book]), as of [today]: each answer worked out once, on
/// the first ask, and kept with this object. A [Returns] is for the book
/// as it was made; the screens take one the app keeps until the entries,
/// the market or the day change (`InvestmentsBook.returns`), so a
/// rebuild, as on 隱藏金額, works nothing out again.
final class Returns {
  Returns(this.book, {required this.today});

  final TradeReads book;
  final DateTime today;

  /// Each rate asked for, by stock, and whether only time is wanting for
  /// one; under null, that of everything.
  final _rates = <String?, ({double? rate, bool tooShort})>{};

  /// Each stock's guesses, as [expectedDividends] lists them.
  final _guesses = <String, List<DividendGuess>>{};

  /// Each stock's months of [payingMonths].
  final _months = <String, List<int>>{};

  /// The yearly money-weighted return of [code], or of everything invested
  /// when null: every trade and dividend, and what is still held as if sold
  /// at today's close. Null when it cannot be worked out, as for shares
  /// held from before the book began, even once sold (their buying day
  /// and cost are not among the flows). Everything's leaves such stocks
  /// out and is that of the rest ([leavesOutStarting]); null when there is
  /// no rest. So with shares bought on a day not remembered
  /// ([leavesOutUndated]).
  /// Only what counts [today] ([countsOn]): a trade an old book dated
  /// later joins on its day, as the holdings take it.
  /// Everything's is that of every stock an entry names
  /// ([TradeReads.codes]): a buy, sale or dividend that names no stock (a
  /// record an old or imported book may hold, flagged `MissingHolding`)
  /// is not in it, as the holdings' replay leaves it out too.
  double? rate({String? code}) => _rated(code).rate;

  /// Whether [rate] gives none only because the shares were bought too
  /// short a time ago ([tooShortForYearly]).
  bool tooShort({String? code}) => _rated(code).tooShort;

  ({double? rate, bool tooShort}) _rated(String? code) =>
      _rates[code] ??= switch (_flows(code)) {
        final flows => (rate: xirr(flows), tooShort: tooShortForYearly(flows)),
      };

  /// Whether everything's [rate] leaves out a stock held from before the
  /// book began, whose cost is not known.
  bool get leavesOutStarting => book.codes.any(
    (c) =>
        book.startedWith(c) &&
        countedOn(book.tradesInBookOrder(c), today).any((e) => e.isInvestment),
  );

  /// Whether everything's [rate] leaves out a stock bought on a day not
  /// remembered ([dayUnknown]).
  bool get leavesOutUndated => book.codes.any(dayUnknown);

  /// Whether some shares of [code] were bought on a day the person does
  /// not remember: with no day there is no yearly rate.
  bool dayUnknown(String code) =>
      book.tradesInBookOrder(code).any((e) => e.isUndated);

  /// The money in and out that [rate] is worked out from, by day: none for
  /// a [code] whose cost is not known, or when that is so of every stock.
  List<(DateTime, int)> _flows(String? code) {
    // The investments that count, by stock, each from its own list in the
    // order written: those of [code], or of every stock an entry names
    // that has one. Never the whole book, which a save of any entry would
    // have read again; the flows have no order.
    final invested = <String, List<Entry>>{
      for (final c in code == null ? book.codes : [code])
        c: [
          for (final e in countedOn(book.tradesInBookOrder(c), today))
            if (e.isInvestment) e,
        ],
    };
    if (code == null) invested.removeWhere((_, trades) => trades.isEmpty);
    // A stock held from before the book began, sold since or not: what
    // its starting shares cost, and when, is not among the flows, so a
    // sale of them would count as money made from nothing.
    // Its own rate is none; everything's is that of the other stocks, so
    // one such stock does not take the whole book's away.
    // So is one bought on a day not remembered.
    bool unknown(String c) => book.startedWith(c) || dayUnknown(c);
    if (code != null && unknown(code)) return const [];
    invested.removeWhere((c, _) => unknown(c));
    if (invested.isEmpty) return const [];
    final codes = invested.keys.toSet();
    final flows = <(DateTime, int)>[
      for (final trades in invested.values)
        for (final e in trades)
          if (e.settlement case final cash when cash != 0) (e.date, cash),
    ];
    final held = [
      for (final h in book.holdings)
        if (codes.contains(h.code)) h.value,
    ].fold(0, (sum, v) => sum + v);
    if (held > 0) flows.add((today, held));
    return flows;
  }

  /// The cash dividends expected in the next twelve months: each one paid in
  /// the last twelve, per share then, times the shares held now, a year on.
  /// A guess from the book alone, not from what the companies announced.
  /// By month; those of one month in the order found (by stock as the
  /// holdings list them, each stock's newest first).
  late final List<DividendGuess> _expected = _byMonth([
    for (final h in book.holdings) ..._guessesOf(h),
  ]);

  List<DividendGuess> expectedDividends() => _expected;

  /// [found] by month, those of one month in the order found.
  static List<DividendGuess> _byMonth(List<DividendGuess> found) {
    final at = [for (var i = 0; i < found.length; i++) i]
      ..sort((a, b) {
        final byMonth = found[a].month.compareTo(found[b].month);
        return byMonth != 0 ? byMonth : a.compareTo(b);
      });
    return List.unmodifiable([for (final i in at) found[i]]);
  }

  /// What [h] is expected to pay, in the order its trades are listed
  /// (newest first): from its own trades alone, the shares held at each
  /// dividend worked out from the same few.
  List<DividendGuess> _guessesOf(Holding h) =>
      _guesses[h.code] ??= h.shares <= 0 ? const [] : _guessed(h);

  List<DividendGuess> _guessed(Holding h) {
    final since = yearBefore(today);
    // Only what counts today: a dividend an old book dated later is not
    // yet paid, so nothing to expect a year on.
    final trades = countedOn(book.tradesOf(h.code), today).toList();
    final repeated = _repeated([
      for (final e in trades)
        if (_isCash(e)) e,
    ]);
    final found = <DividendGuess>[];
    for (final e in trades) {
      if (!_isCash(e) || !e.date.isAfter(since)) continue;
      // What it paid a share: over the shares it was paid on, those held
      // on the ex-date, three to five weeks before the day it is paid and
      // booked; a trade between the two changes the shares, not the cash.
      // The book keeps no ex-date, so the day
      // [exDateLead] before the booking stands in for it. In today's
      // shares: a split or a reduction since changes what a share is
      // paid, not what the holding is. Shares given since
      // (配股) still add. With none held then, the shares were bought in
      // the last weeks before the ex-date, to be paid on: those held on
      // the pay day's eve.
      final atLead = book.sharesOn(h.code, e.date.subtract(exDateLead));
      final then = atLead > 0
          ? atLead
          : book.sharesOn(h.code, e.date.subtract(const Duration(days: 1)));
      if (then <= 0) continue;
      // Paid again this year: its guess came true.
      if (repeated.contains(e)) continue;
      final next = DateTime.utc(e.date.year + 1, e.date.month);
      found.add((
        code: h.code,
        name: h.name,
        month: next,
        amount: divideRounded(e.dividendNet * h.shares, then),
      ));
    }
    return found;
  }

  /// The cash dividends of [paid] (one stock's) that a later one repeats:
  /// each paired, oldest first, with the later dividend not yet paired
  /// that came closest to a year after it, within [repeatWindow] (the
  /// earlier of two as close). One to one, and by the days between rather
  /// than by calendar month, so a pay day that moves into the month
  /// before still pairs, and of two paid in one
  /// month, one booked this year pairs with one only. Closest to
  /// a year, not the first past a floor: a monthly payer's dividend ten
  /// months on is not its repeat. A paired
  /// dividend's guess for a year on is paid already.
  static Set<Entry> _repeated(List<Entry> paid) {
    final byDay = [...paid]..sort((a, b) => a.date.compareTo(b.date));
    final taken = Set<Entry>.identity();
    final repeated = Set<Entry>.identity();
    for (final e in byDay) {
      Entry? best;
      var bestOff = 0;
      for (final later in byDay) {
        if (taken.contains(later)) continue;
        final gap = later.date.difference(e.date);
        if (gap < repeatWindow.$1 || gap > repeatWindow.$2) continue;
        final off = (gap.inDays - 365).abs();
        if (best == null || off < bestOff) (best, bestOff) = (later, off);
      }
      if (best == null) continue;
      taken.add(best);
      repeated.add(e);
    }
    return repeated;
  }

  /// How long before a cash dividend's booking its ex-date is taken to be,
  /// the book keeping none: the shares held then are those it was paid on.
  /// Taiwan's pay day falls three to five weeks after the
  /// ex-date; a trade in the last days before the ex-date is misread, but
  /// for shares bought then where none were held before.
  static const exDateLead = Duration(days: 30);

  /// How long after a dividend one paid again may be its repeat, a year
  /// on: a pay day moves by weeks from year to year, and the one
  /// closest to a year within it is taken.
  static const repeatWindow = (Duration(days: 300), Duration(days: 430));

  /// Whether [e] is a cash dividend received: no reduction, and net of
  /// its costs above nothing.
  static bool _isCash(Entry e) =>
      e.type == EntryType.dividend && !e.isReduction && e.dividendNet > 0;

  /// The next dividend [code] is expected to pay, if any: its first in
  /// [expectedDividends], worked out from its own trades alone; this
  /// month's when not yet paid, as 預計配息 shows this month too,
  /// so 下次 names what the chart shows first.
  DividendGuess? nextDividend(String code) {
    final held = book.holding(code);
    if (held == null) return null;
    return _byMonth(_guessesOf(held)).firstOrNull;
  }

  /// The months [code] paid cash dividends in over the last two years, in
  /// order: 「1、4、7、10 月」; empty when none.
  List<int> payingMonths(String code) => _months[code] ??= () {
    final since = monthsAfter(today, -24);
    return List<int>.unmodifiable(
      {
        // Only what counts today, as the guesses.
        for (final e in countedOn(book.tradesInBookOrder(code), today))
          if (_isCash(e) && e.date.isAfter(since)) e.date.month,
      }.toList()..sort(),
    );
  }();
}
