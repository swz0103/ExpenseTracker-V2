/// The words of 投資, a holding's page and its price chart, in one
/// place (rule B9 for a module).
library;

import 'package:design/display/amount.dart' show CountUnit, countOf;
import 'package:design/words/words.dart' show Words;

import 'past_trades.dart' show UnreadableWhy;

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
  static const yearly = '年化';
  static const tooLittle = '資料不足';

  /// Under 年化 when the shares were bought too short a time ago for a
  /// yearly rate to mean anything.
  static const tooShort = '期間太短';
  static const withDividends = '含股息';

  /// Under 年化 when stocks held from before the book began are left out:
  /// their cost is not known.
  static const withoutStarting = '不含期初持股';

  /// Under 年化 when stocks with a buy on a day not remembered are.
  static const withoutUndated = '不含日期不明';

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

  /// The same of an ETF quoted in a foreign currency, and what its price
  /// typed by hand is.
  static const foreignClose = '以外幣交易，不抓股價，以成本估算';
  static const foreignPriceWhy = '輸入換算成新台幣的價格，之後不會自動更新';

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

  /// A split the prices tell of and the book does not, asked about, and
  /// what writes it: 2025/8/25 起 1 股變 4 股？帳上的股數還沒跟著變.
  static String unsaidSplit(String day, String into) =>
      '$day 起 1 股變 $into 股？帳上的股數還沒跟著變';
  static const saySplit = '補上${PastWords.split}';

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
  /// average rather than a close: 自 2025/3 月均價.
  static String sinceMonthAverage(String month) => '自 $month 月均價';

  /// What the change is counted from when the closes begin later than the
  /// span: 自 2026/12/1.
  static String since(String day) => '自 $day';

  /// In place of the change while the closes are being read:
  /// worked out on those read so far, a gain could read as a loss.
  static const stillReading = '讀取中';

  /// Before a change worked out on a month's average: roughly.
  static const roughly = '≈';

  /// A month's weighted average under the finger, drawn at the month's
  /// start until its days are read: 2025/7 月均價.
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

  /// Read for the dash of a day the exchanges tell no move of, as when a
  /// stock goes without its dividend.
  static const notCounted = '當日不計漲跌';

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

/// What 過往投資 says: its page, a trade's sheet, and the statements read
/// into it.
abstract final class PastWords {
  /// The page, and what opens it from 投資.
  static const title = Words.pastInvestments;

  /// Over what the past shares are worth today, and under it.
  static const intoWorth = '加進總資產';
  static const apart = '不動帳戶餘額，也不算收支';

  /// Nothing written yet.
  static const none = '以前買的股票加在這裡\n只算進總資產，不動帳戶與收支';
  static const add = '加一筆';
  static const import = '匯入對帳單（PDF、CSV）';
  static const reading = '讀取中…';

  /// A stock's card: the shares of its one trade, or how many it has.
  static String sharesOf(String kind, String shares) => '$kind$shares 股';
  static String trades(String count, String shares) => '$count · 剩 $shares 股';
  static const undated = '不記得日期';

  /// A past trade among a holding's: 過往 2023/5/10.
  static String onPast(String day) => '過往 $day';

  /// What a split known made of the shares, by the day it was in effect.
  static const split = '分割';
  static String splitBy(String day, String shares, {required bool more}) =>
      '$day $split，${more ? '多' : '少'} $shares 股';

  /// The sheet of a trade.
  static const addTitle = '加一筆過往投資';
  static const editTitle = '改過往投資';
  static const stock = '股票';
  static const pickStock = '選股票';
  static const shares = '股數';

  /// The shares of a buy whose day is not remembered: no split can be
  /// worked out of them, so they are today's.
  static const sharesNow = '現在的股數';
  static const price = ChartWords.average;
  static const day = Words.date;
  static const pickDay = Words.pickDate;
  static const forgotten = '不記得';
  static String charges(String fee, String tax) =>
      tax == '0' ? '另有手續費 $fee' : '另有手續費 $fee、交易稅 $tax';
  static const needsStock = '先選股票';
  static const needsShares = '還沒填股數';
  static const needsPrice = '還沒填均價';
  static const needsDay = '還沒選日期';

  /// Told once done, with 復原.
  static const added = '加進過往投資了';
  static const changed = '改好了';
  static const removed = '刪掉了';
  static String addedMany(String count) => '加了 $count過往投資';

  /// Choosing a stock.
  static const findStock = '代號或名稱';
  static String useCode(String code) => '用代號 $code';
  static const notFound = '找不到，輸入代號也可以';

  /// The statements.
  static const importTitle = '匯入對帳單';
  static String found(String files) => '$files檔案，讀到';
  static const allAgree = '都跟淨收付對得起來';
  static String disagree(String count) => '$count金額對不起來，先沒勾';
  static const disagrees = Words.figuresDiffer;
  static String unread(String count) => '另有 $count看不懂，沒有列出';
  static String traded(String day, String kind, String shares, String price) =>
      '$day $kind $shares 股 · $price';

  /// What the sum beside a trade holds besides its shares: 含手續費 14, or
  /// 已扣手續費 163、交易稅 345 of a sale. [fee] and [tax] are null for none.
  static String charged({
    required bool sell,
    required String? fee,
    required String? tax,
  }) =>
      '${sell ? '已扣' : '含'}'
      '${[if (fee != null) '${Words.fee} $fee', if (tax != null) '交易稅 $tax'].join('、')}';
  static const unknownStock = Words.whichStock;
  static const known = Words.inBook;
  static const nothingNew = Words.noTrades;
  static String addTicked(String count) => '加入 $count';

  /// A statement that is locked.
  static const locked = '對帳單有密碼';
  static String lockedFiles(int count) =>
      count == 1 ? '多半是身分證字號，英文要大寫' : '$count 個檔案用同一組密碼打開，多半是身分證字號，英文要大寫';
  static const passwordOnce = '只用這一次，不會存下來';
  static const passwordHint = Words.password;
  static const wrongPassword = '密碼不對，再試一次';
  static const open = '打開';

  /// A file that is no statement, or could not be read at all.
  static String unreadable(String name, UnreadableWhy why) {
    final file = name.isEmpty ? '這個檔案' : '「$name」';
    return switch (why) {
      UnreadableWhy.file => '看不懂$file',
      UnreadableWhy.noWords => '$file裡沒有讀得到的文字，可能是掃描的',
      UnreadableWhy.noTrades => '$file裡找不到看得懂的交易表格',
    };
  }

  static const notOpened = '檔案打不開，換一個試試';

  /// What the error log calls a failed reading.
  static const readingStep = '讀取對帳單';
  static const namesStep = '讀取股票名稱';
}

/// The words brokers write on their statements (對帳單): read for, never
/// shown.
abstract final class StatementWords {
  // Exception to shared words: a statement's own words, as brokers write them.
  static const day = [...tradeDay, '日期', ...settledDay];

  /// The day of a trade and no other: what may head, over a table that
  /// does not say it, the day of every trade in it.
  static const tradeDay = ['交易日期', '成交日期', '交易日', '成交日'];

  /// The day it is paid on, which stands for that of the trade only where
  /// a statement says no other.
  static const settledDay = ['交割日期'];
  static const kind = [
    'CD', '買賣別', '買賣', '交易別', '交易類別', '交易種類', '類別', //
    '種類', '買/賣', '委託類別',
  ];
  static const code = [
    '股票代號', '股票代碼', '證券代號', '證券代碼', '商品代號', '商品代碼', //
    '股號', '代號', '代碼',
  ];
  static const name = [
    '股票名稱', '證券名稱', '商品名稱', '股名', '名稱', '股票', '商品', //
    '證券', '股票名稱/代號', '股票代號/名稱', '代號/名稱', '名稱/代號',
  ];
  static const shares = ['股數', '成交股數', '數量', '成交數量', '交易股數'];
  static const price = ['單價', '成交單價', '成交價', '成交價格', '價格', '均價', '成交均價'];
  // Exception to shared words: as above.
  static const fee = ['手續費'];
  static const tax = ['交易稅', '證交稅', '證券交易稅', '稅款', '稅金'];
  static const amount = ['價金', '成交金額', '成交價金', '交易金額'];
  static const paid = [
    '淨收付金額', '淨收付', '應收付金額', '應收付款', '應收付', '收付金額', //
    '客戶淨收付', '淨收付款', '應收(付)金額', '應收/付金額', '交割金額', //
    '客戶應收付額',
  ];

  /// In the kind of a trade: a buy (集買), a sale (集賣), one bought and sold
  /// on one day (現沖), shares borrowed (券賣), and money lent (資買).
  static const buys = '買';
  static const sells = '賣';
  static const sameDay = '沖';
  static const borrowed = '券';
  static const lent = '資';

  /// What stands where a trade's kind would is a sum's name: 買進總計：.
  static const sum = '計|[:：]\$';

  /// A day with its marks: 114/03/10, 2025-03-10, 114年3月10日.
  static const dayMarked = r'^(\d{2,4})[/.\-年](\d{1,2})[/.\-月](\d{1,2})日?$';
}
