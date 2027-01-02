import 'package:core/money/amount_parser.dart' show maxAmountUnits;
import 'package:core/money/price.dart' show priceScale, scaledPrice;

/// [price] where a trade of [shares] for [amount] is to keep it besides:
/// where it says what the amount over the shares does not, to the step a
/// quote is written in ([priceScale]). Null for none, for one no quote
/// writes, such as one worked back from a sum, and for one that no
/// longer makes the amount, which is the shares at the price cut to the
/// dollar, as brokers do, or rounded to it, as the app does.
double? keptPrice(double? price, {required int shares, required int amount}) {
  // What is not a number is not above 0 either.
  if (price == null || shares <= 0) return null;
  if (!(price > 0 && price <= maxAmountUnits)) return null;
  final steps = scaledPrice(price);
  if (steps / priceScale != price) return null;
  // Far off, the whole numbers below could be past what one holds.
  if ((shares * price - amount).abs() > 1) return null;
  final off = shares * steps - amount * priceScale;
  if (off.abs() >= priceScale) return null;
  return scaledPrice(amount / shares) == steps ? null : price;
}
