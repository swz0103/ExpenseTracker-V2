/// Money of one currency in another at a board's rates, in whole numbers:
/// the one conversion arithmetic of the books (ARC-06, `currency-fx`).
/// Which rate a day takes is the dated table's (`dated_figures.dart`,
/// D58) and which side of the board a balance is valued at is
/// [valuationSide]'s (D59); what is done with the rate found is here.
/// A rate is NT$ for one unit of a currency, a double taken to steps of
/// 1/1,000,000 ([scaledRate]) before any sum, and every sum rounds half
/// away from zero once ([roundedBigQuotient]).
library;

import '../money/money.dart' show Currency;
import '../src/foundation_values/fx.dart' show BoardSide, valuationSide;
import 'fixed_point.dart' show rateScale, roundedBigQuotient, scaledRate;

/// [minor] units of [currency] in whole NT$ at [rate] (NT$ for one unit
/// of it): [minor] itself for NT$, whatever the rate; null without a
/// rate, or with one below zero (or not a number): a broken rate never
/// turns an amount's sign.
int? atHome(int minor, String currency, double? rate) {
  if (currency == Currency.ntd) return minor;
  if (rate == null || !(rate >= 0)) return null;
  // minor / unit × rate, in whole numbers.
  return roundedBigQuotient(
    BigInt.from(minor) * scaledRate(rate),
    BigInt.from(unitOf(currency) * rateScale),
  );
}

/// The rate a [balance] of a foreign currency is valued at (D59): held
/// at the bank's [buying] rate, owed at its [selling] rate, the buying
/// rate standing in for a selling rate not known; null without either.
double? valuationRate(
  int balance, {
  required double? buying,
  required double? selling,
}) => switch (valuationSide(balance)) {
  BoardSide.buying => buying,
  BoardSide.selling => selling ?? buying,
};

/// What a [balance] of [currency] is worth in whole NT$, at the rate
/// [valuationRate] takes of [buying] and [selling]; null without one.
int? valueAtHome(
  int balance,
  String currency, {
  required double? buying,
  required double? selling,
}) => atHome(
  balance,
  currency,
  valuationRate(balance, buying: buying, selling: selling),
);

/// [amount] of [from] in the smallest units of [to], through NT$: [from]
/// at [fromRate] (the bank buys it of you), into [to] at [intoRate] (the
/// bank sells it to you). The amount itself when [from] is [to]; null
/// without a rate either side needs, a [fromRate] below zero, or an
/// [intoRate] of nothing or below.
int? convertThroughHome(
  int amount,
  String from,
  String to, {
  required double? fromRate,
  required double? intoRate,
}) {
  if (from == to) return amount;
  if (to == Currency.ntd) return atHome(amount, from, fromRate);
  if (intoRate == null || !(intoRate > 0)) return null;
  // NT$ per unit of [from] (one for NT$ itself), over NT$ per unit of
  // [to], in whole numbers: amount / unit(from) × rate(from) / rate(to)
  // × unit(to).
  final BigInt fromScaled;
  if (from == Currency.ntd) {
    fromScaled = BigInt.from(rateScale);
  } else {
    if (fromRate == null || !(fromRate >= 0)) return null;
    fromScaled = scaledRate(fromRate);
  }
  return roundedBigQuotient(
    BigInt.from(amount) * fromScaled * BigInt.from(unitOf(to)),
    BigInt.from(unitOf(from)) * scaledRate(intoRate),
  );
}

/// The smallest units in one of [currency]: 10 to the power of its
/// scale ([Currency.scaleOf], review 50 6).
int unitOf(String currency) =>
    BigInt.from(10).pow(Currency.scaleOf(currency)).toInt();
