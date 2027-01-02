import 'package:flutter/foundation.dart' show Listenable;
import 'package:ledger_trade_costs/rules/instruments.dart'
    show quotedInForeignCurrency;

import '../../../core/platform/sync_job.dart';
import '../../../core/ledger/ledger.dart';
import '../../../core/ledger/repositories/market_data_repository.dart'
    show ListsStocks, TypesCloses;
import '../../../core/ledger/persistence/sql_ledger_data_source.dart';
import '../../../core/messages/market_messages.dart';
import 'price_history.dart';
import 'price_months.dart';

/// Closing prices and exchange rates for a ledger, fetched at most every
/// [SqlLedgerDataSource.marketGap]: when the ledger opens, when the app
/// comes back, and at once when a stock without a close is bought, or the first account in
/// another currency is kept. A stock the exchanges do not quote is named
/// rather than left to look like it has a value. Only what the ledger
/// needs is asked: no stock list without shares held, and the rates only
/// while an account is kept in another currency ([_ratesWanted]),
/// as docs/privacy.md says.
final class MarketFeed extends SyncJob
    implements PriceHistory, TypesCloses, ListsStocks {
  /// Fetches for the ledger whose [_holdings] it reads and sets with
  /// [_commands], and whose [_changes] tell it a new stock was bought;
  /// [_ratesWanted] says, each time, whether it keeps an account in
  /// another currency.
  MarketFeed(
    this._source, {
    required this._changes,
    required this._holdings,
    required this._commands,
    required this._today,
    required this._ratesWanted,
    super.clock,
    this.kept,
  }) : super('收盤價與匯率', gap: SqlLedgerDataSource.marketGap) {
    _changes.addListener(_changed);
  }

  final SqlLedgerDataSource _source;
  final Listenable _changes;
  final HoldingReader _holdings;
  final HoldingCommands _commands;

  /// Whether the ledger keeps an account in another currency: the bank's
  /// rates are fetched only then.
  final bool Function() _ratesWanted;

  /// Whether the last fetch asked for the rates, so the first account in
  /// another currency has them at once.
  var _ratesAsked = false;

  /// The ledger's today, read each time.
  final DateTime Function() _today;

  /// Where finished months of daily closes are kept, sealed, so a
  /// holding's chart asks the exchanges only for what it has not seen;
  /// none in tests.
  final PriceMonths? kept;

  /// What is known of the charted stocks' past months, [kept] and read.
  late final _known = KnownMonths(kept);

  /// The codes held at the last fetch, so a new one is fetched at once.
  var _asked = <String>{};

  /// The stocks held whose closes are asked for: of an ETF quoted in a
  /// foreign currency none is, as it would be no NT$.
  Set<String> get _held => {
    for (final h in _holdings.all)
      if (h.shares > 0 && !quotedInForeignCurrency(h.code)) h.code,
  };

  /// A change came while a fetch was under way: looked at again once it
  /// ends, since that fetch read the ledger before it.
  var _pending = false;

  var _disposed = false;

  void _changed() {
    if (_disposed) return;
    final held = _held;
    final fresh = held.difference(_asked).where((c) => !_holdings.hasQuote(c));
    final rates = !_ratesAsked && _ratesWanted();
    if (fresh.isEmpty && !rates) return;
    if (busy) {
      _pending = true;
    } else {
      refresh(force: true).ignore();
    }
  }

  @override
  Future<void> refresh({bool force = false}) async {
    await attempt(force: force, _fetch);
    if (_pending && !busy) {
      _pending = false;
      _changed();
    }
  }

  Future<String?> _fetch() async {
    final codes = _held;
    _asked = codes;
    final wantsRates = _ratesAsked = _ratesWanted();
    // Closes and rates come from different places: asked side by side;
    // none of the closes without shares held (no list is fetched for no
    // code), none of the rates without an account in another currency.
    final (quotes, rates) = await (
      _source.refreshQuotes(codes, reshapedBy: _holdings.reshapedBy),
      wantsRates ? _source.refreshRates() : Future.value(false),
    ).wait;
    if (quotes || rates) _publish();
    return marketProblem(
      missed: _source.unquoted,
      offline: _source.exchangesUnreachable,
      // A rate doubted by a fetch before the last account in another
      // currency went is no longer this ledger's problem.
      doubted: [
        ..._source.doubtfulCloses,
        if (wantsRates) ..._source.doubtfulRates,
      ],
    );
  }

  /// What the book keeps of the market, given to the ledger.
  void _publish() {
    final market = _source.market();
    _commands.setMarket(
      holdings: market.holdings,
      moves: market.moves,
      rates: market.rates,
      sellRates: market.sellRates,
      quotedOn: market.quotedOn,
      quoteDays: market.days,
      typedQuotes: market.typed,
      history: market.history,
    );
  }

  /// Keeps [price], typed by hand, as [code]'s price
  /// (`MarketSync.typeClose`), and gives the ledger the market anew.
  @override
  Future<void> typeClose(String code, double price) async {
    await _source.typeClose(code, price);
    if (!_disposed) _publish();
  }

  @override
  Future<Map<String, String>> listedNames() async =>
      await _source.gateway?.listedNames() ?? const {};

  /// [code]'s closes from [from] to today, oldest first, for its chart.
  ///
  /// What is kept on the phone is drawn first ([onPartial]); then, newest
  /// first: the last [PriceHistoryRun.dailyMonths] months day by day (TWSE's month
  /// report, or TPEx's for a stock traded over the counter); then each
  /// older year not yet seen from TWSE's year report, as one point a
  /// month at the month's start: its weighted average price, the one
  /// figure that report gives (it has no month's close); then the older
  /// months day by day, each replacing its month's figure. So a chart
  /// back five years is drawn whole after a dozen requests, not sixty.
  ///
  /// A month's figure is only drawn: it is never a close, and never
  /// reaches the dated table net worth reads. The days fetched are kept
  /// there (`keepPastCloses`), so a past day's net worth has its
  /// close without waiting for daily fetches.
  ///
  /// Months before this one, and their figures, are kept ([kept]) once
  /// read; this month is asked again (the gateway keeps it for 20
  /// minutes). Requests go one at a time per exchange (the gateway paces
  /// them); at the first that cannot be read the run stops, and the rest
  /// are left to be asked next time. A month is kept empty
  /// only when both exchanges said they have no trade of it; one kept
  /// empty is asked again once a run.
  ///
  /// Each request names [code] to the exchange (TWSE or TPEx), as their
  /// month and year reports are per stock; the day lists the prices come
  /// from are one for all. None for an ETF quoted in a foreign currency,
  /// whose line would stand beside an average cost in NT$.
  @override
  Future<PriceLine> history(
    String code,
    DateTime from, {
    void Function(PriceLine closes)? onPartial,
  }) async {
    final gateway = _source.gateway;
    if (gateway == null || quotedInForeignCurrency(code)) return PriceLine.none;
    await _known.load();
    final run = PriceHistoryRun(
      gateway,
      _known,
      code,
      from: from,
      today: _today(),
      onPartial: onPartial,
    );
    await run.read();
    if (run.changed) await _known.write();
    if (await _source.keepPastCloses(
      code,
      run.closes,
      reshapedBy: _holdings.reshapedBy,
    )) {
      _publish();
    }
    return run.line;
  }

  @override
  void dispose() {
    _disposed = true;
    _changes.removeListener(_changed);
    super.dispose();
  }
}
