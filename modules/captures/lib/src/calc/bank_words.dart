import 'package:core/money/typed_text.dart' show halfWidth, plainText;

/// The name of a shop as a bank writes it, its Latin letters and figures
/// often full-width, in the plain ones a person would type.
String shopName(String told) => halfWidth(plainText(told)).trim();

/// The minute of [parts] (year, month, day, hour, minute); null when the
/// calendar or the clock has none such: a day past its month's end moves
/// the month, an hour or a minute past its end the hour.
DateTime? minuteOf(List<int> parts) {
  final [year, month, day, hour, minute] = parts;
  final at = DateTime.utc(year, month, day, hour, minute);
  return at.month == month && at.hour == hour ? at : null;
}
