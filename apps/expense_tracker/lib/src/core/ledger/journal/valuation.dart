import 'package:kernel/kernel.dart';
import 'package:ledger_postings/model/vocabulary.dart' show Owners;

import '../repositories/holding_repository.dart';
import '../repositories/market_data_repository.dart';
import '../services/dated_worth.dart';

/// What the journal's net worth values a unit at, as the app values it
/// (`BalanceService.netWorthAt`, D105): a stock ever held by the one
/// valuation of shares on a day ([sharesWorth]: the close of the day,
/// else the nearest earlier day's, in that day's shares, D58, else
/// today's price per whole share held that day, in today's shares); a
/// foreign currency at the day's buying rate
/// when held and selling rate when owed (D58, D59); any other unit (a
/// currency with no rate yet) at nothing, as the app counts it. Given to
/// the modules as they are installed (`ModuleHost.valuer`), and added to
/// [valuers] by [valueAsTheApp].
Valuer appValuer({
  required HoldingReader holdings,
  required MarketDataReader market,
}) => (unit, amount, asOf) {
  final day = asOf.date.asUtcMidnight;
  return switch (holdings.everByCode(unit)) {
    final h? => sharesWorth(
      holdings: holdings,
      market: market,
      held: h,
      day: day,
      counted: wholeUnits(amount),
    ),
    null => market.valueAtHomeOn(amount.toInt(), unit, day) ?? 0,
  };
};

/// Adds the [host]'s valuer, the app's ([appValuer]), to [contributions]:
/// how the journal's net worth is valued with no module, and the first
/// thing `installModules` does.
void valueAsTheApp(Contributions contributions, ModuleHost host) {
  if (host.valuer case final valuer?) {
    contributions.on(valuers).add(Owners.investments, valuer);
  }
}
