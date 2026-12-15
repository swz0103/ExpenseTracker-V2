/// Ten to a power: the minor units of a whole unit of a currency.
library;

/// 10 to the [exponent], 1 for 0 (or less): 100 for a currency of two
/// decimals. Exact in `int`, unlike `pow`, which is a `num`. The one copy
/// the amount's parser and its figures share (review 144 R144-6).
int powerOfTen(int exponent) {
  var result = 1;
  for (var i = 0; i < exponent; i++) {
    result *= 10;
  }
  return result;
}
