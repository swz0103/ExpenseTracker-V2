import 'package:domain/investments.dart' show Holding;
import 'package:ledger_entries/model.dart' show Entry;

/// What the returns read of the book: a narrow read the app implements
/// over its own entries, holdings and trade lists, each the one place its
/// answer is decided (the holdings replayed from the trades, a stock's
/// trades in book order).
abstract interface class TradeReads {
  /// Every stock an entry of the book names, traded or paid on, in no
  /// order: what the returns of everything read, each stock from its own
  /// trades (review 101, R101-6).
  Iterable<String> get codes;

  /// The holdings, as the replay leaves them, with the day's change.
  List<Holding> get holdings;

  /// The holding of [code]; null when none is held or quoted.
  Holding? holding(String code);

  /// Whether [code] was held from before the book began.
  bool startedWith(String code);

  /// The shares of [code] held at the end of [day], in today's shares.
  int sharesOn(String code, DateTime day);

  /// The trades of [code], newest first.
  List<Entry> tradesOf(String code);

  /// The trades of [code], in the order written.
  List<Entry> tradesInBookOrder(String code);
}
