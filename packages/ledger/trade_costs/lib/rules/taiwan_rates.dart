import 'package:core/foundation_values.dart';

import '../model/trade_values.dart';

/// Taiwan's tax and premium rates in force from [from]. Suggestions use
/// the rates of the trade's or payment's own date, so a change in the law
/// never changes an older suggestion. Taxes are per ten
/// thousand of the gross; the premium in basis points.
///
/// Last checked: 2027-01-02. Next check: 2027-07-01.
///
/// Sources, retrieved 2027-01-02:
/// * 證券交易稅條例第 2 條 to 第 2 條之 2, the text of 2025-01-02:
///   https://law.moj.gov.tw/LawClass/LawAll.aspx?pcode=G0340078
/// * its 第 2 條之 1 as amended, 財政部, 2026-12-22 (cntId
///   1f51a60c163e4da1962593911ad4405e of https://www.mof.gov.tw)
/// * convertible bonds are among the bonds exempt: 證券櫃檯買賣中心
///   「櫃檯買賣市場債券制度簡介」:
///   https://www.tpex.org.tw/zh-tw/bond/service/introduction/tpex-bond.html
/// * warrants: 財政部稅務入口網, question 6209, 2026-06-09, 「千分之1」:
///   https://www.etax.nat.gov.tw/etwmain/tax-info/understanding/tax-q-and-a/national/securities-transaction-tax/filing/PQglq6z
/// * the premium: 健保署「二代健保補充保險費-常見Q&A」, Q1
final class TaiwanRates {
  const TaiwanRates._({
    required this.from,
    required this.stockTax,
    required this.dayTradeTax,
    required this.etfTax,
    required this.bondEtfTax,
    required this.activeBondEtfTax,
    required this.bondTax,
    required this.premiumBasisPoints,
    required this.premiumThreshold,
    required this.premiumCap,
  });

  final BusinessDate from;
  final int stockTax;
  final int dayTradeTax;

  /// What the law asks of every security that is neither a share nor a
  /// right to one (證券交易稅條例第 2 條第 2 款): ETFs, depositary receipts,
  /// ETNs and warrants.
  final int etfTax;

  /// Bond ETFs that follow an index are exempt from 2017 through 2036 by
  /// law (證券交易稅條例第 2 條之 1, the extension passed 2026-12-22).
  final int bondEtfTax;

  /// Actively managed bond ETFs are exempt from 2027 through 2036, by the
  /// same extension; before it they pay what any ETF does.
  final int activeBondEtfTax;

  /// Bonds of companies, convertible ones included, are exempt from 2010
  /// through 2036, by the same law and extension.
  final int bondTax;
  final int premiumBasisPoints;

  /// In whole New Taiwan dollars.
  final int premiumThreshold;

  /// The most of one payment the premium is taken on, in whole New
  /// Taiwan dollars: a payment past it pays the premium on this much.
  final int premiumCap;

  /// Oldest first, each row the law as enacted from its date; a date past
  /// the last row takes the last row. Day-trade tax is halved from
  /// 2017-04-28 through 2027-12-31 by law; an extension adds a row here.
  /// The 2028 and 2037 rows are not forecasts: they are the end dates the
  /// law sets for the day-trade halving and the exemption of bonds and
  /// bond ETFs.
  static final history = List<TaiwanRates>.unmodifiable([
    TaiwanRates._(
      from: BusinessDate(2016, 1, 1),
      stockTax: 30,
      dayTradeTax: 30,
      etfTax: 10,
      bondEtfTax: 10,
      activeBondEtfTax: 10,
      bondTax: 0,
      premiumBasisPoints: 191,
      premiumThreshold: 20000,
      premiumCap: 10000000,
    ),
    TaiwanRates._(
      from: BusinessDate(2017, 1, 1),
      stockTax: 30,
      dayTradeTax: 30,
      etfTax: 10,
      bondEtfTax: 0,
      activeBondEtfTax: 10,
      bondTax: 0,
      premiumBasisPoints: 191,
      premiumThreshold: 20000,
      premiumCap: 10000000,
    ),
    TaiwanRates._(
      from: BusinessDate(2017, 4, 28),
      stockTax: 30,
      dayTradeTax: 15,
      etfTax: 10,
      bondEtfTax: 0,
      activeBondEtfTax: 10,
      bondTax: 0,
      premiumBasisPoints: 191,
      premiumThreshold: 20000,
      premiumCap: 10000000,
    ),
    TaiwanRates._(
      from: BusinessDate(2021, 1, 1),
      stockTax: 30,
      dayTradeTax: 15,
      etfTax: 10,
      bondEtfTax: 0,
      activeBondEtfTax: 10,
      bondTax: 0,
      premiumBasisPoints: 211,
      premiumThreshold: 20000,
      premiumCap: 10000000,
    ),
    TaiwanRates._(
      from: BusinessDate(2027, 1, 1),
      stockTax: 30,
      dayTradeTax: 15,
      etfTax: 10,
      bondEtfTax: 0,
      activeBondEtfTax: 0,
      bondTax: 0,
      premiumBasisPoints: 211,
      premiumThreshold: 20000,
      premiumCap: 10000000,
    ),
    TaiwanRates._(
      from: BusinessDate(2028, 1, 1),
      stockTax: 30,
      dayTradeTax: 30,
      etfTax: 10,
      bondEtfTax: 0,
      activeBondEtfTax: 0,
      bondTax: 0,
      premiumBasisPoints: 211,
      premiumThreshold: 20000,
      premiumCap: 10000000,
    ),
    TaiwanRates._(
      from: BusinessDate(2037, 1, 1),
      stockTax: 30,
      dayTradeTax: 30,
      etfTax: 10,
      bondEtfTax: 10,
      activeBondEtfTax: 10,
      bondTax: 10,
      premiumBasisPoints: 211,
      premiumThreshold: 20000,
      premiumCap: 10000000,
    ),
  ]);

  /// The rates on [date]. Before 2016 there is no suggestion; the user
  /// types what was charged.
  static TaiwanRates on(BusinessDate date) {
    for (final rates in history.reversed) {
      if (rates.from.compareTo(date) <= 0) return rates;
    }
    throw const InvestmentException(InvestmentError.invalidInput);
  }
}
