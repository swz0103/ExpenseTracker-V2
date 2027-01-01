/// Every word the budgets module says, in one place (rule B9 for a
/// module): its button on 更多, 預算管理, a budget's form and the month
/// picker.
library;

import 'package:design/display/date.dart';
import 'package:design/words/words.dart';
import 'package:ledger_entries/model/budget.dart' as kept;

/// The words of 預算管理's button on 更多, its page and its sheets.
abstract final class BudgetWords {
  /// The page's name.
  static const title = '預算管理';

  /// The button's line when no whole budget is set.
  static const notSet = Words.notSet;

  /// The whole month's budget, by name (also on 提醒).
  static const total = '總預算';

  /// The budget for buying shares, by name. Not 投資, which a category of
  /// the person's own may be called.
  static const investing = '投資買進';

  /// The budget kept under [key], by name.
  static String nameOf(String key) => switch (key) {
    kept.allSpending => total,
    kept.allInvesting => investing,
    _ => key,
  };

  /// [month] by its number: 「11 月」.
  static String monthName(int month) => formatMMM(month);

  /// 本月, or [month] by its number when it is another.
  static String monthOf(int month, {required bool current}) =>
      current ? thisMonth : monthName(month);

  static const thisMonth = '本月';

  // The page.
  static const limitsHeading = '各項額度';
  static const addLimitLabel = '新增一項額度';
  static const used = '已用 ';
  static String ofTotal(String amount) => ' / $amount';
  static String withCarried(String amount) => '（含上月剩 $amount）';
  static const ended = ' · 已結束';
  static String carriedTo(String amount, int month) =>
      '剩下的 $amount 已加到 ${monthName(month)}';
  static const editTotal = '改總預算';
  static String today(int month, int day) => '今天 $month/$day';
  static String spentIn(String when) => '$when花了';
  static const setBudget = '設定預算';

  // How the month is going.
  static const averagePerDay = '平均每天花';
  static String monthDays(int month, String days) =>
      '${monthName(month)} $days';
  static const againstBudget = '跟預算比';
  static String savedOrOver(String amount, {required bool saved}) =>
      '${saved ? '省' : '超'} $amount';
  static String usedPercent(String percent) => '用了 $percent';
  static const perDayLeft = '每天可以花';
  static String daysLeft(String days) => '剩 $days';
  static const monthEnd = '月底預估';
  static String forecastFrom(int day) => '第 $day 天起估算';
  static String willOver(String amount) => '會超 $amount';
  static String aboutLeft(String amount) => '約剩 $amount';

  // A budget's form.
  static const monthlyLimit = '每月額度';
  static const warnAt = '用到幾成時提醒';

  /// What the whole budget counts: all spending, less the categories
  /// [without], and the shares bought when [withInvesting].
  static String wholeCounts(
    List<String> without, {
    required bool withInvesting,
  }) => [
    without.isEmpty ? '這個月所有支出' : '這個月的支出',
    if (withInvesting) '和$investing',
    if (without.isNotEmpty) '，不含${_few(without)}',
  ].join();

  /// The switch that has the whole budget count the shares bought, over
  /// [investingLimit].
  static const countInvesting = '$investing也算進來';

  /// What the whole budget leaves out: on its form, in the sheet that
  /// picks them, and after what is used on 預算管理.
  static const leaveOut = '不算進去的分類';
  static const leaveOutNone = '全部都算';
  static String leftOut(List<String> names) => _few(names);
  static const leaveOutTitle = '哪些不算進總預算';
  static const leaveOutHint = '買股票要不要算，回上一頁選';

  /// After what is used on 預算管理: what the whole budget counts that is
  /// no spending, and the categories [without] it; nothing for all
  /// spending alone.
  static String apart(List<String> without, {required bool withInvesting}) => [
    if (withInvesting) '含$investing',
    if (without.isNotEmpty) '不含${_few(without)}',
  ].map((part) => ' · $part').join();

  /// The limits inside the whole budget come to [amount] more than it.
  static String overAllotted(String amount) => '合計比$total多 $amount';

  /// One or two [names] in full; of more, the first and how many.
  static String _few(List<String> names) =>
      names.length <= 2 ? names.join('、') : '${names.first}等 ${names.length} 類';
  static const tagLimit = '標籤額度';
  static const categoryLimit = '分類額度';
  static const investingLimit = '買進的錢，含手續費';
  static const deleteLimit = '刪除額度';
  static const usedThisMonth = '這個月已用 ';
  static String usedIn(int month) => '${monthName(month)}$used';
  static String warnAtPercent(int percent) => '$percent% 時提醒';
  static const carryOver = '沒用完的留到下個月';
  static const carryOverHint = '加到這個月的額度';

  // The month picker and the sheet that adds an allowance.
  static const addLimitTitle = '幫哪個設額度';
  static const addLimitHint = '已經設過額度的不會出現在這裡';
}
