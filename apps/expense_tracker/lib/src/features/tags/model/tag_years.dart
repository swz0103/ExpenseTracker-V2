/// The tags of 標籤與商家 by year, [byYear] being each year of a tag's
/// last entry with its tags, latest first (`NameService.tagsByYear`).
///
/// This year's come first, those only on 預定 entries of a later year
/// among them: a trip next January is one being planned now, not one to
/// look for under another year. A book with no tag this year starts with
/// its latest one.
List<(int, List<String>)> tagYears(
  List<(int, List<String>)> byYear, {
  required int thisYear,
}) {
  final now = [
    for (final (year, tags) in byYear)
      if (year >= thisYear) ...tags,
  ];
  return [
    if (now.isNotEmpty) (thisYear, now),
    for (final (year, tags) in byYear)
      if (year < thisYear) (year, tags),
  ];
}
