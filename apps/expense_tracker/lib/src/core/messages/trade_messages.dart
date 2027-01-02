import 'package:core/money/amount_parser.dart' show parseDecimal;
import 'package:design/setting_topic.dart';

import 'package:ledger_trade_costs/calc/broker_discount.dart' show discountUnit;
import 'package:ledger_trade_costs/calc/charges.dart'
    show defaultMinimumFee, defaultOddLotMinimumFee;

import 'package:design/words/words.dart';

/// The words of the setting 券商手續費折扣: the broker's discount a trade's
/// fee is suggested at.
abstract final class BrokerDiscountText {
  static const title = '券商手續費折扣';

  /// The page's head over the discounts, and what an account's own does.
  static const short = '折扣';
  static const ofAccount = '帳戶自己有設就用它的';

  /// The field of an account's own discount, and what it says empty: the
  /// two ways of writing one, as the same discount.
  static const accountHint = '例如 6 折或 0.6，空白照券商設定';

  /// A discount typed on keys with no [discountUnit]: a number past 1 is
  /// one in it, as no share of the fee is, so 6 is 6 折 and 0.6 stays.
  static String fromKeys(String typed) =>
      (parseDecimal(typed) ?? 0) > 1 ? '$typed $discountUnit' : typed;

  /// On an account form where the field is not shown yet: a
  /// cash or bank account is seldom where stocks are paid from.
  static const showOnAccount = '這是證券交割戶？設定手續費折扣';

  /// A discount typed that is a number, but none a fee is charged at.
  static const outOfRange = '折扣要大於 0、最多 1（不打折），例如 6 折或 0.6';

  /// A discount typed that is not read as one, such as 0.6 折, which
  /// mixes the two ways of writing it.
  static const unreadable = '看不懂這個折扣，請寫成 6 折或 0.6';

  /// Other words it is found by in the settings' search.
  static const searchWords = [Words.fee, short, '券商', '股票'];

  /// The discounts offered, in basis points of the full fee, as rows of
  /// choices: none, 6折, 5折; 3.8折, 2.8折, 2折.
  static const rows = [
    [10000, 6000, 5000],
    [3800, 2800, 2000],
  ];
}

/// A discount in basis points of the full fee as a broker writes it:
/// 6000 as 「6 折」, 2800 as 「2.8 折」, 10000 as 「不打折」.
String discountName(int basisPoints) {
  if (basisPoints >= 10000) return '不打折';
  final whole = basisPoints ~/ 1000;
  // The rest in thousandths of a 折, written without trailing zeros.
  var rest = basisPoints % 1000;
  final digits = StringBuffer();
  for (var unit = 100; rest > 0; unit ~/= 10) {
    digits.write(rest ~/ unit);
    rest %= unit;
  }
  return digits.isEmpty ? '$whole 折' : '$whole.$digits 折';
}

/// A discount in basis points of the full fee as it is typed: 6000 as
/// 0.6, 2850 as 0.285, 10000 as 1; empty for none.
String discountTyped(int? basisPoints) {
  if (basisPoints == null) return '';
  if (basisPoints >= 10000) return '1';
  final digits = basisPoints
      .toString()
      .padLeft(4, '0')
      .replaceFirst(RegExp(r'0+$'), '');
  return '0.$digits';
}

/// The broker's least fees as a setting.
abstract final class BrokerMinimumText {
  static const title = '券商最低手續費';

  /// The page's head over them.
  static const short = '最低手續費';

  /// The two rows' labels: a board lot, an odd lot.
  static const boardLot = '整股';
  static const oddLot = '零股';

  /// The trade an example is of, over its fee: 整股 100,000 元.
  static String trade(String lot, String amount) => '$lot $amount 元';

  /// A fee: a minimum as a choice, and what an example is charged.
  static String fee(int ntd) => '$ntd 元';

  /// Other words it is found by in the settings' search.
  static const searchWords = [Words.fee, '最低', '低消', '券商', '零股', '股票'];

  /// The minimums offered, in NT$: the usual first.
  static const boardLots = [defaultMinimumFee, 10, 1, 0];
  static const oddLots = [defaultOddLotMinimumFee, 0];
}

/// What a trade's form says beside its figures.
abstract final class TradeWords {
  /// Under 股數: the shares held that day.
  static String held(String shares) => '持有 $shares';

  /// Under 成交價: the close of about that day, and the note when the
  /// price typed is far from it.
  static String close(String price) => '收盤 $price';
  static String farFromClose(String close) => '成交價和收盤 $close 差很多，再看一下';

  /// A new stock whose price is not fetched: none is found under its code,
  /// or it is an ETF quoted in a foreign currency.
  static String noPrice(String code) => '找不到「$code」的股價，市值以成本估算';
  static String foreignPrice(String code) => '「$code」以外幣交易，不抓股價，市值以成本估算';

  /// How a sale of shares bought that day is taxed, and its two ways.
  static const soldAs = '賣出方式';
  static const dayTrade = '當沖';
  static const soldAsChoices = ['一般', dayTrade];

  /// How a sale's cost is worked out, and its two ways.
  static const costBy = '成本算法';
  static const costByChoices = ['先進先出', '平均成本'];

  /// What a company says of a split, a 配股 and a 減資, to work the shares
  /// out from.
  static const splitRate = '1 股變幾股';
  static const stockRate = '每千股配幾股';
  static const reductionRate = '每千股換回幾股';
  static const workOut = '計算';
  static String countedOn(String shares) => '照持有的 $shares 股算，不足一股不算';

  /// Under a dividend's 二代健保: worked out from the amount, or only on
  /// the notice of the payment, as an ETF's is.
  static const premiumWorkedOut = '單筆股息 2 萬以上才扣二代健保，會自動算';
  static const premiumOnNotice = '二代健保不自動算，照收益分配通知書填';
}

/// The square after a trade's row of holdings, which opens them all.
const allHoldingsWords = '全部標的';

/// What 外觀與操作 says: its cards' names, and what the panels they open
/// say under their titles.
abstract final class AppearanceWords {
  static const look = '外觀';
  static const highContrast = '高對比';
  static const highContrastDetail = '灰字更深、線更清楚';
  static const vibration = '震動';
  static const vibrationDetail = '標準比輕重一級';
  static const homeWidget = '桌面小工具';
  static const homeWidgetDetail = '桌面上誰都看得到，鎖著也一樣';
  static const blocks = '首頁區塊';
  static const blocksDetail = '排序、隱藏';

  /// The made-up figures 本月概況's choices are drawn with: what is left
  /// of October's budget, or the share of it used.
  static const sampleLeft = '10 月預算剩';
  static const sampleBudget = '10 月預算';
  static const sampleUsed = '已用 62%';
}

/// What search finds in AppearanceSection: each setting's name and the other
/// words a person may type for it, marking the card that section builds.
abstract final class AppearanceTopics {
  static const look = SettingTopic(
    AppearanceWords.look,
    words: ['深色', '淺色', '主題', '高對比'],
  );

  static const vibration = SettingTopic(
    AppearanceWords.vibration,
    words: ['觸感'],
  );

  static const homeWidget = SettingTopic(
    AppearanceWords.homeWidget,
    words: ['小工具', '桌面'],
  );

  static const blocks = SettingTopic(
    AppearanceWords.blocks,
    words: ['排序', '隱藏'],
  );
}

/// What search finds in BrokerSection.
abstract final class BrokerTopics {
  static const discount = SettingTopic(
    BrokerDiscountText.title,
    words: BrokerDiscountText.searchWords,
  );

  static const minimumFee = SettingTopic(
    BrokerMinimumText.title,
    words: BrokerMinimumText.searchWords,
  );
}
