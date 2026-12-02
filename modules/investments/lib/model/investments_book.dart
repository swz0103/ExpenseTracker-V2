import 'package:design/display/amount.dart' show AmountSense;
import 'package:design/display/shown.dart';
import 'package:domain/investments.dart'
    show Holding, HoldingStatus, Lot, PriceHistory, holdingStatus;
import 'package:flutter/foundation.dart' show Listenable;
import 'package:ledger_entries/model.dart' show Entry;
import 'package:shell/book.dart' show BookTopic;

import '../calc/returns.dart';
import 'trade_reads.dart';

/// What 投資與股息 and a holding's page read of the book: a narrow read
/// the app implements over its own holdings (replayed from the trades),
/// market data, reports and trade lists, each the one place its answer is
/// decided. Booking a trade is the composer's: the pages only hand it a
/// draft. Fetching closes is the app's: the pages read [quotes] and
/// [prices].
abstract interface class InvestmentsBook implements TradeReads {
  /// Changes to [topics] of the book.
  Listenable watch(Set<BookTopic> topics);

  /// The book's day today.
  DateTime get today;

  /// Whether amounts are written as dots (隱藏金額).
  bool get amountsHidden;

  /// What the holdings are worth at their reference closes.
  int get marketValue;

  /// What the shares still held cost.
  int get costBasis;

  /// The holdings' change in value on their last trading day.
  int get dayChange;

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

  /// The lots of [code] still held, oldest first.
  List<Lot> lotsOf(String code);

  /// The stock [code] as the trades leave it, sold out or not; null when
  /// never held.
  Holding? everHeld(String code);

  /// How the book orders entries newest first.
  Comparator<Entry> get newestFirst;

  /// The account a new trade is booked to.
  String get mainAccount;

  /// Whether [code] is an ETF, listed apart from the shares.
  bool isEtf(String code);

  /// The returns of the book for [today], kept until the entries, the
  /// market or the day change.
  Returns get returns;

  /// The closes and rates the app fetches, to refresh and to say how they
  /// stand; null where there are none (the preview).
  Quotes? get quotes;

  /// Each stock's past daily closes, when [quotes] keeps them.
  PriceHistory? get prices;
}

/// The closes the app fetches: whether it is at work, and why the last
/// fetch did not work; a listener hears either change.
abstract interface class Quotes implements Listenable {
  bool get busy;

  /// Why the last fetch did not work, in words; null when it did.
  String? get problem;

  /// Fetches now; without [force], only when it is due.
  Future<void> refresh({bool force = false});
}

/// The holdings split by [holdingStatus], and amounts as the book shows
/// them ([Shown] on its 隱藏金額).
extension InvestmentsShown on InvestmentsBook {
  /// The stocks with shares still held.
  List<Holding> get held => [
    for (final h in holdings)
      if (holdingStatus(h.shares) == HoldingStatus.held) h,
  ];

  /// The stocks sold to the last share, kept for their history.
  List<Holding> get soldOut => [
    for (final h in holdings)
      if (holdingStatus(h.shares) == HoldingStatus.soldOut) h,
  ];

  Shown get _shown => Shown(amountsHidden);

  /// [Shown.orDots] on this book.
  String orDots(String text) => _shown.orDots(text);

  /// [Shown.money] on this book.
  String money(int value) => _shown.money(value);

  /// [Shown.shares] on this book.
  String shares(int count) => _shown.shares(count);

  /// [Shown.spoken] on this book.
  String spoken(int value) =>
      _shown.spoken(value, currency: 'TWD', sense: AmountSense.signed);
}
