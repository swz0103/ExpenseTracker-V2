import 'package:design/words/words.dart';

/// What 設定's index says: its title, as 更多 names it (UX-08), and what
/// each card says of how its page stands. The cards' names are the pages' own
/// (`SettingsDestination.label`).
abstract final class SettingsWords {
  static const title = Words.settings;

  /// 安全: with no backups to lock, only the screenshot setting is there;
  /// else whether a password is set.
  static const screenshots = '截圖';
  static const passwordSet = '已設密碼';
  static const noPassword = '目前不用密碼';

  /// 匯入與匯出: what can be brought in.
  static const importKinds = 'CSV、發票';

  /// 最近刪除: nothing there, or how many (counted) that can be put back.
  static const trashEmpty = '沒有';
  static String trashCount(String count) => '$count可放回';

  /// 通知與提醒: none on, or how many kinds are.
  static const noReminders = '都沒開';
  static String remindersOn(int count) => '$count 種開著';

  /// The search over the settings: its hint, what clears it, what it
  /// says when nothing is found, and a setting found read out: its
  /// name, then the page it is on.
  static const searchHint = '搜尋設定';
  static const clearSearch = '清除搜尋';
  static const nothingFound = '找不到這個設定';
  static String foundLabel(String name, String page) => '$name，在$page';

  /// A card read out: its [title], then how it stands.
  static String cardLabel(String title, String detail) => '$title，$detail';
}
