/// Amounts worked out from a price, exactly. A close comes as a decimal
/// (662.05) that a double holds only nearly: 2,730 shares at 662.05 is
/// 1,807,396.5, which as doubles is 1,807,396.4999... and would round
/// the wrong way. The price is taken as the shortest decimal that names
/// the double (662.05, 0.00001234), and the product is then whole
/// numbers only, so a price finer than any step still counts in full.
library;

import '../percent/percent.dart' show divideRounded;
import 'power_of_ten.dart';
import 'rounded_divide.dart' show roundedDivide;

/// Steps of a price as a quote shows it: 1/10,000 of the currency's
/// unit.
const priceScale = 10000;

/// [price] in steps of [priceScale]: 662.05 → 6,620,500.
int scaledPrice(double price) => (price * priceScale).round();

/// [count] of something at [price] each, in whole units, rounded half
/// away from zero: 2,730 at 662.05 → 1,807,397; 1,000,000 at
/// 0.00001234 → 12.
int timesPrice(int count, double price) {
  // Most prices are steps of [priceScale] (662.05): whole numbers at once.
  if (price.abs() < 1e10) {
    final steps = scaledPrice(price);
    if (steps / priceScale == price) {
      return divideRounded(count * steps, priceScale);
    }
  }
  final (digits, decimals) = _written(price);
  return roundedDivide(
    BigInt.from(count) * digits,
    BigInt.from(10).pow(decimals),
  ).toInt();
}

/// [price] as whole digits and how many of them are decimals, from the
/// shortest decimal that names it: 662.05 → (66205, 2), 1e-7 → (1, 7).
(BigInt, int) _written(double price) {
  if (price.isNaN || price.isInfinite) {
    throw ArgumentError.value(price, 'price', 'not a finite number');
  }
  final text = price.toString();
  final exponentAt = text.indexOf('e');
  final mantissa = exponentAt < 0 ? text : text.substring(0, exponentAt);
  final exponent = exponentAt < 0
      ? 0
      : int.parse(text.substring(exponentAt + 1));
  final parts = mantissa.split('.');
  final fraction = parts.length > 1 ? parts[1] : '';
  final digits = BigInt.parse('${parts[0]}$fraction');
  final decimals = fraction.length - exponent;
  return decimals >= 0
      ? (digits, decimals)
      : (digits * BigInt.from(powerOfTen(-decimals)), 0);
}
