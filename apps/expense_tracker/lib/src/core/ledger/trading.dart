import 'dart:math' show max, min;

import 'package:core/foundation_values.dart';
import 'package:ledger_trade_costs/calc/charges.dart';
export 'package:ledger_trade_costs/calc/charges.dart' show BrokerMinimums;
import 'package:ledger_trade_costs/calc/settlement.dart';
import 'package:ledger_trade_costs/model/trade_values.dart';
import 'package:ledger_trade_costs/rules/instruments.dart';

import 'app_holidays.dart';

/// The broker's discount on the fee before it is set, in basis points of
/// the full fee: 6折. The preference 券商手續費折扣 changes it for the
/// phone, and an account's own discount for that account; this is
/// the preference's default.
const defaultBrokerDiscount = 6000;

/// [code] as the exchanges write it: no spaces, upper case, without a
/// `.TW` or `.TWO` ending.
String tidyCode(String code) => tidyStockCode(code);

/// Whether the exchanges quote [code] in NT$, so its closing price can be
/// fetched.
bool quotable(String code) =>
    isTaiwanSymbol(code) && !quotedInForeignCurrency(code);

/// Suggested charges for the composer, from the ledger's own Taiwan rules
/// (`TaiwanTradeCharges`, `TaiwanRates`), so what it suggests is what the
/// ledger would work out. The person can still type what was charged.
final _twd = Currency.of(Currency.ntd);

Money _ntd(int amount) => Money(_twd, BigInt.from(amount));

BusinessDate _day(DateTime date) =>
    BusinessDate(date.year, date.month, date.day);

/// The broker's fee on a trade of [amount] for [shares]: 0.1425% at the
/// [discount] (basis points of the full fee, 6折 unless set), at least
/// the broker's [minimums] (NT$20 a board lot, NT$1 an odd lot
/// unless set).
int brokerFee(
  int amount,
  int shares, {
  int discount = defaultBrokerDiscount,
  BrokerMinimums minimums = BrokerMinimums.standard,
}) {
  if (amount <= 0 || shares <= 0) return 0;
  final quantity = ShareQuantity.parse('$shares');
  final charges = minimums.charges(discount);
  return charges.fee(_ntd(amount), quantity).minorUnits.toInt();
}

/// The securities transaction tax on selling [shares] of [code] for
/// [amount] on [tradedOn], at that day's rate for what the code says it is
/// (`instrumentKindOf`). A [dayTrade] of a stock pays the day-trade rate of
/// the dated table while it lasts.
int saleTax(
  String code,
  int amount,
  int shares,
  DateTime tradedOn, {
  bool dayTrade = false,
}) {
  if (amount <= 0 || shares <= 0) return 0;
  final kind = instrumentKindOf(code);
  try {
    return TaiwanTradeCharges()
        .sellTax(
          _ntd(amount),
          ShareQuantity.parse('$shares'),
          kind: kind,
          tradedOn: _day(tradedOn),
          dayTrade: dayTrade,
        )
        .minorUnits
        .toInt();
  } on InvestmentException {
    // Before the rates on record: nothing to suggest.
    return 0;
  }
}

/// Whether a sale of [code] the day it was bought pays another tax
/// ([saleTax]): a company's shares alone; anything else pays its own
/// either way.
bool dayTradeTaxed(String code) =>
    instrumentKindOf(code) == InstrumentKind.stock;

/// The NHI supplementary premium (二代健保) withheld from a cash dividend
/// of [gross] paid on [paidOn], with [stockShares] given beside it (配股):
/// 2.11% once one payment reaches NT$20,000. Shares given count at their
/// par value, NT$10 each ([stockDividendPar]), towards the threshold and
/// the premium alike, as the NHI counts a stock dividend; the premium is
/// withheld from the cash, so never more than [gross].
int dividendPremium(int gross, DateTime paidOn, {int stockShares = 0}) {
  if (gross <= 0) return 0;
  final base = gross + max(0, stockShares) * stockDividendPar;
  try {
    final premium = supplementaryPremium(_ntd(base), paidOn: _day(paidOn));
    return min(premium.minorUnits.toInt(), gross);
  } on InvestmentException {
    // Before the rates on record: nothing to suggest.
    return 0;
  }
}

/// Whether the premium on a dividend of [code] follows from its amount
/// ([dividendPremium]): for a company's own shares, and for the interest of
/// its convertible bonds, asked at the same rate and threshold. What an ETF
/// pays out is part dividends, part interest, gains and the investors' own
/// money (收益平準金); the premium is asked of the first two, each on its
/// own, and the shares of each are for the 收益分配通知書 to say. So are a
/// depositary receipt's and an ETN's, which are no dividends of a Taiwan
/// company.
///
/// Last checked: 2027-01-02. Next check: 2027-12-01.
///
/// Sources: 健保署「二代健保補充保險費-常見Q&A」 Q1 for what is asked, and
/// 臺灣證券交易所 ETF e添富, the notice of 0056 of 2026-10-20 (dividends
/// 17.97%, gains 82.03%). Retrieved: 2027-01-02.
bool premiumFollowsAmount(String code) => switch (instrumentKindOf(code)) {
  InstrumentKind.stock || InstrumentKind.convertibleBond => true,
  _ => false,
};

/// The par value of one share given as a stock dividend, in NT$: what
/// the NHI counts it at ([dividendPremium]).
const stockDividendPar = 10;

/// When a trade on [day] settles: two exchange days later (T+2) on
/// [AppHolidays.market], which skips weekends (make-up workdays too, as
/// the exchanges neither trade nor settle on them), public holidays and
/// the market's own closures. [WeekendsOnly]
/// when a day counted is in a year the calendars do not cover: only
/// weekends were skipped there, for the form to say so.
BusinessDayAnswer<BusinessDate> settlementDay(DateTime day) =>
    taiwanSettlementDate(_day(day), AppHolidays.market);
