/// Every word the recurring module says, in one place (rule B9 for a
/// module); where a period stands is said in the design system's
/// `StatusWords` (rule B7).
library;

import 'package:design/display/amount.dart' show CountUnit, countOf;
import 'package:design/display/date.dart';
import 'package:design/words/words.dart';

import 'package:ledger_entries/model/recurring.dart';

/// The words of 定期交易 and its tabs.
abstract final class RecurringWords {
  /// The page's title, and its button on 更多.
  static const title = '定期交易';

  /// 定期交易 before anything is added.
  static const empty = '房租、訂閱、薪水這些固定的，\n記一次就會每期提醒';
  static const addFirst = '新增固定交易';

  // The month shown.
  static const backToToday = '回到今天';

  // The three figures under the month.
  /// This month's fixed spending; of another month [fixed], its name
  /// beside the count under it ([countIn]).
  static const thisMonthFixed = '本月$fixed';
  static const fixed = '固定支出';
  static String countIn(String month, String count) => '$month · $count';
  static const notYetTaken = '還沒扣';
  static const yearTotal = '一年下來';
  static String monthAverage(String amount) => '平均每月 $amount';

  /// What a tap on [yearTotal] opens, as a screen reader says it.
  static const seeEachYear = '看每一項一年多少';

  /// Under the sums: how many running items are kept in a currency with
  /// no rate yet, so the sums leave them out (review 67 5).
  static String unrated(int count) => '$count 項沒有匯率，未計入';

  // The tabs; the first is named by the month shown.
  static const allItems = '全部項目';

  /// 已暫停 2, or 已暫停 alone when none is.
  static String pausedTab(String paused, int count) =>
      count == 0 ? paused : '$paused $count';

  // A month's days still to do.
  /// Over the days still to come, this month's or a later one's.
  static String comingUp(int count) =>
      '接下來 ${countOf(count, CountUnit.entries)}';

  /// Over the days of a month gone by that were not booked.
  static String notBooked(int count) =>
      '還沒入帳 ${countOf(count, CountUnit.entries)}';
  static const allDone = '這個月都處理好了';
  static const nothingThisMonth = '這個月沒有定期交易';
  static const noneToBook = '這個月$nothingToBook';

  /// Days of months before this one still wait to be booked; a tap goes
  /// to the first of those months.
  static const earlierWaiting = '更早還有沒入帳的';
  static String daysAhead(int days) => '${countOf(days, CountUnit.days)}後';
  static String daysPast(int days) => '過了 ${countOf(days, CountUnit.days)}';

  /// What a day of several items comes to: its spending (合計) and its
  /// income apart (收入), each only when the day has some (R87-4).
  static String dayFigures({String? spent, String? income}) => [
    if (spent != null) '合計 $spent',
    if (income != null) incomeOf(income),
  ].join(' · ');
  static String spendingOf(String amount) => '${Words.expense} $amount';
  static String incomeOf(String amount) => '${Words.income} $amount';

  /// An item's line: its status or how often it comes round, then what
  /// goes with it, such as its account.
  static String line(String first, String then) => '$first · $then';
  static const book = Words.book;

  /// Beside 入帳: let the day go without booking it.
  static const skipDay = '略過';

  /// A button on a day of [name], as a screen reader says it: several
  /// may be on the page at once.
  static String actOn(String action, String name) => '$action「$name」';

  /// Told once a day is let go, with 復原: 已略過「房租」10/5.
  static String skipped(String skippedWords, String name, DateTime day) =>
      '$skippedWords「$name」${formatMd(day)}';

  // What a month is done with.
  /// 已入帳 3 筆, 已略過 1 筆.
  static String settledCount(String status, int count) =>
      '$status ${countOf(count, CountUnit.entries)}';

  /// A day before the first month the book asks for an item's days in
  /// (R87-1): before the item was added, or before its first booking was
  /// written in a book kept from before. Not 「第一期之前」: a start set
  /// back, or an item that ended before it was added, has periods there
  /// (R90-2).
  static const notAsked = '開始記這筆之前，$nothingToBook';

  /// Before the count of such days (R90-4), and over a month of nothing
  /// else ([noneToBook]).
  static const nothingToBook = '不用記';

  // An item's row.
  static String next(String day) => '下次 $day';
  static String rowLabel(String name, String sub, String next) =>
      '$name，$sub${next.isEmpty ? '' : '，下次 $next'}';

  // 全部項目.
  /// Beside 支出 or 收入: how many items, and what they come to in
  /// [month] (本月, 11 月).
  static String sideCount(int count, String month, String sum) =>
      '${countOf(count, CountUnit.items)} · $month合計 $sum';
  static String aYear(String amount) => '一年 $amount';
  static String aMonth(String amount) => '每月 $amount';
  static String shareOf(String share) => '佔 $share';
  static const noRunning = '沒有進行中的項目';

  // 已暫停.
  /// Over 已暫停's list: what a paused item leaves out.
  static const pausedHint = '暫停的項目不會列在本月，也不算進固定支出';
  static const nonePaused = '沒有暫停的項目';

  // The button on 更多.
  static String dueOnMore(int count) =>
      '${countOf(count, CountUnit.entries)}到期';
  static String nextOnMore(String day) => '下一筆 $day';
}

/// How often [item] comes round: 「每月 5 日」「每 2 週 週五」「每年 3/15」.
String rhythmOf(Recurring item) {
  final first = item.start;
  final every = item.every;
  final n = every == 1 ? '' : ' $every ';
  final weekday = first == null ? '' : ' ${formatE(first)}';
  final date = first == null ? '' : ' ${formatMd(first)}';
  return switch (item.unit) {
    RepeatUnit.day => '每$n天',
    RepeatUnit.week => '每$n週$weekday',
    RepeatUnit.month => '每$n${every == 1 ? '月' : '個月'} ${item.day} 日',
    RepeatUnit.year => '每$n年$date',
  };
}
