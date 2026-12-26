/// The minute of [parts] (year, month, day, hour, minute); null when the
/// calendar or the clock has none such: a day past its month's end moves
/// the month, an hour or a minute past its end the hour.
DateTime? minuteOf(List<int> parts) {
  final [year, month, day, hour, minute] = parts;
  final at = DateTime.utc(year, month, day, hour, minute);
  return at.month == month && at.hour == hour ? at : null;
}
