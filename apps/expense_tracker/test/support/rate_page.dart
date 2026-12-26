import 'dart:convert';

/// A page of the day's rates as Frankfurter writes it, by which one unit
/// of each currency of [inTwd] is worth that many NT\$; the euro 35 when
/// not among them, as every page has it. Dated ahead when no [day] is
/// given, so it is taken as of the day it is fetched on.
String ratePage(Map<String, double> inTwd, {String day = '2099-12-31'}) {
  final euro = inTwd['EUR'] ?? 35.0;
  Map<String, Object> row(String code, double rate) => {
    'date': day,
    'base': 'EUR',
    'quote': code,
    'rate': rate,
  };
  return jsonEncode([
    row('TWD', euro),
    for (final MapEntry(key: code, value: worth) in inTwd.entries)
      if (code != 'EUR') row(code, euro / worth),
  ]);
}
