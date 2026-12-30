import 'package:core/foundation_values.dart' show BusinessDate;

import '../../../core/ledger/ledger.dart';
import '../../../core/messages/amount_messages.dart' show ratesStoppedWords;
import '../../../core/ledger/app_holidays.dart';

/// How many business days may pass with no newer board before the
/// accounts page says where a kept rate stopped: a week of business days.
/// Counted in business days, since the bank posts
/// no board on a day off, so a long closure such as the Lunar New Year
/// (2025: no board from Friday 1/24 to Monday 2/3) is not a stale rate.
/// Unrelated to `doubtfulMoveKeptDays` (30), which is about moves
/// kept in doubt, not rates.
const staleRateBusinessDays = 5;

/// The foreign currencies of [accounts] whose rate kept for [today] has
/// stopped, each with the day it is of, in the order the accounts first
/// name them. The day is the one the board's rate is of
/// ([MarketDataReader.rateOn]), else the latest day kept. A rate has
/// stopped when a later board is kept without it, or when no board came
/// for more than [staleRateBusinessDays] business days after it
/// ([AppHolidays]; a year it does not cover counts weekends only).
List<(String, BusinessDate)> staleRates(
  Iterable<Account> accounts,
  MarketDataReader market,
  DateTime today,
) {
  final day = BusinessDate.of(today);
  final boards = market.history.buying;
  final latest = boards.latestDay;
  bool stopped(BusinessDate of) =>
      (latest != null && latest.isAfter(of) && !latest.isAfter(day)) ||
      AppHolidays.office
          .addBusinessDays(of, staleRateBusinessDays)
          .value
          .isBefore(day);
  final seen = <String>{};
  return [
    for (final a in accounts)
      if (a.foreign && seen.add(a.currency))
        if (market.rateOn(a.currency, today)?.of ?? boards.latestOf(a.currency)
            case final of? when stopped(of))
          (a.currency, of),
  ];
}

/// The light note under the net worth: 「美元匯率停在 9/1」, one for each of
/// [stale] ([staleRates]); null for none.
String? staleRatesNote(List<(String, BusinessDate)> stale) => stale.isEmpty
    ? null
    : ratesStoppedWords([
        for (final (currency, of) in stale) (currency, of.month, of.day),
      ]);
