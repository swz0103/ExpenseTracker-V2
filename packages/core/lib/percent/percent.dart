/// Ratios and percentages, with one rounding policy for all of them:
/// half away from zero (2.5 → 3, -2.5 → -3), worked out exactly on
/// whole numbers where the inputs are whole.
library;

import '../money/amount_format.dart' show roundHalfAwayFromZero;

/// [numerator] / [denominator] rounded half away from zero: 7 / 2 → 4,
/// -7 / 2 → -4, 10 / 3 → 3. Throws on a zero [denominator].
int divideRounded(int numerator, int denominator) {
  if (denominator == 0) {
    throw ArgumentError.value(denominator, 'denominator', 'is zero');
  }
  final negative = (numerator < 0) != (denominator < 0);
  final n = numerator.abs();
  final d = denominator.abs();
  var quotient = n ~/ d;
  if ((n % d) * 2 >= d) quotient += 1;
  return negative ? -quotient : quotient;
}

/// [part] of [whole] as a whole percent: 1 of 3 → 33, 1 of 8 → 13
/// (12.5 rounds up), 50174 of 50000 → 100. 0 when [whole] is 0.
///
/// A rounded percent is for showing. Whether [part] is over [whole] is
/// [isOver], never `percent > 100`.
int percent(int part, int whole) =>
    whole == 0 ? 0 : divideRounded(part * 100, whole);

/// [part] of [whole] as a percent in tenths, for one decimal: 9 of 1000
/// → 9 (0.9%), 1 of 3 → 333 (33.3%), -1 of 8 → -125 (-12.5%). 0 when
/// [whole] is 0.
int percentTenths(int part, int whole) =>
    whole == 0 ? 0 : divideRounded(part * 1000, whole);

/// Each of [parts] of their sum as a percent in tenths, 1000 of them all
/// told, for a list that says what a whole is made of: each rounded on its
/// own, three thirds would come to 99.9%. Rounded down, what is then left goes a tenth each to those that
/// lost the most by it, the earlier of two alike. All 0 when they are; none
/// of [parts] may be negative.
List<int> partTenths(List<int> parts) {
  final whole = parts.fold(0, (sum, part) => sum + part);
  if (whole == 0) return List.filled(parts.length, 0);
  final tenths = [for (final part in parts) part * 1000 ~/ whole];
  final int left = 1000 - tenths.fold(0, (sum, tenth) => sum + tenth);
  final byLoss = [for (var i = 0; i < parts.length; i++) i]
    ..sort((a, b) {
      final more = (parts[b] * 1000 % whole).compareTo(parts[a] * 1000 % whole);
      return more != 0 ? more : a.compareTo(b);
    });
  for (final i in byLoss.take(left)) {
    tenths[i]++;
  }
  return tenths;
}

/// A ratio held as a double (0.1234 for 12.34%) as a percent in tenths,
/// half away from zero from the ratio as written: 0.1234 → 123,
/// -0.00949 → -9, 0.0125 → 13.
int ratioTenths(double ratio) => roundHalfAwayFromZero(ratio * 100, 1);

/// Whether [part] is strictly more than [whole]: 50,174 spent of a
/// 50,000 budget is over, though its rounded percent is 100.
bool isOver(int part, int whole) => part > whole;

/// A rate in hundredths of a percent as a loan's form and its
/// refusals show it: 215 as 2.15, -5 as -0.05.
String rateText(int? rate) {
  if (rate == null) return '';
  final sign = rate < 0 ? '-' : '';
  final whole = rate.abs() ~/ 100;
  final cents = rate.abs() % 100;
  if (cents == 0) return '$sign$whole';
  return cents % 10 == 0
      ? '$sign$whole.${cents ~/ 10}'
      : '$sign$whole.${'$cents'.padLeft(2, '0')}';
}
