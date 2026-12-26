import 'package:design/words/words.dart' show Words;

/// What the pages say where a way on or out is offered (D85): a list with
/// nothing on it, the tour.
abstract final class FlowWords {
  /// Under the name on the first screen: what the app is (UX-12).
  static const welcomeValue = '資料只存在這支手機，整本加密，不用註冊帳號';

  /// 總覽's first steps on a new book (UX-12), each gone once done; the
  /// third, a backup, is the backup reminder under them.
  static const startTitle = '起步';
  static const startBalances = '設定帳戶的目前餘額';
  static const startBalancesDetail = '現金、銀行的餘額設好，首頁與淨資產才準';
  static const startPassword = '設定帳本密碼';
  static const startPasswordDetail = '打開 App 時要輸入，也可以不設';
  static const startClose = '不再顯示起步提醒';

  /// A setting found by search whose card this phone does not show.
  static const notOnThisPhone = '這支手機沒有這個設定';

  /// 紀錄 with nothing written yet (no search, no filter).
  static const noEntriesYet = Words.noRecords;

  /// 紀錄 on a month with nothing written, in a book that has entries
  /// in other months (D117).
  static const noEntriesThisMonth = '這個月還沒有紀錄';

  /// 紀錄 where the search or the filters leave nothing.
  static const noMatches = '沒有符合篩選的紀錄';

  /// 紀錄 filtered by amount, as its pill says it.
  static String amountBetween(String least, String most) => '金額 $least–$most';
  static String amountFrom(String least) => '金額 $least 以上';
  static String amountUpTo(String most) => '金額 $most 以下';

  /// 紀錄's search: its button, and what its box asks for.
  static const searchRecords = '搜尋紀錄';

  /// 紀錄 narrowed to what a credit card has a part in.
  static const cards = '信用卡';

  /// 紀錄 while a search looks through all of them, where the month is.
  static const everyMonth = '全部月份';

  /// What takes the search and the filters away.
  static const clearFilters = '清除篩選';

  /// 紀錄 narrowed to one account: its sums are the money that came into
  /// and left that account, not income and spending (R159-1).
  static const inflow = '流入';
  static const outflow = '流出';

  /// The preview's 重設範例資料: asked first, with what it clears.
  static const resetSampleAsk = '重設範例資料？';
  static const resetSampleBody = '目前的變更會清除';

  /// Asked when there is no account to write into, and its yes.
  static const needAccount = '還沒有帳戶';
  static const needAccountBody = '先新增一個帳戶，才能記帳';
  static const addAccount = '新增帳戶';

  /// The question before a reconciling entry, [note] (對帳調整): it moves
  /// the balance only, neither spending nor income (D154).
  static String reconcileAsk(String note) => '記一筆「$note」？只調整餘額，不算收支';

  /// Under the question of a reconciling entry: the balance kept, the
  /// one counted and the gap the entry closes.
  static String reconcileGap(String book, String counted, String gap) =>
      '帳上 $book，實際 $counted，差 $gap';

  /// Under the balance typed for an account with records, when saving
  /// writes the gap as a [note] dated today (D130): [signed] is the gap
  /// with its sign.
  static String reconcileAhead(String note, String signed) =>
      '會在今天新增一筆$note $signed';

  /// Ends the tour at any stop.
  static const skipTour = '略過';

  /// 帳戶 with no account yet.
  static const noAccountsYet = '還沒有帳戶，按右上的新增開始';
}

/// What settling an account or a person before archiving says: where the
/// money left goes, or what pays the debt; with no account of its
/// currency, the offer to add one or keep it (review 35).
abstract final class SettleWords {
  /// The picker's title: money left goes to an account.
  static const moveTo = '餘額轉到哪個帳戶';

  /// The picker's title: a debt is paid from an account.
  static const payFrom = '由哪個帳戶結清欠款';

  /// The note of the transfer that settles the account [name].
  static String settling(String name) => '$name結清';

  /// No open account of [currency] (its name) to settle with.
  static String noAccount(String currency) => '沒有$currency的帳戶可以結清';

  /// What can be done about it, for [name].
  static String noAccountBody(String name) => '先新增一個同幣別的帳戶，或保留「$name」不封存';
}
