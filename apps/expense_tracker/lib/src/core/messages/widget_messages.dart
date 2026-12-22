import 'package:design/words/status_words.dart';
import 'package:design/words/words.dart';

/// The words of the home-screen widget while it shows no figure of the
/// ledger: none was chosen in 設定 › 外觀 › 桌面小工具, or amounts are
/// hidden in the app. It says so and that a tap opens the app, so it
/// reads as meant, not as broken; its 支出 and 收入 buttons work as ever.
///
/// The widget itself draws these from `NativeWords.kt` (`WidgetView.of(null,
/// …)` in `SummaryWidget.kt`), as it has no snapshot to read then (nothing
/// of the ledger is written to disk); a test holds the two to the same
/// words (test/scenarios/app/widget_words_test.dart).
abstract final class WidgetWords {
  static const hiddenTitle = Words.appName;
  static const hidden = '已隱藏金額';
  static const hiddenOpen = '點此打開';

  /// The widget once the month it was written in is over: it asks for the
  /// app rather than show last month's figures as this one's. Handed to
  /// it in the snapshot ([widgetStaleFace]); `NativeWords.kt` keeps them
  /// for a snapshot written before they were.
  static const staleTitle = '本月概況';
  static const staleFigure = '—';
  static const staleDetail = '打開 App 更新本月數字';

  /// The month's figures: what it spent, its budget, and what is left of
  /// that or over it.
  static String monthSpent(int month) => '$month 月支出';
  static String monthBudget(int month) => '$month 月預算';
  static String monthLeft(int month) => '$month 月預算剩';
  static String monthOver(int month) => '$month 月${StatusWords.over}';
  static String budgetOf(String amount) => '預算 $amount';
  static const noBudget = '沒有設定每月總預算';

  /// 今天還能花: what today may still take of the month's budget, or by
  /// how much it took more than its share; what it spent when no budget
  /// is set; and the share of its budget it has used, where no amount may
  /// be shown.
  static const leftToday = '今天還能花';
  static const overToday = '今天多花了';
  static const spentToday = '今天花了';
  static const nothingToday = '今天還沒花';
  static const budgetToday = '今天的預算';
  static String spentSoFar(String amount) => '$spentToday $amount';

  /// What a screen reader calls a button for 支出 or 收入.
  static String recordOf(String kind) => '記$kind';

  /// 一鍵記: what is recorded again and again, one tap each.
  static const usual = '一鍵記';

  /// The widget with today, the month and 一鍵記 together.
  static const both = '今天和本月';
  static const noUsual = '同一筆記過 3 次，就會列在這裡';

  /// How many were recorded with a tap since the app was last opened, a
  /// number in place of `%s`; said when it is more than one.
  static const usualMany = '記好了 %s 筆';
  static const usualFailed = '沒記到，打開 App 再記';

  /// 設定 › 桌面小工具: putting one on the home screen from there, and how
  /// it is done by hand where the phone's home screen takes none that way.
  static const place = '加到桌面';
  static const placeNote = '「$usual」和「$both」會列出常記的店名，不解鎖也看得到';
  static const placeByHand = '這支手機要自己放：長按桌面空白處，選「小工具」，再找「${Words.appName}」';

  /// Under 今天還能花 while something recorded with a tap waits for the
  /// app: the figure does not count it yet.
  static const usualWaiting = '打開 App 才會算進去';
}

/// The home-screen widgets a person can pick, by the names the phone
/// knows them by (`WidgetKind` in HomeWidgets.kt), with what the phone's
/// own list and 設定 › 桌面小工具 call them and say of them
/// (AndroidManifest.xml, res/values/strings.xml; a test holds them to the
/// same words).
enum HomeWidgetKind {
  summary(WidgetWords.staleTitle, '本月花費、預算和這週每天花多少'),
  budget('預算剩多少', '一列高，兩個按鈕記支出、收入'),
  today(WidgetWords.leftToday, '這個月剩的預算，平均到今天'),
  usual(WidgetWords.usual, '常記四筆，按一下記好，可以復原'),
  combined(WidgetWords.both, '今天能花、本月花費和常記三筆');

  const HomeWidgetKind(this.label, this.about);

  final String label;
  final String about;

  /// Whether it lists what is recorded again and again: the names of
  /// shops, which the app writes for the home screen only while one of
  /// these is on it.
  bool get listsUsual => this == usual || this == combined;
}

/// The widget's face once its month is over, in the snapshot's `stale`.
const widgetStaleFace = <String, Object?>{
  'title': WidgetWords.staleTitle,
  'figure': WidgetWords.staleFigure,
  'detail': WidgetWords.staleDetail,
};

/// The widget's face with no figure, in the snapshot's own fields, for
/// the pictures of it the app draws.
const hiddenWidgetFace = <String, Object?>{
  'title': WidgetWords.hiddenTitle,
  'figure': WidgetWords.hidden,
  'detail': WidgetWords.hiddenOpen,
  'shortLabel': WidgetWords.hidden,
  'shortFigure': WidgetWords.hiddenOpen,
};
