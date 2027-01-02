import 'package:core/foundation_values.dart';

/// The market's day at [instant]: Taipei's date, wherever the phone is.
/// The one "today" a close is weighed by: one dated after it is ahead,
/// and a close is fetched on it.
BusinessDate marketDate(DateTime instant) {
  final local = instant.toUtc().add(taipeiOffset);
  return BusinessDate(local.year, local.month, local.day);
}

/// Taipei's clock ahead of UTC, all year (no summer time).
const taipeiOffset = Duration(hours: 8);

/// The exchanges' close as a kept day list is weighed by, on Taipei's
/// clock: one fetched before it on a day may lack that day's closes.
const marketClose = (hour: 14, minute: 30);

/// The instant of [marketClose] on the market's [day] ([marketDate]).
DateTime marketCloseOn(BusinessDate day) => day.asUtcMidnight
    .add(Duration(hours: marketClose.hour, minutes: marketClose.minute))
    .subtract(taipeiOffset);

/// The last day whose session is over at [now], by the days off of
/// [calendar]: the day every latest close is to be of, and what one is
/// late by. A session called off on the day itself, as for a typhoon, is
/// in no table, and a year [calendar] does not know has its weekends
/// only: no source has a close of such a day.
BusinessDate lastSession(DateTime now, HolidayCalendar calendar) {
  final today = marketDate(now);
  final over = now.isBefore(marketCloseOn(today)) ? today.addDays(-1) : today;
  return calendar.onOrBefore(over).value;
}

/// The day of an exchange's day list by its first row ([start], the text
/// it begins with): each list is of one day. Null when it has none.
BusinessDate? dayOfList(String start) {
  final written = RegExp(r'"Date"\s*:\s*"([0-9]{7})"').firstMatch(start)?[1];
  if (written == null) return null;
  try {
    return rocDate(written);
  } on FormatException {
    // No list of an exchange: whoever asks fetches it anew.
    return null;
  }
}

/// How much of a day list's start [dayOfList] needs: its first row, well
/// within this many bytes.
const listStartBytes = 4096;

/// A date as the day lists write it, `1151001`. Throws a [FormatException]
/// for anything else.
BusinessDate rocDate(Object? value) {
  if (value is! String || !RegExp(r'^[0-9]{7}$').hasMatch(value)) {
    throw const FormatException('Invalid ROC date');
  }
  return BusinessDate(
    int.parse(value.substring(0, 3)) + rocYearOffset,
    int.parse(value.substring(3, 5)),
    int.parse(value.substring(5, 7)),
  );
}

/// [day] as [rocDate] reads it.
String rocText(BusinessDate day) =>
    '${(day.year - rocYearOffset) * 10000 + day.month * 100 + day.day}';
