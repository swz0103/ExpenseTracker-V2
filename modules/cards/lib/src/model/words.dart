/// The words of a card's page, in one place (rule B9 for a module).
library;

import 'package:design/words/status_words.dart';
import 'package:design/words/words.dart';

/// What a card's page says.
abstract final class CardWords {
  /// The note of the transfer that pays a statement, after the card's
  /// name.
  static const payment = '繳款';

  /// The button that pays the statement.
  static const pay = '繳卡款';

  /// The statement's heading, from its first to its last day.
  static String statement(String start, String end) => '本期應繳 · $start–$end';

  /// The heading of the statement under way, once the last is paid: 未出帳
  /// and its first and last day.
  static String underWay(String start, String end) => '$unbilled · $start–$end';

  /// Under it, when it closes: 1/7 結帳 · 還有 6 天, as 繳款 is said, or 今天
  /// 結帳.
  static String closes(String day, String? daysLeft) => daysLeft == null
      ? '$today$closed'
      : '$day $closed · ${StatusWords.daysLeft} $daysLeft';

  /// The last statement beside the figures, once it is paid.
  static const lastStatement = '上期帳單';

  /// The days on the line under it.
  static const closed = '結帳';
  static const today = Words.today;
  static const dueDate = payment;

  /// The next close and moving it.
  static const nextClose = '下次結帳';
  static const moveCloseHint = '遇假日可以前後調整 7 天內';
  static const moveCloseTitle = '這期改在哪天結帳';

  /// Today's place in the cycle, as a screen reader says it.
  static String todayOf(int day, String days) => '這一期的第 $day 天，共 $days';

  /// The credit left.
  static const available = '可用額度';
  static const noLimit = '未設定額度';

  /// The share of the limit taken; past 999%, as a book far larger than
  /// its card's limit has (已用 355891%), only that it is over: a figure
  /// that long says no more and does not fit a card's line.
  static String used(int? percent) =>
      percent != null && percent > 999 ? overLimit : '已用 $percent%';
  static const overLimit = '已超過額度';

  /// Cashback and fees this year.
  static const rewardThisYear = '今年回饋';
  static const feeThisYear = '今年年費';
  static const addReward = '記一筆回饋';
  static const addFee = '記一筆年費';
  static String fee(String amount) => '年費 $amount';

  /// The purchases paid in instalments.
  static const plans = '分期中';
  static String pending(String amount) => '還沒入帳 $amount';
  static String nextInstalment(String amount) => '下期 $amount';
  static String planLine(int periods, String count, String left) =>
      '第 $periods / $count · 剩 $left';

  /// What is not billed yet: what the next statement asks so far. Never
  /// 本期, which is the last one closed.
  static const unbilled = StatusWords.notBilled;

  /// The entries since the close.
  static String from(String day) => '$day 起';
  static const noneSince = '還沒有新的刷卡';

  /// What was owed when the card was added and is on no statement yet.
  static const openedWith = '加入時的欠款';

  /// What the next statement bills of the purchases in instalments, and
  /// what was paid beyond the last one.
  static const instalments = '分期這一期';
  static const overpaid = '上期多繳的';

  /// The card's settings, under `Words.settings`.
  static const closingDay = '結帳日';
  static const dueDay = '繳款日';
  static String monthly(int day) => '每月 $day 日';
  static const creditLimit = Words.creditLimit;
  static const notSet = '未設定';
}
