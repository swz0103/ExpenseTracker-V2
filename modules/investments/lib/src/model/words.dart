/// The words of 投資與股息, a holding's page and its price chart, in one
/// place (rule B9 for a module).
library;

import 'package:design/words/words.dart' show Words;

/// What 投資與股息 and a holding's page say.
abstract final class InvestWords {
  /// The page, and its button on 更多.
  static const title = '投資與股息';

  /// 持股: the tab and its heading.
  static const holdings = '持股';

  /// The shares apart from the ETFs.
  static const shares = '個股';

  /// A group of holdings and how many.
  static String group(String name, String count) => '$name · $count';

  /// What the shares cost, after the heading or for an opening lot.
  static String cost(String amount) => '成本 $amount';

  /// Where the closes stand.
  static const offline = '連上網路後更新收盤價';
  static const updating = '更新收盤價中…';
  static String pullToUpdate(String day) => '$day 收盤 · 下拉更新';

  /// No holdings yet, and the button that books the first.
  static const noHoldings = '還沒有持股';
  static const firstBuy = '記一筆買進';

  /// The dividends tab: this month's and all of them.
  static String paidIn(int month) => '$month 月領到';
  static const paidInAll = '累計';

  /// The hero's figures.
  static const marketValue = '市值';
  static const unrealized = '未實現';
  static const realizedHead = '已實現';
  static const soldShares = '已賣出';
  static const yearly = '年化';
  static const tooLittle = '資料不足';
  static const withDividends = '含股息';

  /// Under 年化 when stocks held from before the book began are left out:
  /// their cost is not known.
  static const withoutStarting = '不含期初持股';

  /// A holding's row: its shares and its gain.
  static String sharesAndGain(String shares, String gain) =>
      '$shares 股 · 損益 $gain';

  /// The dividends expected over the next twelve months.
  static const outlook = '預計配息';
  static const outlookChart = '預計配息長條圖，點一個月份看那個月';
  static const noOutlook = '記下領到的股息後，這裡會推估接下來 12 個月的配息';
  static const guessNote = '依去年同月的配息推估，實際以公司公告為準';

  /// The outlook's total: what is expected within a year from today,
  /// this month's unpaid dividends included (D156).
  static const aboutInAll = '一年內合計約';
  static String monthlyAverage(String amount) => '- - - 每月平均 $amount';
  static String nextMonth(int month) => '$month 月是下一次';

  /// A month under the outlook's bars, as a screen reader says it.
  static String monthSpoken(int month, {required bool nextYear}) =>
      '${nextYear ? '明年 ' : ''}$month 月';
  static String monthAbout(int month, String amount) => '$month 月 · 約 $amount';

  /// The months the outlook spans, the last one's year named when it is
  /// next year.
  static String span(int first, int last, {required bool nextYear}) =>
      '$first 月 – ${nextYear ? '明年 ' : ''}$last 月';

  /// The button that books a dividend of a holding.
  static const addDividend = '記股息';

  /// What was realised, and the dividends after it.
  static String realized(String amount) => '已實現 $amount';
  static String dividendsAfter(String amount) => ' · 股息 $amount';

  /// The next dividend: when, and about how much.
  static String nextIn(int month) => '下次 $month 月';
  static String about(String amount) => '約 $amount';

  /// The months a stock pays in, as a screen reader says them.
  static String payingMonths(List<int> months) => '配息月份 ${months.join('、')} 月';

  /// The kinds of trade.
  static const buy = '買進';
  static const sell = '賣出';
  static const reduction = '減資';
  static const stockDividend = '配股';
  static const opening = '期初持有';

  /// A number of shares.
  static String sharesOf(String shares) => '$shares 股';

  /// 交易紀錄 and how many.
  static const trades = '交易紀錄';
  static String inAll(String count) => '共 $count';

  /// Where a holding's price stands.
  static const noClose = '尚無收盤價，以成本估算';
  static String closeOn(String day) => '$day 收盤';

  /// A price typed by hand, and the day it is for (the third layer).
  static String typedOn(String day) => '手動 · $day';
  static const typePrice = '輸入股價';
  static const typePriceWhy = '收盤價抓不到時，先用你輸入的價格估算；之後抓到收盤價就會自動換掉';
  static const notAPrice = '請輸入大於 0 的價格';
}

/// What a holding's price chart says: its spans, its legend, what a
/// finger on it reads and why there is no line.
abstract final class ChartWords {
  /// The spans offered: a month, three, six, a year, and since the first
  /// buy.
  static const month = Words.range1Month;
  static const quarter = Words.range3Months;
  static const halfYear = Words.range6Months;
  static const year = Words.range1Year;
  static const all = Words.all;

  /// What a screen reader calls the chart.
  static const title = '走勢圖';

  /// What a screen reader says of the line: 走勢圖，1年，2025/10/9 到
  /// 2026/10/9，最後收盤 1,050，+12.3%，最高 1,080 · 最低 890;
  /// without [range] while amounts are hidden.
  static String spoken(
    String span,
    String from,
    String to,
    String close,
    String change,
    String? range,
  ) =>
      '$title，$span，$from 到 $to，$lastClose $close，$change'
      '${range == null ? '' : '，$range'}';

  /// The highest and lowest price shown, [rough] when some are a month's
  /// average.
  static String range(String high, String low, {required bool rough}) {
    final about = rough ? roughly : '';
    return '最高 $about$high · 最低 $about$low';
  }

  /// The line's last dot when the holding's price is another, such as one
  /// typed by hand.
  static const lastClose = '最後收盤';

  /// A buy under the finger: 買 1,000 股.
  static String bought(String shares) => '買 $shares 股';

  /// What the change is counted over: all of it, or the span picked.
  /// Said as the share price's move, not the holding's return, which the
  /// page shows apart (損益).
  static const sinceFirstBuy = '股價漲跌 · 從第一次買到現在';
  static const thisSpan = '股價漲跌 · 這段期間';

  /// A day's close under the finger.
  static String close(String price) => '收盤 $price';

  /// Several buys on one point, a month's average while its days are not
  /// read: 3 筆買進 2,000 股.
  static String boughtMany(int count, String shares) => '$count 筆買進 $shares 股';

  /// What the change is counted from when the span starts on a month's
  /// average rather than a close (review 74 #1): 自 2025/3 月均價.
  static String sinceMonthAverage(String month) => '自 $month 月均價';

  /// Before a change worked out on a month's average: roughly.
  static const roughly = '≈';

  /// A month's weighted average under the finger, drawn at the month's
  /// start until its days are read (D137): 2025/7 月均價 500.
  static String monthAverage(String month, String price) => '$month 月均價 $price';

  /// Before how a buy stands now.
  static const thisLot = '這批 ';

  /// Before how several buys on one point stand now, at their average.
  static const theseLots = '這幾批 ';

  /// Why there is no line yet, or none at all.
  static const reading = '讀取收盤價…';
  static const noCloses = '這段期間沒有收盤價';
  static const offline = '連上證交所、櫃買中心後才有走勢';
  static const unreadable = '無法讀取收盤價，稍後再試';

  /// What the error log calls a failed reading of the closes.
  static const readingStep = '讀取收盤價';

  /// The legend's circles of the buys, and its dashed average.
  static const boughtTap = '買進（點一下看那批）';
  static const average = '均價';
}

/// What a holding's page says at its top, in its figures and in its
/// trades, besides [InvestWords].
abstract final class HoldingWords {
  /// Under the name: 0050 · ETF, 2330 · 個股.
  static String codeAndKind(String code, {required bool etf}) =>
      '$code · ${kind(etf: etf)}';
  static String kind({required bool etf}) => etf ? 'ETF' : InvestWords.shares;

  /// Over the price, and with the day it is from: 現價 · 10/8 收盤.
  static const price = '現價';
  static String priceFrom(String where) => '$price · $where';

  /// A price or the average cost of a share, as a screen reader says it.
  static String priceSpoken(String price) => '$price 元';

  /// What the shares made on the day of the close: 今天 +3,000, 10/8 −500.
  static String moved(String day, String move) => '$day $move';

  /// What the shares held made or lost.
  static const gain = '損益';
  static String yearly(String rate) => '${InvestWords.yearly} $rate';

  /// A trade and its shares, and under it its day and price a share.
  static String trade(String kind, String shares) => '$kind · $shares';
  static String tradedAt(String day, String price) => '$day · 成交價 $price';

  /// Under the shares held from before the book began.
  static const beforeBook = '開始記帳前就有';
}
