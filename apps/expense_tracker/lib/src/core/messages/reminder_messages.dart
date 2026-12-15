import 'package:design/setting_topic.dart';

import 'package:design/display/amount.dart';

import 'package:design/words/status_words.dart';

/// The words of the reminders: the names the phone's settings show for
/// each kind of notification, the test notification, and what the
/// reminder settings say about lateness, the calendar and the battery.
abstract final class ReminderMessages {
  /// The notification channels, as the phone's settings list them: each
  /// named as its card ([due], [budget]; review 138 R138-7).
  static const dueChannel = due;
  static const dueChannelAbout = '定期扣款、卡費到期';
  static const nudgeChannel = '每日記帳提醒';
  static const nudgeChannelAbout = '當天還沒記帳時提醒';
  static const budgetChannel = budget;
  static const budgetChannelAbout = '預算用到警示比例或${StatusWords.over}時';

  /// The test notification 試一則 sends.
  static const testTitle = '測試通知';

  /// What starts the last line of each event the app writes into a
  /// calendar, before its key (`CalendarSync.mark`); the person sees it
  /// there, and the events already written carry it. A mark, not
  /// `Words.appName`: it stays as it is whatever the app is called.
  static const calendarMark = '記帳本#';
  static const testText = '提醒會像這樣出現';

  /// The daily nudge.
  static const nudgeTitle = '今天記帳了嗎？';
  static const nudgeText = '點一下記一筆';

  /// How late a reminder may come when alarms on the minute are off or
  /// not allowed: 「最多晚 1 小時」.
  static String lateBy(Duration lateness) =>
      '最多晚 ${countOf(lateness.inHours, CountUnit.hours)}';

  /// Under 準時提醒 while it is off: what to expect without it.
  static String lateWithout(Duration lateness) =>
      '未開啟時可能延後，${lateBy(lateness)}';

  /// 到期提醒's details with nothing coming: 「62 天內沒有到期的項目」.
  static String nothingDueWithin(int days) =>
      '${countOf(days, CountUnit.days)}內沒有到期的項目';

  /// The Google 日曆 card and its details.
  static const calendarTitle = 'Google 日曆';
  static const calendarAbout = '提醒定期扣款與卡費';
  static String calendarSyncedTo(String name) => '同步到「$name」';
  static const calendarPick = '同步到哪個日曆';
  static const calendarAmounts = '寫入金額';
  static const calendarAmountsOn = '例：繳卡費：玉山卡 12,345';
  static const calendarAmountsOff = '例：繳卡費：玉山卡';
  static const calendarChange = '換日曆';
  static const calendarStop = '不再同步';

  /// Linking a calendar: what came of it.
  static const calendarNoAccess = '沒有取得日曆權限，可以到系統設定開啟';
  static const calendarNone = '手機上沒有可寫入的日曆，請先在日曆 App 登入 Google 帳號';
  static const calendarNotSynced = '日曆沒有同步成功';
  static String calendarWritten(int count) =>
      '已把 ${countOf(count, CountUnit.pieces)}到期提醒放進日曆';
  static const calendarUnreachable = '日曆沒有連上';

  /// 不再同步 when the app's events could be taken off the calendar.
  static const calendarCleared = '已停止同步，之後的提醒已從日曆刪除';

  /// 不再同步 when they could not (calendar access turned off): the link
  /// is dropped all the same.
  static const calendarLeft = '已停止同步；日曆無法存取，已寫入的提醒請到日曆 App 刪除';

  /// After 去開 for the battery: the app's own page opens, where the
  /// person picks the setting.
  static const batteryHow = '請在「電池」選「不受限制」，提醒才不會被延後';

  // 通知與提醒's cards and the panels they open.

  /// 到期提醒: the card's line, the panel's, and the heading of what
  /// comes next.
  static const due = '到期提醒';
  static const dueCard = '信用卡、定期交易';
  static const dueAbout = '定期扣款、卡費';
  static const dueComing = '接下來會提醒';

  /// 預算提醒: the card's line, the panel's, its heading, what it says
  /// with no budget, and each budget's chip: 用到 over a category
  /// and its warning % (總預算 for the whole), and the way to change them.
  static const budget = '預算提醒';
  static const budgetCard = '用到幾成時';
  static const budgetAbout = '用到警示比例、${StatusWords.over}時';
  static const budgetNow = '現在的設定';
  static const noBudgets = '還沒有設定預算';
  static const budgetUsed = '用到';
  static String budgetChip(String category, int warning) =>
      '$category $warning%';
  static const toBudgets = '到預算管理改比例 ›';

  /// 每日記帳: the card's line at a time, with how timely after it, the
  /// panel's line, the time read out, and the picker's title.
  static const daily = '每日記帳';
  static String dailyCard(String time, String timing) => '每天 $time$timing';
  static const dailyAbout = '當天沒記帳才提醒';
  static String nudgeAt(String time) => '提醒時間：$time';
  static const nudgeTimeTitle = '每天幾點提醒';

  /// 準時提醒: the switch, and what it needs while on; on the daily
  /// card, after the time, while it is on and allowed.
  static const exact = '準時提醒';
  static const exactNeedsAlarm = '需要允許鬧鐘';
  static const onTime = ' · 準時';
  static String lateTiming(Duration lateness) => ' · ${lateBy(lateness)}';
  static const allowAlarms = '請在接下來的畫面允許「鬧鐘與提醒」';

  /// The calendar's card once linked, [amounts] when it writes them.
  static String calendarLinked({required bool amounts}) =>
      '已連結${amounts ? ' · 寫金額' : ''}';

  /// Asking to post notifications: what is said when it is refused
  /// (turning one on) or still off.
  static const accessRefused = '沒有取得通知權限，可以到系統設定開啟';

  // Exception to glossary: a switch in the system settings, which is
  // turned on (開啟).
  static const accessOff = '請到系統設定開啟記帳本的通知';

  /// 試一則: sent, and when it could not be.
  static const testSent = '一分鐘後會跳出一則測試通知';
  static const testFailed = '無法傳送測試通知';
}

/// What search finds in RemindersSection (N8): each setting's name and the other
/// words a person may type for it, marking the card that section builds.
abstract final class ReminderTopics {
  static const due = SettingTopic(
    ReminderMessages.due,
    words: ['信用卡', '定期', '通知'],
  );

  static const budget = SettingTopic(
    ReminderMessages.budget,
    words: ['預算', '通知'],
  );

  static const daily = SettingTopic('每日記帳提醒', words: ['每天', '提醒時間', '通知']);

  static const linkCalendar = SettingTopic('日曆', words: ['行事曆', '同步']);

  static const phone = SettingTopic('手機的通知設定', words: ['通知權限', '電池', '測試通知']);
}
