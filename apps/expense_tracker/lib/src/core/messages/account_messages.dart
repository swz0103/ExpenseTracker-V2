import 'package:design/words/status_words.dart';
import 'package:design/words/words.dart';

/// The words of 帳戶 and of an account's page.
abstract final class AccountWords {
  /// Under the cards' group: what every card's last statement still asks.
  static String due(String money) => '應繳 $money';

  /// The same once each of them is paid: what the next ones come to.
  static String notBilled(String money) => '${StatusWords.notBilled} $money';

  /// The day a card's next bill closes, at the foot of its card: 10/25
  /// 結帳.
  static String closesOn(String day) => '$day 結帳';

  /// The day a card's bill is due, at the foot of its card: 10/15 繳.
  static String dueOn(String day) => '$day 繳';

  /// A foreign balance's worth: 約 NT$ 3,210.
  static String about(String money) => '約 NT\$ $money';

  /// A group of accounts as a screen reader says it.
  static String group(String kind, String count, String sum) =>
      '$kind，$count，$sum';
  static String sum(String money) => '小計 $money';

  // A card's own fields on the account form, side by side.
  static const creditLimit = Words.creditLimit;
  static const limitHint = '額度';
  static const lastFour = '卡號末四碼';
  static const lastFourHint = '選填，可多組';
  static const lastFourShort = '每組要 4 個數字';

  /// Under 本期應繳 on a card's form: which bill it is, and where the rest
  /// of what is owed goes.
  static String billNote(String closed) =>
      '$closed 結帳的帳單還沒繳的，其餘算${StatusWords.notBilled}';
  static String billBetween(String least, String most) =>
      '要在 $least 到 $most 之間';

  // How an account's balance is said before its figure.
  static const balance = '餘額';
  static const dueNow = '本期應繳';
  static const unbilled = StatusWords.notBilled;

  // The ranges of an account's line.
  static const month1 = Words.range1Month;
  static const month3 = Words.range3Months;
  static const month6 = Words.range6Months;
  static const year = Words.range1Year;
  static const all = Words.all;

  /// What the change beside the balance is over.
  static const lastMonth = '近 1 個月';
  static const last3 = '近 3 個月';
  static const last6 = '近 6 個月';
  static const lastYear = '近 1 年';
  static const sinceStart = '從開始到現在';
  static String lastDays(String days) => '近 $days';

  static const flowIn = '本月流入';
  static const flowOut = '本月流出';
  static const noneThisMonth = '這個月沒有紀錄';

  /// The line as a screen reader says it: over what, from how much to
  /// how much, the highest and the lowest.
  static String line({
    required String range,
    required String from,
    required String to,
    required String high,
    required String low,
  }) => '餘額走勢，$range，從 $from 到 $to，最高 $high，最低 $low';
}
