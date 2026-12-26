/// Every word the reports module says, in one place (rule B9 for a
/// module), with the status word of a 預定 entry (rule B7).
library;

import 'package:design/words/words.dart';
import 'package:design/words/status_words.dart';

import '../calc/report_period.dart' show ReportSpan;

/// The words of a report's periods, of its comparison and of its page.
abstract final class ReportWords {
  // A period's title, by its span.
  static String quarterName(int quarter) => '第 $quarter 季';

  /// A week of a month's stretches, by the day it starts on.
  static String weekFrom(int day) => '$day 日';

  /// A month of a quarter's or a custom period's stretches.
  static String monthShort(int month) => '$month月';

  /// What a period left, income less spending (a comparison's line).
  static const left = '結餘';

  /// Under the 分類 tab's bubbles: the category that spent the most more
  /// than a year before, over by how much.
  static const mostMore = '比去年多最多';

  /// Over the categories' own bars, a month or a week each.
  static const byMonth = '每個月的走勢';
  static const byWeek = '每週的走勢';

  /// Under the bubbles: a category whose refunds of earlier purchases came
  /// to more than the period spent on it, and by how much ([amount],
  /// signed).
  static String refunded(String name, String amount) =>
      '$name ${Words.refund} $amount';

  /// Under a report whose period holds 預定 entries: how many, and what
  /// they will spend once their days come (D25).
  static String planned(int count, String spending) =>
      '${StatusWords.planned} $count 筆 · 支出 $spending，到日期才計入';

  /// A category's spending against last year's same stretch, read aloud
  /// (review 47 3): 較去年同期多 5%, or 少; 與去年同期持平 for no change
  /// (review 67 6).
  /// The same in a corner: 「▲12%」; past a thousand percent how much more is
  /// no longer worth reading.
  static String changeShort(int change) =>
      '${change < 0 ? '▼' : '▲'}'
      '${change.abs() > 999 ? '999%+' : '${change.abs()}%'}';

  static String changeOnLastYear(int change) => change == 0
      ? '與去年同期持平'
      : '較去年同期${change > 0 ? '多' : '少'} ${change.abs()}%';

  // 財務報表's page.
  static const title = '財務報表';

  /// Under 財務報表's button on 更多: this month's savings rate.
  static String savingsRate(String percent) => '結餘率 $percent';
  static const flowTab = '收支';
  static const compareTab = '比較';
  static const habitsTab = '習慣';

  /// The spans to choose from: a month, a quarter, a year, or a range.
  static const spans = ['月', '季', '年', Words.custom];
  static const periodPicker = '報表期間';
  static const choosePeriod = '選擇期間';

  /// Back to the one today is in; none for 自訂, which has none.
  static String? backTo(ReportSpan span) => switch (span) {
    ReportSpan.month => Words.backToMonth,
    ReportSpan.quarter => '回本季',
    ReportSpan.year => '回今年',
    ReportSpan.custom => null,
  };
  static const previous = Words.previousPeriod;
  static const next = Words.nextPeriod;
  static const custom = Words.custom;
  static const lastYear = '去年同期';

  /// What a comparison against last year is called, less its 同期.
  static const sameStretch = '同期';
  static const compareRange = '要比較的期間';
  static const mostChanged = '變化最多的分類';
  static const savePicture = Words.savePicture;
  static const pictureSaved = Words.pictureSaved;
  static const pictureNotSaved = Words.pictureNotSaved;

  /// The file a report saved as a picture is named, by its period.
  static String pictureName(String period) =>
      '${Words.fileNameStart}報表-$period.png';
  static const nothingInPeriod = '這段時間沒有紀錄';

  /// Over the months already over, when one is under way.
  static const monthlyAverage = '平均每月支出';
  static const weeklyAverage = '平均每週支出';
  static const highest = '支出最高';
  static const wholePeriod = '整段期間';
  static const flowAndWorth = '收支與淨資產';
  static String worthFromTo(String before, String now) => '淨資產 $before → $now';

  /// Under net worth over time, when the book holds stocks.
  static const pastPrices = '查不到股價的日子，用最近的收盤價';

  /// A month of a year's stretches, by its number.
  static String monthOf(String month) => '$month 月';
  static const nothingLastYear = '去年同期沒有紀錄';
  static String onLastYear(String change) => '較去年同期 $change';
  static const kept = Words.kept;
  static const recorded = '記帳';
  static String daysAndEntries(String days, String entries) => '$days、$entries';
  static const busiestMonth = '花最多的月份';
  static String monthSpent(String month, String amount) => '$month 月 $amount';
  static const biggestSpend = '最大一筆支出';
  static const mostVisited = Words.mostVisited;
  static const yearSummary = '年度總結';
  static const arrowsMean = '▲▼ 跟去年同期比';

  // The blocks.
  static const inShort = '收';
  static const outShort = '支';
  static const leftShort = '餘';
  static String leftUntil(String day) => '結餘 · 至 $day';
  static String incomeOf(String amount) => '收入 $amount';

  /// A stretch of 收支與淨資產's bars, as a screen reader says it.
  static String stretchSpoken(String name, String income, String expense) =>
      '$name，收入 $income，支出 $expense';
  static String withDividends(String amount) => '含股息 $amount';

  /// The block of the smallest categories together (D53).
  static const rest = '其他';

  // The 習慣 tab.
  static const busiestDay = '花最多的一天';
  static String weekday(String name) => '週$name';
  static String stretchTotal(String amount) => '共 $amount';
  static String visits(String times, String each) => '$times · 每次約 $each';
  static const merchants = '常去商家';
  static String merchantsTotal(String total) => '合計 $total';
  static const weekdays = '星期';
  static const dailyAverageLine = '虛線是平均';
}
