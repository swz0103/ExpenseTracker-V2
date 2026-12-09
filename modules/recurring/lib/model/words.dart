/// Every word the recurring module says, in one place (rule B9 for a
/// module); where a period stands is said in the design system's
/// `StatusWords` (rule B7).
library;

import 'package:design/display/amount.dart' show CountUnit, countOf;
import 'package:design/display/date.dart';

import 'package:ledger_entries/model/recurring.dart';

/// The words of 定期交易 and the pages under it.
abstract final class RecurringWords {
  /// The page's title, and its button on 更多.
  static const title = '定期交易';
  static const manage = '管理';

  /// 定期交易 before anything is added.
  static const empty = '房租、訂閱、薪水這些固定的，\n記一次就會每期提醒';
  static const addFirst = '新增固定交易';

  // The month and its cells.
  /// The month shown, with its year when it is not this year (R90-5):
  /// 「10 月」, 「2025 年 10 月」.
  static String month(int month, {int? year}) =>
      year == null ? '$month 月' : '$year 年 $month 月';
  static const backToToday = '回到今天';
  static const notYetTaken = '還沒扣';
  static String takenIn(int month, {int? year}) =>
      '${RecurringWords.month(month, year: year)}要扣';
  static const yearlyCell = '固定支出/年 ›';
  static String opens(String label) => '$label ›';

  /// Under the sums: how many running items are kept in a currency with
  /// no rate yet, so the sums leave them out (review 67 5).
  static String unrated(int count) => '$count 項沒有匯率，未計入';

  // The day chosen.
  /// A day of the calendar, with its year when not this year (R95-3).
  static String dayLabel(int month, int day, {int? year}) =>
      '${RecurringWords.month(month, year: year)} $day 日';
  static const separator = '，';
  static String daysAhead(int days) => '${countOf(days, CountUnit.days)}後';
  static String daysPast(int days) => '過了 ${countOf(days, CountUnit.days)}';

  /// A day of several items: when, what its spending comes to (合計) and
  /// its income apart (收入), each only when the day has some (R87-4).
  static String dayFigures(String when, {String? spent, String? income}) => [
    when,
    if (spent != null) '合計 $spent',
    if (income != null) '收入 $income',
  ].join(' · ');
  static const nothingThatDay = '這天沒有固定交易';
  static const addOnDay = '＋ 新增';
  static String notAgain(String words) => '$words · 不會再記';
  static const book = '入帳';

  /// A day before the first month the book asks for an item's days in
  /// (R87-1): before the item was added, or before its first booking was
  /// written in a book kept from before. Not 「第一期之前」: a start set
  /// back, or an item that ended before it was added, has periods there
  /// (R90-2).
  static const notAsked = '開始記這筆之前，不用記';

  /// Over a day whose items are all not asked for (R90-4).
  static const nothingToBook = '不用記';

  /// Beside 入帳 on a day due: let the day go without booking it.
  static const skipDay = '略過';

  /// Told once a day due is let go: 已略過 10/5，可在月曆上恢復.
  static String skipped(String skippedWords, DateTime day) =>
      '$skippedWords ${formatMd(day)}，可在月曆上恢復';

  // An item's row.
  static String next(String day) => '下次 $day';
  static String rowLabel(String name, String sub, String next) =>
      '$name，$sub${next.isEmpty ? '' : '，下次 $next'}';

  // 管理固定項目.
  static const manageTitle = '管理固定項目';
  static String sideCount(int count, String monthly) =>
      '$count 項 · 本月合計 $monthly';

  // 訂閱與固定支出.
  static const subscriptionsTitle = '訂閱與固定支出';
  static const noFixedSpending = '還沒有固定支出';
  static const eachYear = '每一項一年多少';
  static const byAmount = '依金額';
  static String aYear(String amount) => '一年 $amount';
  static String aMonthAndShare(String amount, String share) =>
      '每月 $amount · 佔 $share';
  static const yearTotal = '一年下來';
  static String monthAverage(String amount) => '平均每月 $amount';

  // 已暫停.
  /// Over 暫停's list: what a paused item leaves out.
  static const pausedHint = '暫停的項目不會出現在月曆上，也不算進每月固定支出';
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
