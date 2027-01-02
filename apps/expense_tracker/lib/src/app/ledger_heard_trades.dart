import 'package:ledger_captures/ledger_captures.dart';
import 'package:ledger_investments/ledger_investments.dart' show StockNames;

import '../core/diagnostics/error_log.dart';
import '../core/diagnostics/error_steps.dart';
import '../core/ledger/ledger.dart';
import '../core/ledger/repositories/market_data_repository.dart'
    show ListsStocks;
import '../core/ledger/services/entry_validator.dart' show TradeRun;
import 'ledger_past_trades.dart' show namesHeld;

/// What 通知匣 reads of the app's [ledger] for the trades in shares that
/// wait there ([TradesBook]): its accounts, holdings and trades, and the
/// names of the stocks from [names], the exchanges' lists.
final class LedgerHeardTrades implements TradesBook {
  const LedgerHeardTrades(this.ledger, {this.names});

  final Ledger ledger;

  /// Where every listed stock's name comes from; none in the preview.
  final ListsStocks? names;

  /// The kinds of account shares are settled on.
  static const _settles = {
    AccountKind.bank,
    AccountKind.cash,
    AccountKind.wallet,
  };

  @override
  List<CaptureCard> get accounts => [
    for (final a in ledger.accounts.open)
      // A broker of the exchanges is paid in NT$.
      if (_settles.contains(a.kind) && a.currency == homeCode)
        CaptureCard(id: a.id, name: a.name),
  ];

  /// The trades booked from here that the book still has, the latest first.
  Iterable<(CaptureTrade, Entry)> get _booked sync* {
    for (final c in ledger.captures.done) {
      if (c.trade case final trade?) {
        if (ledger.entries.byId(c.entryId) case final entry?) {
          yield (trade, entry);
        }
      }
    }
  }

  @override
  String? get lastAccount {
    final open = {for (final a in accounts) a.id};
    return _booked.map((b) => b.$2.account).where(open.contains).firstOrNull;
  }

  @override
  String? codeOf(String name) {
    for (final (trade, entry) in _booked) {
      if (trade.name == name && entry.holding != null) return entry.holding;
    }
    // By the whole name alone: a part of it would be told from one of the
    // few stocks the book has, not from every one there is.
    return StockNames(namesHeld(ledger)).codeNamed(name);
  }

  @override
  Future<Map<String, String>> listed(Set<String> names) async {
    final all = StockNames(await _lists());
    return {for (final name in names) name: ?all.codeOf(name)};
  }

  /// Every stock to choose one from: the exchanges' and the book's own.
  Future<StockNames> stocks() async =>
      StockNames({...await _lists(), ...namesHeld(ledger)});

  /// The exchanges' lists; none when they cannot be had, which is noted.
  Future<Map<String, String>> _lists() async {
    try {
      return await names?.listedNames() ?? const {};
    } on Object catch (error, stack) {
      ErrorLog.instance.record(ErrorSteps.stockNames, error, stack);
      return const {};
    }
  }

  @override
  List<Entry> tradesOf(String code) => ledger.entryQueryService.tradesOf(code);

  @override
  SharesRun run() => _Shares(ledger.entryValidator.tradeRun());
}

/// The ledger's run of trades, as 通知匣 checks them.
final class _Shares implements SharesRun {
  _Shares(this._run);

  final TradeRun _run;

  @override
  bool holds(Entry trade) => _run.holds(trade);

  @override
  void add(Entry trade) => _run.add(trade);
}
