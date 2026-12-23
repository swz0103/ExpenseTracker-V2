/// Every word the captures module says or reads for, in one place (rule B9
/// for a module): 通知匣, its settings card, and the words a bank's notice
/// is known by.
library;

import 'package:design/display/amount.dart';
import 'package:design/words/status_words.dart';
import 'package:design/words/words.dart';

/// The words of 通知匣.
abstract final class CaptureWords {
  /// The page's name.
  static const title = '通知匣';

  /// The button that opens the page as a screen reader says it, with how
  /// many wait.
  static String open(int waiting) =>
      waiting == 0 ? title : '$title，${_entries(waiting)}待處理';

  static String _entries(int count) => countOf(count, CountUnit.entries);

  /// Several facts on one line.
  static String line(Iterable<String> facts) => facts.join(' · ');

  /// The same facts as a screen reader says them.
  static String spokenLine(Iterable<String> facts) => facts.join('，');

  // What waits.
  static const none = '都處理完了';
  static const like = '像是記過了';
  static String lastFour(String digits) => '末四碼 $digits';
  static const noCard = '沒寫哪張卡';
  static const unread = '讀不懂的';
  static const noShop = '沒寫商家';

  // What can be done with it.
  static String tick(String shop) => '選取 $shop';
  static const skip = '略過';
  static const skipAll = '都略過';
  static String book(int count, String sum) =>
      count == 0 ? bookNone : '$bookNone ${_entries(count)} · $sum';
  static String spokenBook(int count, String sum) =>
      count == 0 ? bookNone : spokenLine(['$bookNone ${_entries(count)}', sum]);
  static const bookNone = Words.book;
  static const pickCard = '選卡片';
  static String whichCard(String digits) => '末四碼 $digits 是哪張卡';
  static const newCard = '新增信用卡';

  // What was done.
  static String didBook(int count) =>
      '${StatusWords.booked} ${_entries(count)}';
  static String didSkip(int count) =>
      '${StatusWords.skipped} ${_entries(count)}';
  static String didCard(String digits, String card) =>
      '以後末四碼 $digits 就記在「$card」';
  static const didPutBack = '已放回通知匣';

  // Those done with.
  static const done = '處理過的';
  static const noneDone = '還沒有處理過的';
  static const putBack = '放回';

  // Reading the phone's notices.
  static const access = '讀刷卡通知';
  static const accessOn = '開著';
  static const accessOff = '沒開';
  static const accessReads = '只留下國泰世華的刷卡通知';
  static const accessRest = '驗證碼、餘額和其他通知都不留';
  static const accessHere = '只存進你的帳本，不傳給任何人';
  static const turnOn = '去開啟';
  static const turnOff = '去關閉';
  static const stuck = '開關按不下去？';
  static const stuckHow =
      '到手機設定的「應用程式」找到${Words.appName}，按右上角 ⋮，'
      '選「允許受限制的設定」，再回來開一次';

  /// What a person may type to find the setting.
  static const accessTopics = ['自動帶入', '刷卡', '銀行通知', '通知存取權'];

  // Where a purchase was heard of.
  static const from = '來源';
  static const cathay = '國泰世華通知';
  static const otherSource = '通知';
}

/// The words a bank writes its notices in: read for, never shown.
abstract final class NoticeWords {
  /// What 國泰世華 begins the notice of a card purchase with: the phone
  /// keeps only those (`CardNotices.kt`).
  static const cathayMark = '【刷卡通知】';

  /// 國泰世華: 「【刷卡通知】金額NT$75元 卡號末四碼1234於 2026/12/20
  /// 16:53在GOOGLE*YOUTUBE MEMBER刷卡，點擊查看消費明細」.
  static const cathay =
      '^$cathayMark'
      r'\s*金額\s*NT\$\s*(\d[\d,]*)元\s*卡號末四碼(\S{4})\s*於\s*'
      r'(\d{4})/(\d{1,2})/(\d{1,2})\s+(\d{1,2}):(\d{2})\s*在\s*(.+?)\s*'
      r'刷卡(?:[，,。]|$)';
}
