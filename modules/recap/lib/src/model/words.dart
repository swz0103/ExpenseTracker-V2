/// Every word the recap module says, in one place (rule B9 for a module):
/// its row on 首頁 and its cards.
library;

import 'package:design/words/words.dart';

/// The words of 月結回顧.
abstract final class RecapWords {
  /// The page's name: 9 月回顧.
  static String title(int month) => '$month 月回顧';

  /// What it holds, under its name on 首頁, and the cross that puts it
  /// away there.
  static const entry = '存下多少、錢花在哪裡，用幾張圖看完';
  static const close = '收起這個月的回顧';

  // Around the cards.
  static const savePicture = Words.savePicture;
  static const pictureSaved = Words.pictureSaved;
  static const pictureNotSaved = Words.pictureNotSaved;
  static const hideAmounts = Words.hideAmounts;
  static const showAmounts = Words.showAmounts;
  static const nextCard = '下一張';
  static const previousCard = '上一張';
  static String place(int at, int of) => '第 $at 張，共 $of 張';
  static const nothing = '這個月還沒有紀錄可以回顧';

  /// The file a card is named as: 記帳本-2026-09-存下多少.png.
  static String pictureName(String month, String card) =>
      '${Words.appName}-$month-$card.png';

  // 存下多少.
  static const saved = '存下多少';
  static String left(int month) => '$month 月存下';
  static String overspent(int month) => '$month 月多花了';
  static String flow(String income, String expense) =>
      '${Words.income} $income · ${Words.expense} $expense';
  static const ofIncome = '收入的';
  static const noIncome = '這個月沒有收入';
  static String lastMonth(String share) => '上月 $share';
  static String daysKept(int days, int of) => '記了 $days / $of 天';

  // 最多花在.
  static const most = '最多花在';
  static const lunch = '午餐';
  static String lunches(int count) => '大約 $count 頓午餐';
  static String lunchEach(String amount) => '這個月的午餐平均一頓 $amount';
  static String eachBowlIs(int lunches) => '一碗代表 $lunches 頓';
  static String ofHundred(int part) => '每花 100 元，有 $part 元在這裡';
  static const next = '接著是';

  // 最常去.
  static const often = Words.mostVisited;
  static String times(int count) => '$count 次';
  static const spentThere = '共花';
  static const eachVisit = '每次約';
  static const habit = '常在';
  static const weekends = '週末';
  static const weekdays = '平日';
  static const anyDay = '平日和週末';
  static String moreStamps(int count) => '還有 $count 次';

  // 跟上月比.
  static const versus = '跟上月比';
  static const spentLess = '少花了';
  static const spentMore = '多花了';
  static const spentSame = '花得一樣多';
  static const less = '省下來的';
  static const more = '多花的';
  static const nothingLess = '沒有比上月省的';
  static const nothingMore = '沒有比上月多花的';
  static String otherKinds(int count) => '其他 $count 類';
  static String once(String what, String amount) => '$what 一次 $amount';

  /// The sum that takes last month to this, each term on its own so a
  /// line breaks only between them.
  static List<String> sum(
    String before,
    String less,
    String more,
    String now,
  ) => ['上月 $before', '− 省下 $less', '＋ 多花 $more', '＝ 這月 $now'];
  static String spokenSum(
    String before,
    String less,
    String more,
    String now,
  ) => '上月 $before，省下 $less，多花 $more，這月 $now';

  // 存錢目標.
  static const goals = Words.savingsGoals;
  static String goalAt(int percent) => '走到 $percent%';
  static const goalDone = '存到了';
  static String goalPut(int month, String amount) => '$month 月存了 $amount';
  static String goalTaken(int month, String amount) => '$month 月拿出 $amount';
  static String goalNoPut(int month) => '$month 月沒有存進去';
  static String monthsMore(int months) => '照這個速度，再 $months 個月就到';
  static String monthly(String amount) => '想準時到，每月要存 $amount';
  static const goalLate = '過了期限，還沒存到';
  static String savedOf(String saved, String target) => '$saved / $target';
  static String spokenSaved(String saved, String target) =>
      '已存 $saved，目標 $target';
  static const others = '其他目標';

  /// What is told on one line.
  static String together(List<String> parts) => parts.join(' · ');
}
