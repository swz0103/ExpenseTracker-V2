/// Every word the reports module says, in one place (rule B9 for a
/// module).
library;

/// The words of a report's periods, of its comparison and of its page.
abstract final class ReportWords {
  // A period's title, by its span.
  static String monthTitle(int year, int month) => '$year 年 $month 月';
  static String quarterTitle(int year, int quarter) => '$year 年 第 $quarter 季';
  static String yearTitle(int year) => '$year 年';

  /// A week of a month's stretches, by the day it starts on.
  static String weekFrom(int day) => '$day 日';

  /// A month of a quarter's or a custom period's stretches.
  static String monthShort(int month) => '$month月';

  /// What a period left, income less spending (a comparison's line).
  static const left = '結餘';
}
