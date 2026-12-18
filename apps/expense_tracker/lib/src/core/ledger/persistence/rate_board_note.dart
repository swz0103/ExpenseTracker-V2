// A rate board had but not readable is on record, not silent (F22).
import 'package:market/market_data.dart';

import '../../diagnostics/error_log.dart';
import '../../diagnostics/error_steps.dart';

/// The reasons [MarketDataGateway.bankRates] gives for a board it had
/// but could not read.
const unreadableBoard = {'Bad board', 'Bad rate'};

/// The board of [fetched], or null when there is none. A board had but
/// not readable, as against none had (no connection, a server down), is
/// written to the diagnostics log, also when an older board stands in
/// for it.
BankRates? boardOrNoted(MarketResult<BankRates> fetched) {
  if (fetched.reason case final why? when unreadableBoard.contains(why)) {
    ErrorLog.instance.record(ErrorSteps.rateBoard, why);
  }
  return fetched.value;
}
