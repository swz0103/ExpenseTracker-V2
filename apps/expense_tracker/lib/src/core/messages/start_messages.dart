import 'package:design/words/words.dart' show Words;

/// What the card 開始使用 at the foot of 首頁 says: its title with how
/// many are done, what each thing to set up is called, and the button that
/// goes to it.
abstract final class StartWords {
  static const _title = '開始使用';

  /// The card's title, [done] of [total] done, and as it is read out.
  static String heading(int done, int total) => '$_title · $done/$total';
  static String headingSpoken(int done, int total) =>
      '$_title，$total 件做好 $done 件';

  static const firstEntry = '記第一筆';
  static const usualAccounts = '設定常用帳戶';
  static const autoBackup = '開啟自動備份';
  static const monthBudget = '設一個月預算';

  /// The button of each not done yet, a verb and what it is about, so each
  /// is told apart when a screen reader goes from button to button.
  static const toFirstEntry = Words.record;
  static const toAccounts = '設帳戶';
  static const toBackup = '開備份';
  static const toBudget = '設預算';

  /// One done, as it is read out: the tick in words.
  static String doneSpoken(String label) => '$label，已完成';

  /// The cross: the card is not shown again.
  static const close = '不再顯示「$_title」';
}
