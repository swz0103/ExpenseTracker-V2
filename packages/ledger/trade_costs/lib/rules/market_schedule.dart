import 'dart:convert';

import 'package:core/foundation_values.dart';

/// The fewest and the most weekdays off a year's schedule may list: it had
/// 17 to 21 in 2025 to 2027. Any other count is not a whole schedule.
const _fewestDaysOff = 8;
const _mostDaysOff = 40;

/// The days off of [year] in [body], the exchange's 市場開休市日期 of that
/// year as JSON (docs in `taiwan_market_days.dart`); null while the
/// exchange has not announced the year, or when [body] is not a whole
/// schedule of it: half a year taken for a whole one would call its days
/// off business days without saying so.
///
/// Every day listed is closed, but for those its name says otherwise of:
/// the first and last trading day (「…交易日」) and the days before the
/// Lunar New Year that only settle (「市場無交易，僅辦理結算交割作業」).
/// Weekend days are left out, being closed already.
HolidayCalendar? readMarketSchedule(String body, int year) {
  final Object? json;
  try {
    json = jsonDecode(body);
  } on FormatException {
    return null;
  }
  if (json is! Map || json['data'] is! List) return null;
  final holidays = <BusinessDate, String>{};
  for (final row in json['data'] as List) {
    if (row case [final String date, final String name, ...]) {
      final BusinessDate day;
      try {
        day = BusinessDate.parse(date);
      } on FormatException {
        return null;
      }
      if (day.year != year) return null;
      if (day.isWeekend || _open.hasMatch(name)) continue;
      holidays[day] = name.trim();
    } else {
      return null;
    }
  }
  if (holidays.length < _fewestDaysOff || holidays.length > _mostDaysOff) {
    return null;
  }
  return HolidayCalendar(years: {year}, holidays: holidays, workdays: const {});
}

/// What the name of a listed day says when the market settles on it.
final _open = RegExp('交易日|僅辦理結算交割');
