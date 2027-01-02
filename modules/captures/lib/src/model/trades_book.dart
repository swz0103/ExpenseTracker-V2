import 'package:ledger_entries/model.dart';
import 'package:ledger_entries/model/capture.dart';

import 'captures_book.dart';

/// What 通知匣 reads of the book for the trades in shares that wait there
/// ([Capture.trade]). The app answers it from its ledger
/// (`app/ledger_heard_trades.dart`).
abstract interface class TradesBook {
  /// The accounts a trade can be settled on, in the order of 帳戶.
  List<CaptureCard> get accounts;

  /// The one of [accounts] the latest trade booked from here is on; null
  /// before any was.
  String? get lastAccount;

  /// The code of the stock a statement calls [name], as the book has it:
  /// the one the person last said it is, or that of a stock of that very
  /// name; null while it does not know.
  String? codeOf(String name);

  /// The codes of the stocks statements call [names], from what the
  /// exchanges list; without those it does not tell, or that could be more
  /// than one, and none while the lists cannot be had.
  Future<Map<String, String>> listed(Set<String> names);

  /// The trades the book has of the stock [code], on any account and in
  /// 過往投資.
  List<Entry> tradesOf(String code);

  /// Trades checked one after another against what is held.
  SharesRun run();
}

/// The book's shares as one trade after another would leave them, none
/// written.
abstract interface class SharesRun {
  /// Whether [trade] can come next: no sale, its own or a later one of the
  /// book, is then of more than is held.
  bool holds(Entry trade);

  /// Takes [trade] as written, for the next to be checked after.
  void add(Entry trade);
}
