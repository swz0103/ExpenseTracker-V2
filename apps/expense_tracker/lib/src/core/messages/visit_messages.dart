import 'package:design/display/date.dart' show formatMd, formatYMd;

/// What a merchant's card says under 去過 N 次 (review 97, R97-3): the
/// latest and the first visit that count today; with none, 還沒去過, and
/// the [next] 預定 day when there is one. A day of a year not [today]'s
/// says its year (review 100, R100-6; review 105, R105-6).
String visitsLine({
  required DateTime today,
  DateTime? latest,
  DateTime? first,
  DateTime? next,
}) {
  String day(DateTime d) => d.year == today.year ? formatMd(d) : formatYMd(d);
  return switch ((latest, first, next)) {
    (final latest?, final first?, _) =>
      '最近 ${day(latest)} · 第一次 ${formatYMd(first)}',
    (_, _, final next?) => '還沒去過 · 預定 ${day(next)}',
    _ => '還沒去過',
  };
}
