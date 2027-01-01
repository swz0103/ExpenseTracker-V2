import 'package:design/display/amount.dart' show CountUnit, countOf;
import 'package:design/words/words.dart';

/// The words of the net worth's page (淨資產), opened from its card on
/// 帳戶.
abstract final class NetWorthWords {
  /// On the card, at its top right.
  static const open = Words.trend;

  /// The card as a screen reader says it: what it opens, then [figures],
  /// what it shows in words.
  static String card(String figures) => '淨資產走勢，$figures';

  /// How the card's change since the end of last month is said.
  static String sinceLastMonth(String change) => '比上月底 $change';

  static const total = '所有帳戶合計';

  /// The line as a screen reader says it: over what, from how much to
  /// how much, the highest and the lowest.
  static String line({
    required String range,
    required String from,
    required String to,
    required String high,
    required String low,
  }) => '淨資產走勢，$range，從 $from 到 $to，最高 $high，最低 $low';

  /// What the dashed line over the chart is, whose level the ruler under it
  /// says.
  static const nextLine = '下一個里程碑';

  // The ruler.

  /// A milestone under 10 萬: 5萬.
  static String tenThousands(String units) => '$units萬';
  static const milestones = Words.milestones;
  static const changeGoal = '改目標';

  /// Over how much is left to the next milestone: 離 50萬 還差.
  static String left(String level) => '離 $level 還差';
  static const beforeBook = '記帳前';

  /// Under the next: about when.
  static String aroundMonth(String month) => '約 $month';
  static const upNext = '下一個';

  static String spokenReached(String level, String month) => '$level，$month達成';
  static String spokenBefore(String level) => '$level，開始記帳前就有了';
  static String spokenNext(String level, String? month) =>
      month == null ? '下一個 $level' : '下一個 $level，約 $month';
  static String spokenLater(String level) => '再來 $level';

  /// About how long, and in which month.
  static String inMonths(int months, String month) => '約 $months 個月後 · $month';

  /// What a pace was looked at over: a year, or a younger book's months.
  static String over(int months) => months == 12 ? '近一年' : '近 $months 個月';
  static String pace(int months, String money) => '${over(months)}每月約多 $money';
  static const far = '要 10 年以上';
  static String still(int months) => '${over(months)}沒什麼增加';
  static const young = '記帳滿一個月就能估多久';

  // 改目標.
  static const stepTitle = '多少算一個里程碑？';
  static String every(String money) => '每 $money';
  static String everyNow(String money) => '每 $money · 目前';
  static String nextWould(String level) => '下一個 $level';
  static const otherStep = '自己填';
  static const otherStepHint = '例如 80萬';

  // Why it moved.
  static const why = '這段期間怎麼變的';
  static const saved = '收支結餘';
  static const savedNote = '含股息和手續費';
  static const prices = '股價漲跌';
  static const pricesNote = '已扣費用和稅';

  /// Under 股價漲跌 when [count] stocks have no close from the start of
  /// the range, so what they moved is not known.
  static String pricesUnknown(int count) =>
      '${countOf(count, CountUnit.stocks)}查不到舊股價，沒算';
  static const reconciled = '對帳調整';
  static const reconciledNote = '對帳補上的差額';
  static const exchange = '匯率變動';
  static const exchangeNote = '外幣換算的差別';
  static const instalments = '分期還沒請款';
  static const instalmentsNote = '算進支出，還沒收';
  static const instalmentsBilled = '分期陸續請款';
  static const instalmentsBilledNote = '之前刷的，現在才收';
  static const uncounted = '不計入的帳戶';
  static const uncountedNote = '和這些帳戶互轉';
  static const past = Words.pastInvestments;
  static const pastNote = '補進來的買進成本';

  /// Under the parts: over the range, what they add up to.
  static String sumOver(String range) => '$range合計';

  static const madeOf = '組成';

  /// A part that did not move over the range.
  static const unmoved = '沒有變';

  /// A part's card as a screen reader says it.
  static String part(String name, String figure, String range, String change) =>
      '$name，$figure，$range $change';
}
