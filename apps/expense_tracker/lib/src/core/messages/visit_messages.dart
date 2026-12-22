import 'package:design/display/date.dart' show formatMd, formatYMd;

import 'tags_messages.dart';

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
    (_, _, final next?) => '${TagsWords.notYet} · 預定 ${day(next)}',
    _ => TagsWords.notYet,
  };
}

/// Under a tag's or a merchant's list cut at [shown] entries: the rest
/// are older, and found by searching 紀錄 for [sought].
String onlyLatestWords(int shown, String sought) =>
    '只列出最近 $shown 筆，較早的請到「紀錄」搜尋「$sought」';
