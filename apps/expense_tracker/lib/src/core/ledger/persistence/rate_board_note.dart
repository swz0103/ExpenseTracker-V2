// A rate board had but not readable is on record, not silent (F22).
import 'package:market/market_data.dart';

import '../../diagnostics/error_log.dart';
import '../../diagnostics/error_steps.dart';

/// The reasons [MarketDataGateway.rates] gives for a board it had
/// but could not read.
const unreadableBoard = {'Bad board', 'Bad rate'};

/// The board of [fetched], or null when there is none. A board had but
/// not readable, as against none had (no connection, a server down), is
/// written to the diagnostics log, also when an older board or the spare
/// source's stands in for it.
DayRates? boardOrNoted(MarketResult<DayRates> fetched) {
  if (fetched.reason case final why? when unreadableBoard.contains(why)) {
    ErrorLog.instance.record(ErrorSteps.rateBoard, why);
  }
  return fetched.value;
}
