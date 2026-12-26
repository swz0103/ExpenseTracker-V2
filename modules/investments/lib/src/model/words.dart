/// The words of 投資, a holding's page and its price chart, in one
/// place (rule B9 for a module).
library;

import 'package:design/display/amount.dart' show CountUnit, countOf;
import 'package:design/words/words.dart' show Words;

/// What 投資 and a holding's page say.
abstract final class InvestWords {
  /// The button on 更多; the page itself is 投資 ([ListWords.title]).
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
  static String closedOn(String day) => '$day 收盤';

  /// No holdings yet, and the button that books the first.
  static const noHoldings = '還沒有持股';
  static const firstBuy = '記一筆買進';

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

  /// The dividends expected over the next twelve months.
  static const noOutlook = '記下領到的股息後，這裡會推估接下來 12 個月的配息';
  static const guessNote = '依去年的配息推估';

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
  static const typePriceWhy = '抓不到收盤價時先用它估算，之後自動換掉';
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
  /// without [range] while amounts are hidden, nor [change] while the
  /// closes are still being read.
  static String spoken(
    String span,
    String from,
    String to,
    String close,
    String? change,
    String? range,
  ) => [
    title,
    span,
    '$from 到 $to',
    '$lastClose $close',
    ?change,
    ?range,
  ].join('，');

  /// The highest and lowest price shown, [rough] when some are a month's
  /// average.
  static String range(String high, String low, {required bool rough}) {
    final about = rough ? roughly : '';
    return '最高 $about$high · 最低 $about$low';
  }

  /// The last close, as a screen reader hears it, and under the line when
  /// the holding's price is another, such as one typed by hand.
  static const lastClose = '最後收盤';
  static const endsAtLastClose = '線到$lastClose';

  /// A buy under the finger: 買進 1,000 股.
  static String bought(String shares) => '${InvestWords.buy} $shares 股';

  /// Under the chart, beside a buy's ring: 買進 2 次.
  static String boughtTimes(int count) =>
      '${InvestWords.buy} ${countOf(count, CountUnit.times)}';

  /// What the change is counted over: all of it, or the span picked.
  /// Said as the share price's move, not the holding's return, which the
  /// page shows apart (損益).
  static const sinceFirstBuy = '買進至今';
  static const thisSpan = '這段期間';

  /// A day's close against the average cost: 比均價 −16.0%.
  static String toAverage(String change) => '比$average $change';

  /// Several buys on one point, a month's average while its days are not
  /// read: 3 筆買進 2,000 股.
  static String boughtMany(int count, String shares) =>
      '${countOf(count, CountUnit.entries)}${InvestWords.buy} $shares 股';

  /// What the change is counted from when the span starts on a month's
  /// average rather than a close (review 74 #1): 自 2025/3 月均價.
  static String sinceMonthAverage(String month) => '自 $month 月均價';

  /// What the change is counted from when the closes begin later than the
  /// span: 自 2026/12/1.
  static String since(String day) => '自 $day';

  /// In place of the change while the closes are being read (A56, G16):
  /// worked out on those read so far, a gain could read as a loss.
  static const stillReading = '讀取中';

  /// Before a change worked out on a month's average: roughly.
  static const roughly = '≈';

  /// A month's weighted average under the finger, drawn at the month's
  /// start until its days are read (D137): 2025/7 月均價.
  static String monthAverage(String month) => '$month 月$average';

  /// Why there is no line yet, or none at all.
  static const reading = '讀取收盤價…';
  static const noCloses = '這段期間沒有收盤價';
  static const offline = '連上證交所、櫃買中心後才有走勢';
  static const unreadable = '無法讀取收盤價，稍後再試';

  /// What the error log calls a failed reading of the closes.
  static const readingStep = '讀取收盤價';

  /// The dashed line of the average cost, with what it is: 均價 937.9.
  static const average = '均價';
  static String averageOf(String price) => '$average $price';
}

/// What a holding's page says at its top, in its figures and in its
/// trades, besides [InvestWords].
abstract final class HoldingWords {
  /// Under the name: 0050 · ETF, 2330 · 個股.
  static String codeAndKind(String code, {required bool etf}) =>
      '$code · ${kind(etf: etf)}';
  static String kind({required bool etf}) =>
      etf ? ListWords.etf : InvestWords.shares;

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

/// What 投資, the list of holdings and the dividends expected of them,
/// says besides [InvestWords].
abstract final class ListWords {
  /// The page.
  static const title = Words.investment;

  /// The ring's smaller holdings together, a tap showing them all, and
  /// the whole key as a screen reader says it.
  static String others(String count) => '其他 $count';
  static String share(String name, String percent) => '$name $percent';
  static String shares(Iterable<String> each) => '佔比：${each.join('、')}';
  static const seeHoldings = '看全部持股';

  /// The ETFs, apart from the 個股.
  static const etf = 'ETF';

  /// Beside the cost: what fetches the closes now.
  static const update = '更新收盤價';

  /// Under a held stock's close, after today's move of a share.
  static String sharesHeld(String shares) => '· $shares 股';

  /// Under what a stock sold out made: what is in the figure.
  static const allMade = '已實現＋股息';

  /// A holding's card in one breath: 台積電，2330，股價 1,050，漲 8.00，
  /// 100 股.
  static String spokenPrice(String price) => '股價 $price';
  static const flat = '沒有漲跌';

  /// Today's move while amounts are hidden: how far, not which way.
  static String moved(String size) => '漲跌 $size';
  static String spokenShares(String shares) => '$shares 股';

  /// Calling a holding by another name.
  static const rename = '改簡稱';
  static const renameWhich = '改哪一檔的簡稱？';
  static String renameWhy(String original, int most) =>
      '最多 $most 個字，輸入「$original」就改回原本的';

  /// 股息: what a year is expected to bring, and what has come.
  static const yearAhead = '一年預估配息';
  static const eachMonth = '每月約';
  static const thisYear = '今年已領';
  static const everPaid = '累計已領';
  static String thisMonth(String amount) => '本月 $amount';

  /// The bars, a holding each, and the months to come.
  static const byHolding = '各檔一年約';
  static const comingUp = '接下來的配息';
  static const soonest = '下一次';
  static const nextYear = '明年';
  static String month(int month) => '$month 月';
  static String monthTotal(String count) => '共 $count';
  static String allMonths(int count) =>
      '看全部 ${countOf(count, CountUnit.months)}';

  /// The companies ETFs are named after, which a short name leaves out;
  /// no issuer's name is the start of another's.
  static const issuers = [
    '元大',
    '國泰',
    '富邦',
    '群益',
    '復華',
    '中信',
    '永豐',
    '兆豐',
    '統一',
    '台新',
    '凱基',
    '新光',
    '第一金',
    '大華',
    '野村',
    '街口',
    '華南永昌',
    '聯邦',
    '玉山',
    '合庫',
  ];

  /// 台灣 as funds write it.
  static const taiwan = ['台灣', '臺灣'];
}
