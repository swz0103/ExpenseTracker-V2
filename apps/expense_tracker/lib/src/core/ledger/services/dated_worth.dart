import 'package:core/money/price.dart' show timesPrice;

import '../models/models.dart' show Holding;
import '../repositories/holding_repository.dart';
import '../repositories/market_data_repository.dart';

/// What [counted] shares of [held], as counted at the end of [day], are
/// worth in whole NT$: at the close [datedWorth] finds for [day], else
/// at the holding's price today in today's shares
/// ([HoldingReader.inTodaysShares]). The one valuation of shares held on
/// a day (ARC-06, `balance-net-worth`): the app's net worth
/// (`BalanceService.netWorth`, the shares then counted) and the
/// journal's (`appValuer`, the shares its postings hold) both ask it.
int sharesWorth({
  required HoldingReader holdings,
  required MarketDataReader market,
  required Holding held,
  required DateTime day,
  required int counted,
}) =>
    datedWorth(
      holdings: holdings,
      market: market,
      code: held.code,
      day: day,
      counted: counted,
    ) ??
    timesPrice(holdings.inTodaysShares(held.code, day, counted), held.price);

/// What [counted] shares of [code], as counted at the end of [day], are
/// worth in whole NT$ at a close older than the latest (D58, D105): the
/// close of [day], else of the nearest earlier day kept, in that day's
/// shares, or, for a close fetched on a later day, in the shares of then
/// (D123). Null when the close found is the latest kept, or none is kept
/// for [day] or before: the holding's price today then values them, in
/// today's shares, as the holdings show them ([sharesWorth]).
int? datedWorth({
  required HoldingReader holdings,
  required MarketDataReader market,
  required String code,
  required DateTime day,
  required int counted,
}) {
  final close = market.closeOn(code, day);
  if (close == null || close.found.isTodays) return null;
  final of = close.of;
  if (of == null || of == market.history.closes.latestOf(code)) return null;
  // A close fetched on a later day is a price of the shares after the
  // splits before that day (D123).
  final fetchedOn = market.history.closeFetchedOn(code, of)?.asUtcMidnight;
  return timesPrice(
    holdings.inSharesOf(
      code,
      day,
      counted,
      of.asUtcMidnight,
      fetchedOn: fetchedOn,
    ),
    close.figure,
  );
}
