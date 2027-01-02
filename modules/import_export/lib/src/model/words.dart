import 'package:core/fx/dated_figures.dart' show FoundOn;
import 'package:design/display/amount.dart'
    show CountUnit, countOf, currencyName, groupDigits;
import 'package:design/display/date.dart' show formatMd, formatYMd;
import 'package:design/words/done_messages.dart';
import 'package:design/words/words.dart';
import 'package:domain/data_exchange.dart'
    show
        DayProblem,
        ExchangeColumn,
        InvoiceRefusal,
        earliestImportYear,
        homeAmountColumn;
import 'package:ledger_entries/model.dart'
    show AccountKind, Entry, homeCode, maxDaysAhead;
import 'package:design/setting_topic.dart';

import '../calc/import.dart' show LineExample, joinAddedAnswer;
import '../calc/import_lines.dart' show SpendingSigns, UntypedReading;

// The import and export module's words (B9): what 掃發票 says, the words
// a file's account names and merchants are told by, and an invoice
// note's.

/// What 掃發票 says of the invoice read: a code that is not the left one,
/// one already kept, the items still on the right code, and an invoice
/// filled from its left code alone when the right one could not be read.
abstract final class InvoiceMessages {
  /// A code read that is not a paper e-invoice's left one.
  static const notLeft = '這不是電子發票左邊的 QR Code，請掃左邊那個';

  /// The left code says more items are on the right one.
  static const scanRight = '還有品項在右邊的 QR Code，請再掃一次';

  /// The right code was not read: the items it carries are not known.
  static const itemsUnread = '品項未讀到';

  /// In the note of an invoice made out to a business, which wins nothing
  /// in the lottery.
  static const toBusiness = '買方有統編';

  /// Before the seller's tax id in the note.
  static const seller = '統編';

  /// Said when the form was filled from the left code alone.
  static const filledWithoutItems =
      '$itemsUnread：已用左邊的 QR Code 填入金額、日期、賣方統編與發票號碼，可以再修改';

  /// An invoice already in the book.
  static String recorded(String number) => '發票 $number 已經記過了';
}

/// Words that tell a merchant's category when the book has not seen it,
/// by the mark (`Category.icon`) of the starter category they hint at
/// (`starterCategories`), so a category renamed keeps its hints.
/// The first that fits is taken: 外送 before 交通, as one
/// company does both, and 訂閱 before all, as a bank names it by its app.
const merchantHints = [
  ('subscription', ['YouTube', 'Netflix', 'Spotify', 'Disney', 'iCloud']),
  ('subscription', ['APPLE.COM/BILL', 'Google One', 'ChatGPT', 'OpenAI']),
  ('food', ['Uber Eats', 'Uber *Eats', 'foodpanda']),
  ('travel', ['加油', '中油', '台塑', '停車', '捷運', '高鐵', '台鐵', '客運', 'Uber']),
  ('food', ['7-ELEVEN', '統一超商', '全家', '萊爾富', '咖啡', '餐', '麵', '飯', '食品']),
  ('home', ['全聯', '家樂福', '大潤發', '屈臣氏', '康是美', '寶雅', 'IKEA']),
  ('home', ['超市', '量販']),
  ('bag', ['MOMO', 'PChome', '蝦皮', '誠品', '影城', '百貨']),
];

/// Between an invoice note's first item and how many there were:
/// 「拿鐵 等 2 項」.
const invoiceAndMore = '等';

/// The words an account named in an imported file is told by, in the
/// order they are tried, and the kind each says: a debit
/// card is the bank's, 信用卡 is a card whatever brand is before it; a
/// name ending in [importCardEnding] is a card; anything else a bank.
const importAccountKindWords = <(List<String>, AccountKind)>[
  (['現金', '零錢'], AccountKind.cash),
  (['金融卡', '簽帳卡'], AccountKind.bank),
  (['信用卡'], AccountKind.card),
  // Exception to shared words: the words a name is told by, as written.
  (['悠遊', '一卡通', 'Pay', 'pay', '錢包', '支付'], AccountKind.wallet),
  (['貸款', '房貸', '車貸', '信貸'], AccountKind.loan),
  // Exception to shared words: the words a name is told by, as written.
  (['代墊', '應收', '借出'], AccountKind.receivable),
];

/// What a card's name ends in, tried after [importAccountKindWords]'s
/// wallets and before its loans: 國泰世華卡.
const importCardEnding = '卡';

// What an import says: of the file and its lines, of the preview, and
// of 匯入與匯出's cards (moved from the app's import_messages.dart).

/// How an import tells a line already in the book, as the import form
/// explains it.
const duplicateRules =
    'CSV：編號已在帳本裡；或同一天、同類型、同金額、同帳戶、同備註（轉帳再看轉入帳戶，'
    '股票再看代號與股數）都相同，就當作已經記過。'
    '電子發票：備註裡已有同一個發票號碼；或同一天、同商家、同金額、'
    '標了「${Words.invoice}」標籤的紀錄。檔案裡重複的發票也只算一次。';

/// Why a whole file is left out: a quote on [line] cannot be read.
String unreadableFileWords(int line) => '第 $line 行的引號看不懂，整個檔案沒有匯入';

/// Why a day of an imported file is not taken.
String dayProblemWords(DayProblem problem) => switch (problem) {
  DayProblem.unreadable => '日期看不懂',
  DayProblem.shortYear => '年份只有兩位數，請寫成西元四位數（例如 2026）或民國三位數（例如 115）',
  DayProblem.tooEarly => '日期早於 $earliestImportYear 年',
  DayProblem.tooLate => '日期最多只能排到 $maxDaysAhead 天後',
};

/// Why a line of an imported file dated after [latest], the last day an
/// entry may be dated on, is not taken; [transfer] when it is a
/// transfer with its 編號, as the app writes the settlement before an
/// account is archived, which may be dated beyond it but is not
/// brought back this way.
String importTooLateWords(DateTime latest, {required bool transfer}) =>
    '日期晚於 ${formatYMd(latest)}，最多只能排到 $maxDaysAhead 天後'
    '${transfer ? '；這類轉帳（例如封存前的結清）不能用匯入帶回' : ''}';

/// Why an invoice of the ministry's file is left out.
String invoiceRefusalWords(InvoiceRefusal why) => switch (why) {
  InvoiceRefusal.rowsDisagree => '同一張發票的日期或商家前後不一致',
  InvoiceRefusal.tooEarly => dayProblemWords(DayProblem.tooEarly),
  InvoiceRefusal.unreadableDay => dayProblemWords(DayProblem.unreadable),
  InvoiceRefusal.shortYear => dayProblemWords(DayProblem.shortYear),
  InvoiceRefusal.tooLate => dayProblemWords(DayProblem.tooLate),
  InvoiceRefusal.badAmount => importAmountWords,
  InvoiceRefusal.voided => '已作廢',
  InvoiceRefusal.repeated => importAlreadyWords,
};

/// Under an imported row whose worth in NT\$ is worked out at today's
/// rate: none of its day or before it is kept ([FoundOn.today]),
/// or the nearest is too old to take ([FoundOn.todayEarlierTooOld]).
String importEstimatedWords(FoundOn found, {required String oldBoard}) =>
    found == FoundOn.todayEarlierTooOld
    ? '$oldBoard；新台幣金額以今日匯率估算'
    : '新台幣金額以今日匯率估算';

/// Under an imported trade whose 成交價 does not make its amount, which
/// stays as the file writes it.
final importPriceLeftWords = '${ExchangeColumn.price.name}和金額對不起來，沒有帶入';

/// An amount of an imported line that is not one.
const importAmountWords = '金額看不懂';

/// An invoice of an imported file already recorded.
const importAlreadyWords = '已經記過';

/// A CSV whose first line lacks a column every file must have: the
/// required columns named ([ExchangeColumn.required]).
final importHeaderWords =
    '第一行要有${[for (final c in ExchangeColumn.values)
      if (c.required) '「${c.name}」'].join('和')}欄位';

/// A line of a CSV whose 編號 ([id]) an earlier line of the file has.
String importRepeatedIdWords(String id) =>
    '檔案裡已經有「${ExchangeColumn.id.name}」是 $id 的一筆';

/// A line whose amount names the currency [read] (`USD 12.50`) for the
/// [account] of the book kept in another, [kept].
String importCurrencyWords(
  String account, {
  required String kept,
  required String read,
}) =>
    '${_accountNamed(account)}是${currencyName(kept)}，'
    '這一行的金額是${currencyName(read)}';

/// How a line left out for its account's currency begins: by the account.
String _accountNamed(String account) => '帳戶「$account」';

/// A line paid in instalments from [account], which is no card: the file
/// does not say it is one.
String importInstallmentsWords(String account) =>
    '${_accountNamed(account)}不是信用卡，不能分期；先新增這張信用卡再匯入';

/// Whether [problem], a line's reason to be left out, is that [account]
/// cannot take it: then another account for the lines with none may.
bool importBlamesAccount(String problem, String account) =>
    problem.contains(_accountNamed(account));

/// A line of a file writing currencies' codes whose amount names none,
/// so is in NT\$, for the [account] kept in [kept]:
/// never read as [kept]. Of the amount a transfer's
/// receiving end got when [received].
String importUncodedWords(
  String account, {
  required String kept,
  bool received = false,
}) =>
    '${_accountNamed(account)}是${currencyName(kept)}，這一行的${received ? '轉入' : ''}${Words.amount}沒寫幣別，'
    '這個檔案裡沒寫幣別的金額是新台幣；若是${currencyName(kept)}，請在金額前寫 $kept';

/// A refund line with no spending it can give back: none named or found
/// with that much left.
const importNoOriginalWords = '找不到可以退款的原支出';

/// How the import preview says a file writes its 支出 amounts:
/// most of them positive, a negative one being spending taken back.
const plainSpendingWords = '支出寫正數：負的支出當作退回，同商家才算退款，否則記收入';

/// ... most of them negative, as many bank exports write every outflow.
const signedSpendingWords = '這個檔案的支出寫負數：負的支出照記支出，正的支出當作退回';

/// Why the preview leaves a line unticked for the person to decide:
/// in a file whose spending is written negative, a positive 支出 with no
/// purchase of the same shop for it to give back.
const importPositiveSpendingWords = '正數支出，找不到同商家消費';

/// Why the preview leaves a line unticked in a small file read as
/// writing its spending positive though most of its 支出 are negative
/// (too few to tell, `signedSpendingAtLeast`): a negative 支出 with no
/// purchase of the same shop, read as income, may be spending.
const importFewSignedWords = '負數支出，找不到同商家消費，先記為收入；若是支出，請改讀成帶正負號';

/// Such a line when the book would refuse it as spending, saying [why]:
/// it stays income, with nothing offered.
String importSpendingRefusedWords(String why) =>
    '$importPositiveSpendingWords；不能記成支出：$why';

/// Why the preview asks about a line it starts ticked: a positive
/// 支出 of a signed file the same as [held], a purchase the book holds
/// with no mark and no refund, which may be that purchase taken back, or
/// that line booked as spending by a version that did not mark it.
/// Unticked, [held] is marked as that line. It is
/// named by its day and shop; its amount is the line's, shown beside.
String importMaybeBookedWords(Entry held) =>
    '正數支出，帳上有同一筆消費（${formatMd(held.date)} ${held.merchant}）：'
    '勾選記成它的退款；'
    '若那筆就是這行改記成的支出，取消勾選，那筆會記下是改記的';

/// The import's button when nothing is ticked but [marked] asked lines
/// were left out: what tapping it does, keep those answers.
/// Backing out is the page's back, which keeps nothing.
String importMarkOnlyWords(int marked) =>
    '記下 ${countOf(marked, CountUnit.entries)}是改記的';

/// Above the accounts and categories an import adds, when they are many
/// (`Import.addsMany`): [accounts] and [categories] of them; and what is
/// asked before 匯入, with its yes.
String importManyAddedWords(int accounts, int categories) =>
    '會新增 $accounts 個帳戶、$categories 個分類，數量很多，請確認檔案的欄位沒有對錯';
String importManyAddedAsk(int accounts, int categories) =>
    '要新增 $accounts 個帳戶、$categories 個分類嗎？';
const importManyAddedYes = '仍要匯入';

/// What the note says once the import is kept: the [entries] added and
/// the [marked] purchases noted as booked from a line.
String importDoneWords(int entries, int marked) => switch ((entries, marked)) {
  (_, 0) => DoneWords.imported(entries),
  (0, _) => '已記下 ${countOf(marked, CountUnit.entries)}消費是改記的',
  _ =>
    '${DoneWords.imported(entries)}，'
        '並記下 ${countOf(marked, CountUnit.entries)}消費是改記的',
};

/// What the note says when an import that only marks found nothing left
/// to mark at the tap, each purchase gone or marked meanwhile:
/// nothing changed, and nothing to take back.
const importNothingMarkedWords = '沒有需要記下的：那幾筆消費已不在帳上，或已有標記';

/// The offer, under such a line, to book it the other way: as spending
/// ([spending]) or back as income.
String importReadAsWords({required bool spending}) =>
    spending ? '改記成支出' : '改記成收入';

/// The title of the panel listing the [count] lines an import left out.
String importSkippedTitle(int count) => '略過 $count 行';

/// ... under it: what becomes of them.
const importSkippedDetail = '這些不會匯入';

/// ... the lines left out with no reason named.
const importSkippedOtherWords = '其他的看不懂或是空白行';

/// The preview's tile of what the file's 支出 below zero are read as:
/// a tap reads them the other way.
const importNegativeSpendingWords = '負的${Words.expense}';
String importNegativeReadWords(SpendingSigns signs) =>
    signs == SpendingSigns.signed ? '算${Words.expense}' : '算退回';

/// A refund whose 退款對象 ([id]) is spending its account cannot take
/// back, [why] being the write rule that says so.
String importRefundTargetWords(String id, String why) =>
    '「${ExchangeColumn.refundOf.name}」$id：$why';

/// Why a refund line is left out whose 退款對象 [id] neither the book nor
/// the file holds: in the trash ([trashed]) or not
/// there at all. It is never taken back from another purchase.
String importRefundTargetMissingWords(String id, {required bool trashed}) =>
    importRefundTargetWords(
      id,
      trashed ? '原支出在「最近刪除」，請先放回再匯入' : '帳本和檔案裡都沒有這筆原支出',
    );

/// A line of a CSV whose 當沖 cell says neither yes nor no.
final importDayTradeWords = '「${ExchangeColumn.dayTrade.name}」看不懂，請填「是」或留空';

/// A line of a CSV whose 標記 cell names no mark.
String importMarkWords(String words) =>
    '不認得的「${ExchangeColumn.mark.name}」「$words」';

/// A row of a foreign account with no rate to value it by and no worth
/// at home written: the file's own column is named.
const importMissingHomeWords =
    '還沒有匯率，請在「$homeAmountColumn」欄填${Words.homeWorth}的金額';

/// A refund's worth at home written not above zero (no [left]), or
/// larger than what of its purchase's worth is not yet given back
/// ([left]), which is told in no figure while amounts are [hidden].
String refundHomeWords(int? left, {bool hidden = false}) => switch (left) {
  null => '「$homeAmountColumn」要大於 0',
  <= 0 => '原支出的「$homeAmountColumn」已經全部退完',
  _ when hidden => '「$homeAmountColumn」超過原支出還可退的金額',
  _ => '「$homeAmountColumn」超過原支出還可退的 ${groupDigits(left)}',
};

/// A file chosen to import that cannot be read as text.
const importUnreadableFileWords = '讀不到這個檔案，請確認是 UTF-8 或 Big5 的文字檔';

/// A file chosen to import that is over the most the import takes
/// ([maxBytes]), so it was not read.
String importFileTooLargeWords(int maxBytes) =>
    '這個檔案超過 ${maxBytes ~/ (1024 * 1024)} MB，太大了，不能匯入';

/// What 匯入 says it reads, under its example: e-invoices.
const importInvoicesHint =
    '財政部「消費明細」CSV 或載具的 M／D 行，記過的不會重複。'
    '紙本的用「記一筆」的「掃發票」';

/// What search finds in ImportExportSection: each setting's name and the other
/// words a person may type for it, marking the card that section builds.
abstract final class ImportExportTopics {
  static const export = SettingTopic('匯出紀錄', words: ['匯出', 'CSV', 'Excel']);

  static const importCsv = SettingTopic('匯入 CSV', words: ['CSV', '匯入']);

  static const invoices = SettingTopic(
    Words.eInvoices,
    words: [Words.invoice, '載具'],
  );
}

/// An e-invoice file imported onto an account not in NT\$: refused, as
/// an invoice is in NT\$.
const invoiceForeignAccountWords = '電子發票是新台幣，請選新台幣帳戶付款';

/// An e-invoice file whose rows cannot be read.
const invoiceUnreadableWords = '檔案格式看不懂';

/// What was pasted or picked for e-invoices when no line of it is one:
/// how many [lines] it has, and what the import reads.
String invoiceNothingReadWords(int lines) =>
    '這 $lines 行都不是電子發票：請用財政部「消費明細」CSV，或手機條碼載具的 M、D 行';

/// Why a line of a file is left out, as 略過 N 行 lists it.
abstract final class ImportLineWords {
  /// The line [line] left out for [why]: 「第 3 行：日期看不懂」.
  static String skipped(int line, String why) => '第 $line 行：$why';

  /// The line is an entry the book has.
  static const inBook = '帳本裡已經有這一筆';

  /// A 類型 not known.
  static String unknownKind(String words) => '不認得的類型「$words」';

  /// A split whose amounts are not read.
  static const splitUnread = '拆分的金額看不懂';

  /// A transfer with no 轉入帳戶.
  static const transferInto = '轉帳要填轉入帳戶';

  /// A repayment whose 還款期數 is no count.
  static final loanPeriod = '${ExchangeColumn.loanPeriod.name}看不懂';

  /// A trade whose 成交價 is no number.
  static final price = '${ExchangeColumn.price.name}看不懂';

  /// A trade with no stock code.
  static const code = '投資要填股票代號';

  /// A trade paid by card.
  static const cardTrade = '投資不能用信用卡';

  /// A trade with no shares.
  static const shares = '請填股數';

  /// A sale or reduction of [code] of more shares than were held then.
  static String short(String? code) => '$code 賣出或減少的股數超過當時持股';
}

/// An amount in [column] not read, for [why].
String unreadableColumnWords(String column, String why) => '$column看不懂：$why';

/// What a copy of an export that failed is recorded as, and what the
/// person is told.
const exportCopyStep = '複製匯出檔';
const exportCopyFailedWords = '複製失敗';

/// What a download of an export that failed is recorded as, and what the
/// person is told.
const exportDownloadStep = '下載匯出檔';
const exportFailedWords = Words.exportFailed;

/// What the preview asks of a file with no 類型 column, before anything
/// is read, and its two answers.
const importUntypedQuestionWords = '檔案裡的正數是';
String importUntypedAnswerWords(UntypedReading reading) => switch (reading) {
  UntypedReading.income => '正數是收入',
  UntypedReading.spending => '正數是支出',
};

/// What each answer does to an amount of the file, as its card shows it.
String importUntypedExampleWords(UntypedReading reading) => switch (reading) {
  UntypedReading.income => '120 → +120',
  UntypedReading.spending => '120 → −120',
};

/// The preview's tile of the answer given, a tap on it reading the file
/// the other way; and what is said as it changes.
const importUntypedReadAsWords = '正數是';
String importUntypedReadWords(UntypedReading reading) =>
    '沒有「類型」欄：${importUntypedAnswerWords(reading)}';

/// Why the preview asks about a line with no 類型 the book already holds
/// the other way round: likely this file read before
/// with the other answer. Unticked, for the person to decide.
const importOtherWayInBookWords = '帳本裡有一筆相同、方向相反的紀錄：可能是先前用另一個答案匯入過';

/// What the import's card says while the question of a file with no 類型
/// waits: its [lines], none read yet.
String importUntypedWaitingWords(int lines) => '$lines 行，先回答下面的問題';

/// Under 正數是支出, for a file whose amounts are mostly negative: likely
/// the other answer.
const importUntypedCautionWords = '這個檔案大多是負數，正數可能是收入';

/// A line of a file, or an entry of the book, as a question about an
/// account shows it: its day, amount and what.
String importLineExampleWords(LineExample line) =>
    [line.day, line.amount, line.what].where((w) => w.isNotEmpty).join(' ');

/// What the preview asks of a name of the file that is more than one
/// account of the book: the [name], how many [lines] name it,
/// the first of them ([examples]) and how many accounts it may be
/// ([among]); of one of [several] accounts of the name the file has and
/// the book has not by their ids, that one, told by
/// its lines. Of one account of the book, it is
/// archived. Of an account found by the id the file gives it,
/// or by where the lines the book holds of it are booked when [learned],
/// the book's of another name, [renamed], or [archived]:
/// what was found said, never that it is the same
/// account, which an id alike does not make it;
/// that it was found for another account of the file too when [shared],
/// which may have no question of its own;
/// found by those lines, of none of these, that
/// they are in more than one account. Each asks which one, the one found
/// first (never a yes or no over several answers). Read before,
/// the lines the book holds of it in no account of its name and
/// [currency] (null: NT\$) when [lost], its currency said and
/// both causes: renamed, or booked by an earlier version in another
/// currency.
String importAccountQuestionWords(
  String name,
  int lines,
  int among, {
  bool several = false,
  List<LineExample> examples = const [],
  String? renamed,
  bool archived = false,
  bool learned = false,
  bool shared = false,
  bool lost = false,
  String? currency,
}) {
  final like = examples.isEmpty
      ? ''
      : '，例如 ${examples.map(importLineExampleWords).join('；')}';
  if (lost) {
    final kept = currencyName(currency ?? homeCode);
    return '檔案裡的「$name」（$lines 行$like）先前匯入過，'
        '帳本裡卻沒有同名的$kept帳戶（可能改了名稱，或舊版把那幾行記到了'
        '其他幣別的帳戶），要記到哪一個，還是新增一個？';
  }
  if (learned && renamed == null && !archived && !shared) {
    return '檔案裡的「$name」（$lines 行$like）先前匯入的幾行記在帳本的'
        '不只一個帳戶，要記到哪一個？';
  }
  if (renamed != null || archived || shared) {
    final found = learned ? '先前匯入的幾行記在' : '的帳戶編號對到';
    final what = [
      if (archived) Words.archivedHead,
      if (renamed != null) '名稱不同',
      if (shared) '檔案裡另一個帳戶也對到它',
    ];
    final asked =
        '檔案裡的「$name」（$lines 行$like）$found帳本的'
        '「${renamed ?? name}」（${what.join('、')}），要記到哪一個？'
        '（它列第一）';
    // Exception to sentence ends: the second sentence after [asked].
    return shared ? '$asked那個帳戶的行可能都已在帳本裡，所以不一定另有一題。' : asked;
  }
  if (several) return '檔案裡有不只一個「$name」帳戶。其中一個（$lines 行$like）要記到哪一個？';
  return among == 1
      ? '檔案裡的「$name」（$lines 行$like）在帳本裡只有一個已封存的同名帳戶，要記到它，還是新增一個？'
      : '檔案裡的「$name」（$lines 行$like）在帳本裡有 $among 個同名帳戶，要記到哪一個？';
}

/// The offer to add an account of [name] for such a name, in place of
/// one of the book's; the offer to put the lines in
/// the one this import adds of the name already when [joins],
/// an answer of its own ([joinAddedAnswer]).
String importAccountAddWords(String name, {bool joins = false}) =>
    joins ? '記到這次新增的「$name」帳戶' : '新增一個「$name」帳戶';

/// Why a transfer is left out whose two ends were found the one account
/// [name]: two of the file's accounts were said to
/// be one of the book's, or a line moves money into its own account.
String importSameAccountWords(String name) =>
    '轉出與轉入都是「$name」這個帳戶，這筆轉帳沒有匯入；同名帳戶請選不同的帳戶';

/// One account offered for such a name: its [name], the [currency] it is
/// kept in, whether [archived], where another is all these too, its
/// [place] among the book's accounts of the name, and [about] it: its
/// latest entry, or that this import adds it.
String importAccountChoiceWords(
  String name,
  String currency, {
  required bool archived,
  int? place,
  String? about,
}) => [
  name,
  currencyName(currency),
  if (archived) Words.archivedHead,
  if (place != null) '第 $place 個',
  ?about,
].join('・');

/// What an account offered is told by: its [latest] entry in the book,
/// or that it has none.
String importAccountLatestWords(LineExample? latest) =>
    latest == null ? Words.noRecords : '最近一筆 ${importLineExampleWords(latest)}';

/// What an account offered that this import adds is told by: its [first]
/// line in the file.
String importAccountAddingWords(LineExample? first) =>
    first == null ? '這次新增' : '這次新增，例如 ${importLineExampleWords(first)}';

/// What was chosen for such a name, told by the first of its lines
/// ([examples]) where the file has more than one of it, and the offer to
/// choose again.
String importAccountChosenWords(
  String name,
  String account, {
  List<LineExample> examples = const [],
}) => examples.isEmpty
    ? '檔案裡的「$name」記到：$account'
    : '檔案裡的「$name」（例如 ${importLineExampleWords(examples.first)}）記到：$account';
const importAccountAgainWords = '重選';

/// What the error log names a failure to read an import file by.
const importReadingWhatWords = '讀取匯入檔';

/// The words of 匯入與匯出's card and its sheet of 匯出多少.
abstract final class ExportWords {
  static const exportHead = '匯出';
  static const exportCsv = '匯出 CSV';
  static const exportHint = '一個月或全部，選好再匯出';
  static const importHead = '匯入';
  static const csvFile = 'CSV 檔案';
  static const csvFileDetail = '別的 App 匯出的';
  static const invoices = Words.eInvoices;
  static const invoicesDetail = '貼上載具或財政部 CSV';

  /// The name of an export's file, by what it holds: 「Extra記帳-2026-11.csv」.
  static String fileName(String what) => '${Words.fileNameStart}$what.csv';

  /// What an export of every entry holds, and its choice.
  static const all = Words.all;

  /// What was exported, after 已複製 or 已下載: 「 12 筆紀錄的 CSV」.
  static String what(String count) => ' $count紀錄的 CSV';
  static String copied(String what) => '已複製$what';
  static String downloaded(String what) => '已下載$what';

  // 匯出多少.
  static const howMuch = '匯出多少';
  static const thisMonth = '這個月';
  static const thisYear = '今年';
  static const custom = Words.custom;
  static String month(int month) => '$month 月';

  /// This year's months up to [month]: 「1–11 月」, or 「1 月」 in January.
  static String yearTo(int month) => month == 1 ? '1 月' : '1–$month 月';
  static String entries(String count) => '$count 筆';
  static const pickDays = Words.pickDate;
  static const from = '從';
  static const to = '到';
  static const fromWhen = '從哪天';
  static const toWhen = '到哪天';
  static String export(String count) => '匯出 $count 筆';
}

/// The words of the import page: how a file comes in, its example, and
/// what was read of it.
abstract final class ImportPageWords {
  static const importInvoices = '匯入電子發票';
  static const importCsv = '匯入 CSV';
  static const clipboardEmpty = '剪貼簿是空的';

  /// Pasted text longer than the import reads (`importPasteMaxChars`).
  static const pastedTooLong = '貼上的文字太長，不能匯入，請分批貼上';

  // The three steps, at the top of the page: where the person is.
  static const steps = [pickFile, check, ExportWords.importHead];
  static const check = '核對';
  static String stepSaid(int step) =>
      '第 $step 步，共 ${steps.length} 步：${steps[step - 1]}';

  /// Nothing new was read, for more than one reason; and the buttons to
  /// paste or pick again.
  static const nothingRead = '沒有可以匯入的紀錄';
  static const pasteAgain = '重新貼上';
  static const pickAgain = '重新選檔案';
  static const paste = '貼上';
  static const pickFile = '選檔案';

  /// An e-invoice export's lines, as the example shows them.
  static const invoiceExample =
      'M|手機條碼|…|2026/11/03|…|全聯|AB12345678|268|開立\n'
      'D|AB12345678|1|鮮奶 2 瓶';

  /// A CSV as the example shows it: the columns most files have, and two
  /// lines of it.
  static final csvColumns = [
    for (final c in [
      ExchangeColumn.date,
      ExchangeColumn.kind,
      ExchangeColumn.amount,
      ExchangeColumn.account,
      ExchangeColumn.category,
      ExchangeColumn.merchant,
    ])
      c.name,
  ];
  static const csvLines = [
    ['2026-11-03', Words.expense, '268', '現金', '飲食', '早餐店'],
    ['2026-11-04', Words.income, '5,000', Words.bankKind, '獎金', ''],
  ];

  /// Under it: the columns a file must have ([ExchangeColumn.required]).
  static final csvNeeds =
      '只有${[for (final c in ExchangeColumn.values)
        if (c.required) c.name].join('和')}必填';

  // The account lines with none are put on, or invoices paid from.
  static const payFromAsk = '用哪個帳戶付款';
  static const payFrom = '付款帳戶';
  static const fallback = '沒填帳戶';
  static const fallbackTo = '沒填帳戶時記到';

  // What was read: a tile each.
  static const read = '讀到';
  static const left = '略過';
  static String lines(int count) => countOf(count, CountUnit.lines);
  static const adding = '會新增';
  static String names(int count) => countOf(count, CountUnit.pieces);

  /// Under a tile that opens or changes something.
  static const why = '看原因';
  static const change = '點一下換';

  /// What the lines read bring in and take out, each when there is any.
  static String inOut({String? gained, String? spent}) => [
    if (gained != null) '收 $gained',
    if (spent != null) '支 $spent',
  ].join(' · ');

  static String transferTo(String account) => '轉到 $account';
  static String importCount(String count) => '匯入 $count';
  static const noneTicked = '沒有勾選的紀錄';
}
