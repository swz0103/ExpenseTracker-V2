/// Every word the captures module says or reads for, in one place (rule B9
/// for a module): 通知匣, its settings card, and the words a bank's notice
/// is known by.
library;

import 'package:design/display/amount.dart';
import 'package:design/words/status_words.dart';
import 'package:design/words/words.dart';
import 'package:ledger_entries/model.dart' show homeCode;

/// The words of 通知匣.
abstract final class CaptureWords {
  /// The page's name.
  static const title = '通知匣';

  /// The button that opens the page as a screen reader says it, with how
  /// many wait.
  static String open(int waiting) =>
      waiting == 0 ? title : '$title，${_entries(waiting)}待處理';

  static String _entries(int count) => countOf(count, CountUnit.entries);

  /// Several facts on one line.
  static String line(Iterable<String> facts) => facts.join(' · ');

  /// The same facts as a screen reader says them.
  static String spokenLine(Iterable<String> facts) => facts.join('，');

  // What waits.
  static const none = '都處理完了';
  static const like = '像是記過了';
  static const notVerified = '未驗證';
  static String lastFour(String digits) => '末四碼 $digits';
  static const noCard = '沒寫哪張卡';
  static const unread = '讀不懂的';
  static const invoices = Words.eInvoices;
  static const noShop = '沒寫商家';
  static String mailOver(int count) => '這封信還有 ${_entries(count)}沒列出';

  // A trade in shares.
  static const trades = '股票交易';
  static String traded(String stock, {required bool sell}) =>
      '${sell ? '賣出' : '買進'} $stock';

  /// A trade in words: what a version that knows none shows of it.
  static String tradeText(
    String stock,
    int shares,
    int amount, {
    required bool sell,
  }) =>
      '${traded(stock, sell: sell)} ${countOf(shares, CountUnit.shares)} · '
      '${spokenAmount(amount)}';
  static String sharesOf(String shares) => '$shares ${CountUnit.shares.word}';
  static String fee(String amount) => '${Words.fee} $amount';
  static String tax(String amount) => '交易稅 $amount';
  static String settles(String day) => '交割 $day';
  static const inBook = Words.inBook;
  static const toldTwice = '和另一封信同一筆';
  static const beyond = '帳本裡的股數不夠，先補過往投資';
  static const differs = Words.figuresDiffer;
  static const whichStock = Words.whichStock;
  static const whichSettler = '這些股票從哪個帳戶交割';
  static String spokenSettler(String name) => '交割帳戶，$name';

  // What can be done with it.
  static String tick(String shop) => '選取 $shop';
  static const skip = '略過';
  static const skipAll = '都略過';

  /// Booking [count] of them, making [sum]: none of trades in shares, which
  /// add up to nothing with what was spent.
  static String book(int count, String? sum) =>
      count == 0 ? bookNone : line(['$bookNone ${_entries(count)}', ?sum]);
  static String spokenBook(int count, String? sum) => count == 0
      ? bookNone
      : spokenLine(['$bookNone ${_entries(count)}', ?sum]);
  static const bookNone = Words.book;
  static const pickCard = '選卡片';
  static const pickPayer = '選帳戶';
  static const whichPayer = '這些發票從哪個帳戶付';
  static String spokenPayer(String name) => '付款帳戶，$name';
  static String all(int count) => '看全部 ${_entries(count)}';
  static String whichCard(String digits) => '末四碼 $digits 是哪張卡';
  static const newCard = '新增信用卡';

  // What was done.
  static String didBook(int count) =>
      '${StatusWords.booked} ${_entries(count)}';
  static String didSkip(int count) =>
      '${StatusWords.skipped} ${_entries(count)}';
  static String didCard(String digits, String card) =>
      '以後末四碼 $digits 就記在「$card」';
  static const didPutBack = '已放回通知匣';

  // Those done with.
  static const done = '處理過的';
  static const noneDone = '還沒有處理過的';
  static const putBack = '放回';

  // Reading the phone's notices.
  static const access = '讀刷卡通知';
  static const accessOn = '開著';
  static const accessOff = '沒開';
  static const accessReads = '只留下國泰世華的刷卡通知';
  static const accessRest = '驗證碼、餘額和其他通知都不留';
  static const accessHere = '只存進你的帳本，不傳給任何人';
  static const turnOn = '去開啟';
  static const turnOff = '去關閉';
  static const stuck = '開關按不下去？';
  static const stuckHow = '手機設定 › 應用程式 › ${Words.appName} › 右上角 ⋮ › 允許受限制的設定';

  /// What a person may type to find the setting.
  static const accessTopics = ['自動帶入', '刷卡', '銀行通知', '通知存取權'];

  // Reading the person's mail.
  static const mail = '從 Gmail 帶入';
  static const mailReads = '只讀國泰世華的刷卡信和帳單、財政部的載具信';

  /// The same, once the broker's statements are read too.
  static const mailReadsTrades = '$mailReads、國泰證券的日對帳單';
  static const mailRest = '其他信都不打開，也不寄信、刪信';
  static const mailBusy = '正在讀信';
  static const mailNotAllowed = '要重新允許讀信';
  static const mailNotSetUp = 'Google 專案還沒開啟 Gmail API';
  static const mailRefused = 'Gmail 沒有給信，稍後再試';
  static const connect = '連結 Gmail';
  static const connectAgain = '重新連結';
  static const disconnect = '停止讀信';
  static const unverified = '出現「未經驗證」的畫面？';
  static const unverifiedHow = '按「進階」，再按「前往」開頭的那一行';

  // The card's bill, which only a password opens.
  static const bill = '信用卡帳單';
  static const billShut = '要密碼';
  static const billCard = '$accessOn · 帳單$billShut';
  static const billCardWrong = '帳單$billWrong';
  static const billWrong = '密碼不對';
  static const billOpen = '密碼設好了';
  static const billHint = '身分證字號';
  static const billHere = '密碼只存在這支手機，不進備份';
  static const billNew = '只列出帳本還沒有的';
  static const billRead = '讀帳單';
  static const billForget = '不讀帳單';
  static String billFound(int fresh, int known) => switch ((fresh, known)) {
    (0, _) => '帳單 ${_entries(known)}都記過了',
    (_, 0) => '帳單有 ${_entries(fresh)}新的',
    _ => '帳單有 ${_entries(fresh)}新的，略過記過的 ${_entries(known)}',
  };
  static String billOff(int off) =>
      '帳單總額和讀到的明細差 ${amountIn(off.abs(), homeCode)}';

  // A broker's statements, which only a password opens too.
  static const statements = '證券對帳單';
  static const statementsWhich = '只讀國泰證券的日對帳單';
  static const statementsAsk = '每一筆都等你按才入帳';
  static const statementsHint = '$billHint或統一編號';
  static const statementsRead = '讀對帳單';
  static const statementsForget = '不讀對帳單';
  static const samePassword = '用$bill的密碼';
  static const statementsCard = '$statements$billShut';
  static const statementsCardWrong = '$statements$billWrong';
  static String tradesFound(int? count) => switch (count) {
    null => '沒有新的日對帳單，收到就會讀',
    // Also when none could be read: what it was waits there.
    0 => '沒有讀到$trades，原因在$title',
    final count => '讀到 ${_entries(count)}$trades，在$title等你確認',
  };
  static const tradesUnread = '日對帳單讀不出來，請看原信';
  static String tradesLeft(int count) => '有 ${_entries(count)}看不懂，請看原信';
  static const noTrades = Words.noTrades;

  /// What a person may type to find that setting: what is read behind it,
  /// and the words for that.
  static const mailTopics = [
    '自動帶入',
    '刷卡',
    '信箱',
    '電子郵件',
    '載具',
    Words.eInvoices,
    bill,
    statements,
    trades,
    '券商',
    Words.investment,
  ];

  // Booking what leaves nothing to ask.
  static const selfBooking = '刷卡自動入帳';
  static const selfBookingWhich = '認得的卡、記過的店';
  static String didBookSelf(int count) => '$selfBooking ${_entries(count)}';

  /// What a person may type to find that setting.
  static const selfBookingTopics = ['自動帶入', '自動記帳', '通知匣'];

  // Where a purchase was heard of.
  static const from = '來源';
  static const cathay = '國泰世華通知';
  static const cathayMail = '國泰世華信件';
  static const invoiceMail = '財政部載具信';
  static const cathayBill = '國泰世華帳單';
  static const cathayTrades = '國泰證券日對帳單';
  static const otherSource = '通知';
}

/// The words a bank writes its notices in: read for, never shown.
abstract final class NoticeWords {
  /// What 國泰世華 begins the notice of a card purchase with: the phone
  /// keeps only those (`CardNotices.kt`).
  static const cathayMark = '【刷卡通知】';

  /// 國泰世華: 「【刷卡通知】金額NT$75元 卡號末四碼1234於 2026/12/20
  /// 10:24在SPOTIFY*MEMBER刷卡，點擊查看消費明細」.
  static const cathay =
      '^$cathayMark'
      r'\s*金額\s*NT\$\s*(\d[\d,]*)元\s*卡號末四碼(\S{4})\s*於\s*'
      r'(\d{4})/(\d{1,2})/(\d{1,2})\s+(\d{1,2}):(\d{2})\s*在\s*(.+?)\s*'
      r'刷卡(?:[，,。]|$)';
}

/// The words a bank writes its mails in: read for, never shown.
abstract final class MailWords {
  /// 國泰世華's 消費彙整通知, one a day with the purchases of the day
  /// before, by their cards. A purchase is two rows under their heads:
  ///
  ///     卡號後4碼： 1234
  ///     卡別      行動卡號後4碼  授權日期    授權時間  消費地區
  ///     正卡                    2026/12/20  10:24    TW
  ///     消費金額  商店名稱       消費類別    備註
  ///     NT$160                  餐飲        註一
  static const cathaySubject = '消費彙整通知';
  static const cathayCard = r'^卡號後4碼\s*[：:]\s*([0-9]{4})$';
  static const cathayDay = '授權日期';
  static const cathayMinute = '授權時間';
  static const cathayAmount = '消費金額';
  static const cathayShop = '商店名稱';
  static const cathayKind = '消費類別';

  /// The ministry's 消費發票彙整通知, one a month with the month's e-invoices
  /// in a file sent along (`readInvoiceLines`).
  static const invoiceSubject = '消費發票彙整通知';

  /// How the file begins: what each invoice's line holds.
  static const invoiceHead = '表頭=M|';

  /// 國泰世華's bill of the month ([BillWords]): 「國泰世華銀行信用卡2026年
  /// 12月電子帳單」, its file one only a password opens.
  static const billSubject = '電子帳單';

  /// 國泰綜合證券's statement of a day's trades: 「國泰綜合證券日對帳單」, its
  /// file one only a password opens.
  static const tradesSubject = '日對帳單';
}

/// The words 國泰世華 heads the columns and the sums of a card's bill with:
/// read for, never shown. The heads of a column stand on two lines:
///
///     消費日          交易說明      新臺幣金額                    幣別
///            起息日                            後四碼  後四碼  國家
///     12/05  12/07   早餐店               120  1234            TW    TWD
abstract final class BillWords {
  static const day = '消費日';
  static const posted = '起息日';
  static const what = '交易說明';
  // Exception to glossary: as the bank writes it on its bills.
  static const amount = '新臺幣金額';
  static const card = '後四碼';
  static const country = '國家';
  static const currency = '幣別';

  static const before = '上期帳單總額';
  static const paid = '繳款小計';
  static const total = '本期應繳總額';

  /// The table of what is paid in instalments.
  static const plan = '分期交易摘要';
  static const whole = '分期總金額';
}
