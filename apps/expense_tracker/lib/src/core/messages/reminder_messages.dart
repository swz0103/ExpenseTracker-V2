import 'package:design/setting_topic.dart';

import 'package:design/display/amount.dart';
import 'package:design/display/date.dart';

import 'package:design/words/status_words.dart';
import 'package:design/words/words.dart';

import 'native_messages.dart';

/// The words of the reminders: the names the phone's settings show for
/// each kind of notification, the test notification, and what the
/// reminder settings say about lateness, the calendar and the battery.
abstract final class ReminderMessages {
  /// The notification channels, as the phone's settings list them: each
  /// named as its card ([due], [budget]; review 138 R138-7).
  static const dueChannel = due;
  static const dueChannelAbout = '每天早上一則：扣款、卡費、發票開獎';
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

  /// The morning's one notice: how many things it tells of today, and of
  /// days gone by still open; a thing of another day, one some days
  /// ahead, and how many more there are than it lists.
  static String thingsToday(int count) => '今天 $count 件事';
  static String stillOpen(int count) => '還有 $count 件沒處理';
  static String dueOn(String title, DateTime day) => '$title（${formatMd(day)}）';
  static String dueIn(String title, int days) =>
      '${countOf(days, CountUnit.days)}後 $title';
  static String andMore(int count) => '還有 $count 件';

  /// Its buttons: booking the [count] recurring items it tells of, and
  /// opening the app.
  static String bookAll(int count) =>
      count == 1 ? NativeWords.reminderConfirm : '全部入帳';
  static const look = '看一下';

  /// A draw of the invoice lottery on a morning: with its numbers not
  /// here yet, how many invoices there are to check; what was won, and
  /// the same once more when there are few days left to claim it. Without
  /// the amount while amounts are hidden.
  static String drawn(String months, int invoices) =>
      '$months發票開獎了，有 $invoices 張可以對';
  static String won(String? amount, DateTime until) =>
      '發票中獎${amount == null ? '' : ' $amount'}，領到 ${formatMd(until)}';
  static String claimSoon(String? amount, DateTime until) =>
      '發票獎金${amount == null ? '' : ' $amount '}只能領到 ${formatMd(until)}';

  /// A budget's notice, by its name: all spending when [category] is
  /// null.
  static String budgetOf(String? category) =>
      category == null ? '本月總預算' : '「$category」預算';
  static String usedUp(String budget) => '$budget已${StatusWords.over}';

  /// A budget's notice: what is left or how much over, without the amount
  /// while amounts are hidden, and the days left of the month, today among
  /// them.
  static String budgetNear(String? left, String days) =>
      left == null ? days : '還剩 $left，$days';
  static String budgetOver(String? by, String days) =>
      by == null ? days : '超出 $by，$days';
  static String daysLeft(int days) => days <= 1
      ? '今天是這個月最後一天'
      : '這個月${StatusWords.daysLeft} ${countOf(days, CountUnit.days)}';
  static const seeBudgets = '看預算';

  /// The daily nudge, and what is usual with it when anything is.
  static const nudgeTitle = '今天記帳了嗎？';
  static const nudgeText = '點一下記一筆';
  static String nudgeUsual(List<String> names) => '最近常記：${names.join('、')}';

  /// Its buttons: recording [name] again at once, and anything else; and
  /// what it says once it is recorded, with the way back.
  static String recordThis(String name) => '記 $name';
  static const recordNew = Words.record;
  static String recorded(String name) => '記好了：$name';
  static const recordedText = '下次打開 App 就會寫進帳本';
  static const takeBack = Words.undo;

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
  static const calendarLeft = '已停止同步，舊的提醒請到日曆 App 刪除';

  /// After 去開 for the battery: the app's own page opens, where the
  /// person picks the setting.
  static const batteryHow = '請在「電池」選「不受限制」，提醒才不會被延後';

  // 通知與提醒's cards and the panels they open.

  /// 到期提醒: the card's line, the panel's, and the heading of what
  /// comes next.
  static const due = '到期提醒';
  static String dueCard(String time) => '每天 $time';
  static const dueAbout = '當天的事合成一則';
  static const dueComing = '接下來會提醒';

  /// 預算提醒: the card's line, the panel's, its heading, what it says
  /// with no budget, and each budget's chip: 用到 over a category
  /// and its warning % (總預算 for the whole), and the way to change them.
  static const budget = '預算提醒';
  static const budgetCard = '用到幾成時';
  static const budgetAbout = '${StatusWords.near}、${StatusWords.over}時';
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

  /// Under the cards: the hours nothing comes, but the daily nudge, whose
  /// time is the person's own.
  static String quiet(String from, String until) =>
      '$from–$until 不發通知，留到早上；每日記帳照你選的時間';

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
  static const accessOff = '請到系統設定開啟 ${Words.appName}的通知';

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
