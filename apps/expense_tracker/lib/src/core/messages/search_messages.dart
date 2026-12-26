import 'package:design/display/date.dart';
import 'package:design/words/words.dart';
import 'package:flutter/widgets.dart' show StringCharacters;

import 'name_messages.dart';

/// The words of 搜尋: the search over the records, the merchants, the
/// recurring items and the settings at once.
abstract final class SearchWords {
  /// The page, and the magnifier on 首頁 that opens it.
  static const title = '搜尋';

  /// What may be typed.
  static const hint = '紀錄、商家、設定';

  // The pills over what was found, each with how many. The settings and
  // the recurring items share a group, 其他結果, while all are shown.
  static const all = Words.all;
  static const records = Words.records;
  static const merchants = Words.merchant;
  static const recurring = NameWords.recurring;
  static const settings = Words.settings;
  static const others = '其他結果';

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
      : '${formatYMMM(day)} ${day.day} 日';

  // A merchant: how often and how much, already counted and written.
  static String visits(String times, String spent) => '去過 $times · 共 $spent';
  static const onlyPlanned = '只有預定的紀錄';

  /// A recurring item's next day.
  static String next(String day) => '下次 $day';

  /// Where a setting is: 設定 · 外觀與操作.
  static String inSettings(String page) => '$settings · $page';

  /// Nothing typed yet, with an example to look for ([tryOne]).
  static const nothingTyped = '店名、備註、金額、設定都找得到';
  static String tryOne(String words) => '找「$words」看看';

  /// Nothing found anywhere, with the way to start again.
  static String nothing(String words) => '找不到「${brief(words)}」\n換短一點的字試試';
  static const startAgain = '清掉重打';

  /// Nothing of the kind chosen, though elsewhere there is.
  static String nothingHere(String kind, String words, String elsewhere) =>
      '$kind裡沒有「${brief(words)}」，\n其他地方找到 $elsewhere';

  /// The words typed as a message says them back: their start, when they
  /// are long, so it stays two lines.
  static String brief(String words) => words.characters.length <= _brief
      ? words
      : '${words.characters.take(_brief)}…';
  static const _brief = 10;
  static const seeEverything = '看全部結果';

  /// An amount typed while amounts are hidden: the records are not looked
  /// through by it, as one found would tell its amount.
  static const amountsLeftOut = '金額隱藏中，不會用金額找紀錄';
  static const showAmounts = Words.showAmounts;
}
