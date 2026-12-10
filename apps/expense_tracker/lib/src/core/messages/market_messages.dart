import 'package:design/words/words.dart';

/// What a refresh of closes and rates says when it did not take all of
/// them: the stocks [missed], with no close found, and the stocks and
/// currencies [doubted], fetched too far from the figure kept (D95),
/// which stays; and when the exchanges could not be reached ([offline]),
/// that the closes kept stand. Null when nothing is to be said.
String? marketProblem({
  required List<String> missed,
  required List<String> doubted,
  bool offline = false,
}) {
  final said = [
    if (offline) '連不上交易所，先沿用前次的收盤價',
    if (missed.isNotEmpty) '${missed.join('、')} 抓不到收盤價',
    if (doubted.isNotEmpty) '${doubted.join('、')} 的行情與前次相差太大，先沿用前次的數字',
  ];
  return said.isEmpty ? null : said.join('；');
}

/// 當日漲 1.2%, 當日跌 0.8%: the day's move as a [share], its direction
/// in words beside the arrow of the figure over it (D165, UX-09).
String marketDayMove(int change, String share) => switch (change) {
  > 0 => '當日${Words.rise} $share',
  < 0 => '當日${Words.fall} $share',
  _ => '當日 $share',
};
