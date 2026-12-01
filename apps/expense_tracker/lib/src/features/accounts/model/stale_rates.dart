import 'package:core/foundation_values.dart' show BusinessDate;
import 'package:design/display/amount.dart' show currencyName;

import '../../../core/ledger/ledger.dart';

/// How many days old a kept rate may be before the accounts page says
/// where it stopped: a week covers weekends and the usual holidays.
const staleRateDays = 7;

/// The foreign currencies of [accounts] whose rate kept for [today] is of
/// a day more than [staleRateDays] before it, each with that day, in the
/// order the accounts first name them. The day is the one the board's
/// rate is of ([MarketDataReader.rateOn]), else the latest day kept.
List<(String, BusinessDate)> staleRates(
  Iterable<Account> accounts,
  MarketDataReader market,
  DateTime today,
) {
  final day = BusinessDate.of(today);
  final seen = <String>{};
  return [
    for (final a in accounts)
      if (a.foreign && seen.add(a.currency))
        if (market.rateOn(a.currency, today)?.of ??
                market.history.buying.latestOf(a.currency)
            case final of? when of.daysUntil(day) > staleRateDays)
          (a.currency, of),
  ];
}

/// The light note under the net worth: 「美元匯率停在 9/1」, one for each of
/// [stale] ([staleRates]); null for none.
String? staleRatesNote(List<(String, BusinessDate)> stale) => stale.isEmpty
    ? null
    : [
        for (final (currency, of) in stale)
          '${currencyName(currency)}匯率停在 ${of.month}/${of.day}',
      ].join('、');
