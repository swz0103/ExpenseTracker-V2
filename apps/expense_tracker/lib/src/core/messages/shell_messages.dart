/// The words of the app's frame (app/): its tabs, the 更多 page's groups,
/// the note after an entry is kept, and what the notifications' inbox
/// booked.
abstract final class ShellWords {
  /// The tabs of the bar at the foot, besides 紀錄 and 帳戶.
  static const overview = '首頁';
  static const more = '更多';

  /// The 更多 page's three groups.
  static const reportsGroup = '報表與投資';
  static const plansGroup = '預算與往來';
  static const setupGroup = '分類與設定';

  /// Under 標籤與商家: how many tags, [count] already counted.
  static String tagsCount(String count) => '$count標籤';

  /// Under 設定: what is found there.
  static const settingsDetail = '備份、提醒';

  /// The note after an entry is kept: 已記下, or 已更新 for one changed,
  /// with the gain or loss a sale realized ([realized], already shown as
  /// the amounts are) when it made one.
  static String kept({required bool updated, String? realized}) =>
      '${updated ? '已更新' : '已記下'}'
      '${realized == null ? '' : ' · 已實現 $realized'}';

  /// The note's button: another like it, or the one kept.
  static const recordAgain = '再記一筆';
  static const look = '查看';

  /// What the notifications' inbox booked, [count] already counted, and
  /// the heading of what it could not.
  static String inboxBooked(String count) => '已依通知上的確認記下 $count';
  static const inboxHeading = '通知上的確認';

  /// What was recorded from a notification or the widget: [what] it was,
  /// or how many; with [booked] recurring ones beside, when any.
  static String inboxRecorded(String what, [String? booked]) =>
      '記好了：$what${booked == null ? '' : '，另外入帳 $booked'}';
  static const inboxGone = '要再記一次的那筆已經刪掉了，沒有記下';
}
