/// Every word the goals module says, in one place (rule B9 for a
/// module): its button on 更多, 存錢目標, a goal's page and its form.
library;

import 'package:design/display/amount.dart' show CountUnit, countOf;
import 'package:design/words/status_words.dart';
import 'package:design/words/words.dart';

/// The words of 存錢目標's button on 更多, its pages and its form.
abstract final class GoalWords {
  /// The page's name.
  static const title = Words.savingsGoals;

  // The button on 更多.
  static const notSet = Words.notSet;
  static String stillThisMonth(int month, String amount) =>
      '$month 月還差 $amount';
  static String count(int goals) => '$goals 個目標';
  static const monthDone = '這個月存夠了';

  // The page.
  static const add = '新增目標';
  static const none = '想買什麼、要存多少，每個月該存的會幫你算好';
  static String monthNeeds(int month) => '$month 月要存';
  static const heldInAll = '目標裡一共';
  static String heldIs(String amount) => '$heldInAll $amount';
  static String putSoFar(String amount) => '已撥 $amount';
  static String stillToPut(String amount) => '還差 $amount';
  static String putThisMonth(int month, String amount) => '$month 月存了 $amount';
  static String putBesides(String amount) => '另外多存了 $amount';
  static const putAll = '一次撥入';
  static String overHeld(String amount) => '比帳戶裡的錢多 $amount，看看是不是有的已經花掉了';
  static const finished = '已完成';
  static String finishedSum(String amount) => '一共存到 $amount';
  static String took(int months) => '花 $months 個月';
  static const apart = '只是分開記，帳戶餘額不變';

  // A goal's figures.
  static String ofTarget(String target) => ' / $target';
  static String percent(int percent) => '$percent%';
  static String monthsLeft(int months) =>
      months == 1 ? '這個月到期' : '還有 $months 個月';
  static String dueBy(String month) => '$month底前';

  /// The same with the month as 2027/3, beside a pill.
  static String dueShort(String month) => '$month 底前';
  static String wasDue(String month) => '原定$month';
  static String needsMonthly(String amount) => '每月要 $amount';
  static const separator = ' · ';
  static String reachedIn(String month) => '$month存到';
  static String endedIn(String month) => '$month結束';
  static String spokenSaved(String saved, String target) =>
      '已存 $saved，目標 $target';

  // A goal's page.
  static const left = '還差';
  static const monthly = '每月要';
  static const averageHead = '最近平均';
  static const thisMonth = '本月已存';
  static String behindBy(String behind, String amount) => '$behind $amount';
  static const marks = Words.milestones;
  static const start = '開始';
  static const now = '現在';
  static String mark(int percent, String level) => '$percent%$separator$level';
  static String spokenReachedOn(String day) => '$day 存到';
  static const fromStart = '開始時就有';
  static String spokenPlanned(String month) => '計畫 $month';
  static String late(String month) => '晚了，原定 $month';
  static String estimate(String month, int late) =>
      late > 0 ? '約$month存到，晚 $late 個月' : '約$month存到';
  static String noPace(int months) => '最近 $months 個月沒有存，算不出什麼時候存到';

  static const gone = '這個目標已經刪除';

  // Putting in and taking out.
  static String monthStill(int month, String amount) => '$month 月還要撥 $amount';
  static String monthEnough(int month) => '$month 月存夠了';
  static const asYouLike = '想存多少都可以';
  static const already = '已經存到了';
  static const alreadyHint = '錢花掉以後按「結束」，這個目標就收進已完成';
  static const put = '撥入';
  static const otherAmount = '改金額';
  static const takeOut = '拿出來';
  static String howMuchIn(String name) => '撥入「$name」';
  static String howMuchOut(String name) => '從「$name」拿出來';
  static String didPut(String name, String amount) => '已撥 $amount 到「$name」';
  static String didPutAll(int goals, String amount) =>
      '已撥 $amount 到 $goals 個目標';
  static String didTakeOut(String name, String amount) => '已從「$name」拿出 $amount';
  static const history = '撥入紀錄';
  static String showAll(int count) =>
      '看全部 ${countOf(count, CountUnit.entries)}';
  static const opening = '開始時已有';
  static String removePutOf(String day, String amount) => '刪除 $day $amount';
  static const didRemovePut = '已刪除這一筆';

  // The menu.
  static const end = '結束';
  static const runAgain = '再開始存';
  static String didEnd(String name) => '已結束「$name」';
  static String didRunAgain(String name) => '「$name」再開始存';

  // The form.
  static const editTitle = '編輯目標';
  static const name = '名稱';
  static const nameHint = '點這裡取個名字';
  static const changeIcon = '換圖示';
  static String icon(String name) => '圖示：$name';
  static const target = '目標金額';
  static const when = '什麼時候要';
  static String inMonths(int months) => switch (months) {
    6 => '半年',
    12 => '1 年',
    24 => '2 年',
    _ => '$months 個月',
  };
  static const openEnded = StatusWords.openEnded;
  static const alreadyHave = '已經有的';

  /// The icons a goal may take, each with the name a screen reader says.
  static const icons = [
    ('piggy', '存錢筒'),
    ('plane', '飛機'),
    ('suitcase', '行李箱'),
    ('home', '家'),
    ('sofa', '沙發'),
    ('car', '汽車'),
    ('scooter', '機車'),
    ('laptop', '筆電'),
    ('phone', '手機'),
    ('camera', '相機'),
    ('game', '遊戲'),
    ('gift', '禮物'),
    ('jewel', '戒指'),
    ('heart', '愛心'),
    ('baby', '奶瓶'),
    ('school', '學士帽'),
    ('pet', '寵物'),
    ('health', '健康'),
    ('shield', '保險'),
    ('umbrella', '雨傘'),
    ('star', '星星'),
    ('flag', '旗子'),
  ];
}
