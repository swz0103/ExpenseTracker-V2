/// The words of a card's page, in one place (rule B9 for a module).
library;

import 'package:design/words/status_words.dart';

/// What a card's page says.
abstract final class CardWords {
  /// The note of the transfer that pays a statement, after the card's
  /// name.
  static const payment = '繳款';

  /// The button that pays the statement.
  static const pay = '繳卡款';

  /// The statement's heading, from its first to its last day.
  static String statement(String start, String end) => '本期帳單 · $start–$end';

  /// The account's actions.
  static const record = '記一筆';
  static const reconcile = '對帳';

  /// The next close and moving it.
  static const nextClose = '下次結帳';
  static const moveCloseHint = '遇假日可以前後調整 7 天內';
  static const moveCloseTitle = '這期改在哪天結帳';

  /// What has been spent since the close: the day of the cycle, of how
  /// many.
  static String dayOf(int day, String days) => '第 $day / $days';

  /// The credit left.
  static const available = '可用額度';
  static const noLimit = '未設定額度';
  static String limit(String amount) => '總額度 $amount';
  static String withPending(String amount) => '含分期未繳 $amount';
  static String used(int? percent) => '已用 $percent%';

  /// Cashback and fees this year.
  static const rewardThisYear = '今年回饋';
  static const feeThisYear = '今年年費';
  static String sinceClose(String amount) => '本期 $amount';

  /// The purchases paid in instalments.
  static const plans = '分期中';
  static String nextInstalment(String amount) => '下期 $amount';
  static String planLine(int periods, String count, String left) =>
      '第 $periods / $count · 剩 $left';

  /// What is not billed yet: spent since the close.
  static const unbilled = '本期${StatusWords.notBilled}';

  /// The entries since the close.
  static String from(String day) => '$day 起';
  static const noneSince = '還沒有新的刷卡';

  /// The card's settings.
  static const settings = '設定';
  static const closingDay = '結帳日';
  static const dueDay = '繳款日';
  static String monthly(int day) => '每月 $day 日';
  static const creditLimit = '信用額度';
  static const notSet = '未設定';
}
