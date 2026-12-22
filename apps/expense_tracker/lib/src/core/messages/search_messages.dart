import 'package:design/display/date.dart';
import 'package:design/words/words.dart';

import 'settings_messages.dart';

/// The words of 搜尋: the search over the records, the merchants, the
/// recurring items and the settings at once.
abstract final class SearchWords {
  /// The page, and the magnifier on 首頁 that opens it.
  static const title = '搜尋';

  /// What may be typed.
  static const hint = '找紀錄、商家、設定';

  // The pills over what was found, each with how many. The settings and
  // the recurring items share a group, 其他, while all are shown.
  static const all = Words.all;
  static const records = Words.records;
  static const merchants = Words.merchant;
  static const recurring = '固定收支';
  static const settings = Words.settings;
  static const others = Words.other;

  /// A pill: 紀錄 12; past [_most], 紀錄 999+, so the row keeps still.
  static String pill(String kind, int count) =>
      '$kind ${count > _most ? '$_most+' : count}';
  static const _most = 999;

  /// Said by a screen reader once a search is done.
  static String found(String count) => '找到 $count';

  // The way to the rest of a group; the page shows only its first few.
  static const seeAll = '看全部 ›';
  static const seeAllRecords = '到紀錄頁看全部找到的紀錄';
  static const seeAllMerchants = '看全部找到的商家';

  /// Over every record found, where they are all listed already: 紀錄 has
  /// the filters and the sums.
  static const inRecords = '到紀錄頁看 ›';

  /// The day over the records of it, as a screen reader says it, with its
  /// year when it is not this year.
  static String day(DateTime day, {required DateTime today}) =>
      day.year == today.year
      ? formatMMMEd(day)
      : '${day.year} 年 ${formatMMMEd(day)}';

  // A merchant: how often and how much, already counted and written.
  static String visits(String times, String spent) => '去過 $times · 共 $spent';
  static const onlyPlanned = '只有預定的紀錄';

  /// A recurring item's next day.
  static String next(String day) => '下次 $day';

  /// Where a setting is: 設定 · 外觀與操作.
  static String inSettings(String page) => '$settings · $page';

  /// Nothing typed yet, with an example to look for ([tryOne]).
  static const nothingTyped = '還沒輸入要找的字。\n打店名、備註、金額或設定名稱，一次全部找';
  static String tryOne(String words) => '找「$words」看看';

  /// Nothing found anywhere, with the way to start again.
  static String nothing(String words) => '紀錄、商家、固定收支和設定裡\n都沒有「$words」，換短一點的字試試';
  static const startAgain = '清掉重打';

  /// Nothing of the kind chosen, though elsewhere there is.
  static String nothingHere(String kind, String words, String elsewhere) =>
      '$kind裡沒有「$words」，\n其他地方找到 $elsewhere';
  static const seeEverything = '看全部結果';

  /// An amount typed while amounts are hidden: the records are not looked
  /// through by it, as one found would tell its amount.
  static const amountsLeftOut = '金額隱藏中，不會用金額找紀錄';
  static const showAmounts = '顯示金額';

  static const clear = SettingsWords.clearSearch;
}
