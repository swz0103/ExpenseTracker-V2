import 'package:design/display/amount.dart' show percentSize;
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

/// 當日漲 1.2%, 當日跌 0.8%: the day's [change] as a share of the value
/// [before] it, its direction in words beside the arrow of the figure
/// over it (D165, UX-09). The word says the direction, so the share has
/// no sign: a fall once read 當日跌 +0.8% (R136-1). With amounts
/// [hidden], the share alone, 當日 0.8%: the dots over it hide which way
/// the book moved, so the line does not say it either (R136-4).
String marketDayMove(int change, int before, {bool hidden = false}) {
  final share = percentSize(change, before);
  return switch (change) {
    _ when hidden => '當日 $share',
    > 0 => '當日${Words.rise} $share',
    < 0 => '當日${Words.fall} $share',
    _ => '當日 $share',
  };
}

/// ▲ 0.3%, ▼ 0.8%: the day's [change] as a share of the value [before]
/// it, short, under 首頁's 投資今日, the arrow saying the direction as
/// the figure over it does; the share alone with amounts [hidden] or no
/// move (R136-4).
String marketShare(int change, int before, {bool hidden = false}) {
  final share = percentSize(change, before);
  return switch (change) {
    _ when hidden => share,
    > 0 => '▲ $share',
    < 0 => '▼ $share',
    _ => share,
  };
}
