import 'package:domain/investments.dart' show Holding, Lot, PriceHistory;
import 'package:ledger_entries/model.dart' show Entry;

import '../calc/returns.dart';
import 'past_trades.dart';
import 'trade_reads.dart';

/// What 投資 and a holding's page read of the book: a narrow read
/// the app implements over its own holdings (replayed from the trades),
/// market data, reports and trade lists, each the one place its answer is
/// decided. Booking a trade is the composer's: the pages only hand it a
/// draft. Fetching closes is the app's: the pages read [quotes] and
/// [prices]. The day and whether amounts are hidden are the page's
/// `BookView`'s (`InvestmentsPageBook`).
abstract interface class InvestmentsBook implements TradeReads {
  /// What the holdings are worth at their reference closes.
  int get marketValue;

  /// What the shares still held cost.
  int get costBasis;

  /// The holdings' change in value on their last trading day.
  int get dayChange;

  /// What the holdings [dayChange] is of were worth before it.
  int get worthBeforeDay;

  /// How many stocks held still wait for their close of that day, and are
  /// in neither.
  int get lateCloses;

  /// Profit or loss of shares no longer held, of every stock.
  int get realizedGain;

  /// Dividends received so far, of every stock.
  int get dividendsPaid;

  /// The dividends received in [month] of [year].
  int dividendsIn(int year, int month);

  /// Whether [code] has a fetched close, rather than the price it was last
  /// bought at standing in for one.
  bool hasQuote(String code);

  /// The day of the closes the holdings are valued at; null when none
  /// came.
  DateTime? get quotedOn;

  /// The day of [code]'s close when it is older than [quotedOn]: not
  /// traded since, or the latest could not be fetched; null otherwise.
  DateTime? olderClose(String code);

  /// Whether the move of [code] on the day of its close is known: the
  /// exchanges tell none on the day a stock goes without its dividend, as
  /// its price is then of something else than the day before's.
  bool moveTold(String code);

  /// The day [code]'s price was typed by hand for, when such a price is
  /// what it is valued at (no source had a close of it since); null
  /// otherwise.
  DateTime? typedOn(String code);

  /// The lots of [code] still held, oldest first.
  List<Lot> lotsOf(String code);

  /// How many times the shares of [code] were multiplied by the splits,
  /// stock dividends and reductions booked after [day]; null for none.
  double? reshapedBy(String code, DateTime day);

  /// The stock [code] as the trades leave it, sold out or not; null when
  /// never held.
  Holding? everHeld(String code);

  /// How the book orders entries newest first.
  Comparator<Entry> get newestFirst;

  /// The account a new trade is booked to.
  String get mainAccount;

  /// Whether [code] is an ETF, listed apart from the shares.
  bool isEtf(String code);

  /// Whether [code] is quoted in a foreign currency, so that no close of it
  /// is fetched.
  bool inForeignCurrency(String code);

  /// The returns of the book for its day, kept until the entries, the
  /// market or the day change.
  Returns get returns;

  /// The closes and rates the app fetches, to refresh and to say how they
  /// stand; null where there are none (the preview).
  Quotes? get quotes;

  /// Each stock's past daily closes, when [quotes] keeps them.
  PriceHistory? get prices;

  /// 過往投資, read and kept.
  PastTrades get past;

  /// The short names the person gave stocks, read and kept.
  ShortNamesKept get shortNames;

  /// Keeps a fault a page caught and went on from in the app's error log,
  /// under [what] it was doing.
  void record(String what, Object error, [StackTrace? stack]);
}

/// The closes the app fetches: whether it is at work, and why the last
/// fetch did not work; a listener added hears either change.
abstract interface class Quotes {
  bool get busy;

  /// Why the last fetch did not work, in words; null when it did.
  String? get problem;

  /// Fetches now; without [force], only when it is due.
  Future<void> refresh({bool force = false});

  /// Keeps [price], typed by hand, as [code]'s price for today, until a
  /// source has a close of it: the last of the three layers.
  Future<void> typeClose(String code, double price);

  void addListener(void Function() listener);

  void removeListener(void Function() listener);
}

/// The short names the person gave stocks on 投資 (長按改名), by code: kept
/// in the book, so a backup carries them; a listener added hears each
/// change.
abstract interface class ShortNamesKept {
  /// What the person calls [code]; null for the name it comes with.
  String? of(String code);

  /// Calls [code] by [name] from now on; null for the name it comes with.
  void keep(String code, String? name);

  void addListener(void Function() listener);

  void removeListener(void Function() listener);
}
