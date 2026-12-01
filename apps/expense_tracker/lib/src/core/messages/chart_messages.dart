/// What a holding's price chart says: its spans, its legend, what a
/// finger on it reads and why there is no line.
abstract final class ChartWords {
  /// The spans offered, shortest first.
  static const ranges = ['1月', '3月', '1年', '全部'];

  /// What a screen reader calls the chart.
  static const title = '走勢圖';

  /// A buy under the finger: 買 1,000 股.
  static String bought(String shares) => '買 $shares 股';

  /// What the change is counted over: all of it, or the span picked.
  static const sinceFirstBuy = '從第一次買到現在';
  static const thisSpan = '這段期間';

  /// A day's close under the finger.
  static String close(String price) => '收盤 $price';

  /// A month's weighted average under the finger, drawn at the month's
  /// start until its days are read (D137): 2025/7 月均價 500.
  static String monthAverage(String month, String price) => '$month 月均價 $price';

  /// Before how a buy stands now.
  static const thisLot = '這批 ';

  /// Why there is no line yet, or none at all.
  static const reading = '讀取收盤價…';
  static const noCloses = '這段期間沒有收盤價';
  static const offline = '連上證交所、櫃買中心後才有走勢';

  /// The legend's dots of the buys, and its dashed average.
  static const bought0 = '我買的時候';
  static const boughtTap = '我買的時候（點一下看那批）';
  static const average = '均價';

  /// The right end of the time axis.
  static const now = '現在';
}
