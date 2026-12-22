import 'package:design/display/date.dart' show formatYM;
import 'package:design/words/words.dart';

/// The words of 標籤與商家.
abstract final class TagsWords {
  /// The page's name: its header, and its button on 更多 (R86-7).
  static const title = '${Words.tag}與${Words.merchant}';

  /// A tag as people write it: #旅行.
  static String tag(String name) => '#$name';

  /// Over the card of the tag used last.
  static const recent = '最近';
  static String recentSpoken(String tag) => '最近的標籤 $tag';

  /// Under the card's total: what a day came to.
  static String aDay(String money) => '每天約 $money';

  // The tags' section.
  /// The heading over a past year's tags, and over tags still to come
  /// with this year's: [year] is null for this year.
  static String tagsOf(int? year) =>
      year == null ? Words.tag : '$year 年的${Words.tag}';

  /// The way to an older year's tags, and back to a newer one's.
  static String older(int year) => '$year ›';
  static String newer(int year) => '‹ $year';
  static String showYear(int year) => '看 $year 年的標籤';

  /// The months a tag ran over, under its amount, on the page of [year]:
  /// 9 月, 8–10 月; 2025/12 起 when it began in an earlier year. A tag of
  /// another year, found by search, says which.
  static String months(DateTime from, DateTime to, {required int year}) {
    if (from.year != to.year) return '${formatYM(from)} 起';
    final one = from.month == to.month;
    if (to.year != year) {
      return one ? formatYM(to) : '${formatYM(from)}–${to.month} 月';
    }
    return one ? '${to.month} 月' : '${from.month}–${to.month} 月';
  }

  /// A heading and how many it holds, as a screen reader says it.
  static String counted(String heading, String count) => '$heading，$count';

  // The merchants' section.
  static const merchants = '常去的商家';

  /// What the bars measure: how often, or how much.
  static const byVisits = '次數';
  static const bySpending = Words.amount;

  static String each(String money) => '每次約 $money';

  /// A merchant only on 預定 entries, in place of how often (R97-3).
  static const notYet = '還沒去過';

  /// A merchant's bar as a screen reader says it, both figures whatever
  /// the bars measure.
  static String visited(
    String name,
    String times,
    String spent,
    String each,
  ) => '$name，去過 $times，共花 $spent，每次約 $each';
  static String unvisited(String name) => '$name，$notYet';

  static String showAll(int count) => '看全部 $count 家 ›';
  static String showFewer(int count) => '只看前 $count 家';

  // Search.
  static const search = '搜尋標籤和商家';
  static const closeSearch = '關閉搜尋';
  static String nothingFound(String words) => '找不到「$words」';

  // Nothing yet.
  static const noTags = '記帳時在「標籤」加上 #名稱，同一趟旅行或計畫的花費就會收在這裡';
  static const noMerchants = '記帳時填上「商家」，最常去的店就會排在這裡';
  static const nothing = '記帳時加上標籤或填上商家，\n同一趟旅行的花費和最常去的店就會收在這裡';
}
