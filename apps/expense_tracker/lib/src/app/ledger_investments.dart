import 'package:ledger_investments/ledger_investments.dart';
import 'package:ledger_trade_costs/rules/instruments.dart' as instruments;

import '../core/diagnostics/error_log.dart';
import '../core/ledger/ledger.dart';
import '../core/ledger/ledger.dart' as order show newestFirst;
import '../core/platform/sync_job.dart';
import '../core/ledger/repositories/market_data_repository.dart'
    show ListsStocks, TypesCloses;
import '../features/backup/model/backup_manager.dart' show BackupManager;
import 'ledger_past_trades.dart';

/// The book as the returns read it ([TradeReads]), over the app's entries,
/// holdings (replayed from the trades) and trade lists, each the one place
/// its answer is decided. A stock's trades are every one written; the
/// returns take them through countedOn (the rate, the dividends expected
/// and 配息月份).
final class LedgerTrades implements TradeReads {
  const LedgerTrades(this._entries, this._holdings, this._trades);

  final EntryReader _entries;
  final HoldingReader _holdings;
  final EntryQueryService _trades;

  @override
  Iterable<String> get codes => _entries.holdingCodes;

  @override
  List<Holding> get holdings => _holdings.all;

  @override
  Holding? holding(String code) => _holdings.byCode(code);

  @override
  bool startedWith(String code) => _holdings.startedWith(code);

  @override
  int sharesOn(String code, DateTime day) => _holdings.sharesOn(code, day);

  @override
  List<Entry> tradesOf(String code) => _trades.tradesOf(code);

  @override
  List<Entry> tradesInBookOrder(String code) => _trades.tradesInBookOrder(code);
}

/// The returns of [ledger] as the screens show them, from the parts the
/// model reads (docs/architecture.md): one kept by
/// the ledger for the day until the entries or the market change, so
/// every page and rebuild reads what it worked out.
Returns returnsOf(Ledger ledger) {
  final today = ledger.today;
  return ledger.remember(
    ('returns', today),
    () => Returns(
      LedgerTrades(ledger.entries, ledger.holdings, ledger.entryQueryService),
      today: today,
    ),
    // The holdings rest on the entries and on the market.
    reads: const {Topic.entries, Topic.market},
  );
}

/// The book as 投資 and a holding's page read it ([InvestmentsBook]),
/// over the app's [ledger]: its holdings, market data, reports and trade
/// lists, each the one place that answer is decided, the app's [market]
/// feed for the closes and the short names it keeps. Booking a trade goes through the
/// composer, which writes through the ledger; the holdings are replayed by
/// the ledger and the closes fetched by the market feed.
final class LedgerInvestments implements InvestmentsBook {
  LedgerInvestments(this.ledger, {this.market, this.files})
    : _trades = LedgerTrades(
        ledger.entries,
        ledger.holdings,
        ledger.entryQueryService,
      );

  final Ledger ledger;
  final SyncJob? market;

  /// Where a broker's statements are chosen; none in the preview.
  final BackupManager? files;
  final LedgerTrades _trades;

  @override
  Iterable<String> get codes => _trades.codes;

  @override
  List<Holding> get holdings => _trades.holdings;

  @override
  Holding? holding(String code) => ledger.holding(code);

  @override
  bool startedWith(String code) => _trades.startedWith(code);

  @override
  int sharesOn(String code, DateTime day) => _trades.sharesOn(code, day);

  @override
  List<Entry> tradesOf(String code) => _trades.tradesOf(code);

  @override
  List<Entry> tradesInBookOrder(String code) => _trades.tradesInBookOrder(code);

  @override
  int get marketValue => ledger.holdings.marketValue;

  @override
  int get costBasis => ledger.holdings.costBasis;

  @override
  int get dayChange => ledger.holdings.dayChange;

  @override
  int get worthBeforeDay => ledger.holdings.worthBeforeDay;

  @override
  int get lateCloses => ledger.holdings.lateCloses;

  @override
  bool moveTold(String code) => ledger.holdings.moveTold(code);

  @override
  int get realizedGain => ledger.holdings.realizedGain;

  @override
  int get dividendsPaid => ledger.holdings.dividends;

  @override
  int dividendsIn(int year, int month) =>
      ledger.reportService.dividends(year, month);

  @override
  bool hasQuote(String code) => ledger.holdings.hasQuote(code);

  @override
  DateTime? get quotedOn => ledger.marketData.quotedOn;

  @override
  DateTime? olderClose(String code) => ledger.marketData.olderQuote(code);

  @override
  DateTime? typedOn(String code) => ledger.marketData.typedQuotes.contains(code)
      ? ledger.marketData.quoteDays[code]
      : null;

  @override
  List<Lot> lotsOf(String code) => ledger.holdings.lotsOf(code);

  @override
  double? reshapedBy(String code, DateTime day) =>
      ledger.holdings.reshapedBy(code, day);

  @override
  Holding? everHeld(String code) => ledger.holdings.everByCode(code);

  @override
  Comparator<Entry> get newestFirst => order.newestFirst(ledger.entries);

  @override
  String get mainAccount => ledger.accounts.main;

  @override
  bool isEtf(String code) => instruments.isEtf(code);

  @override
  bool inForeignCurrency(String code) =>
      instruments.quotedInForeignCurrency(code);

  @override
  Returns get returns => returnsOf(ledger);

  @override
  late final Quotes? quotes = switch (market) {
    final job? => _MarketQuotes(job),
    null => null,
  };

  @override
  late final PastTrades past = LedgerPastTrades(
    ledger,
    listed: switch (market) {
      final ListsStocks listed => listed,
      _ => null,
    },
    files: files,
  );

  @override
  late final ShortNamesKept shortNames = _KeptNames(ledger);

  @override
  PriceHistory? get prices => switch (market) {
    final PriceHistory history => history,
    _ => null,
  };

  @override
  void record(String what, Object error, [StackTrace? stack]) =>
      ErrorLog.instance.record(what, error, stack);
}

/// The app's market feed as the pages hear it.
final class _MarketQuotes implements Quotes {
  _MarketQuotes(this._job);

  final SyncJob _job;

  @override
  bool get busy => _job.busy;

  @override
  String? get problem => _job.problem;

  @override
  Future<void> refresh({bool force = false}) => _job.refresh(force: force);

  @override
  Future<void> typeClose(String code, double price) => switch (_job) {
    final TypesCloses feed => feed.typeClose(code, price),
    _ => Future.value(),
  };

  @override
  void addListener(void Function() listener) => _job.addListener(listener);

  @override
  void removeListener(void Function() listener) =>
      _job.removeListener(listener);
}

/// The short names the book keeps as 投資 hears them.
final class _KeptNames implements ShortNamesKept {
  _KeptNames(this._ledger);

  final Ledger _ledger;

  @override
  String? of(String code) => _ledger.settings.stockNames[code];

  @override
  void keep(String code, String? name) =>
      _ledger.settingsCommands.nameStock(code, name);

  @override
  void addListener(void Function() listener) =>
      _ledger.settings.changes.addListener(listener);

  @override
  void removeListener(void Function() listener) =>
      _ledger.settings.changes.removeListener(listener);
}
