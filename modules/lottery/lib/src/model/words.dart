/// Every word the lottery module says, in one place (rule B9 for a
/// module): its button on 更多, 發票對獎 and the form of its numbers.
library;

import 'package:design/display/amount.dart' show CountUnit, countOf;
import 'package:design/display/date.dart';
import 'package:design/words/status_words.dart';
import 'package:design/words/words.dart';

import '../calc/draw_period.dart';
import '../calc/winning_numbers.dart';

/// The words of 發票對獎.
abstract final class LotteryWords {
  /// The page's name.
  static const title = '發票對獎';

  // The button on 更多.
  static String drawsOn(DateTime day) => '${formatMd(day)} 開獎';
  static String wonSum(String amount) => '中了 $amount';

  // The period.
  static String months(DrawPeriod period) =>
      '${period.first.month}–${period.second.month} 月';
  static String spokenPeriod(DrawPeriod period) =>
      '${formatYMMM(period.first.asUtcMidnight)}到 ${period.second.month} 月';

  /// 「9–10 月」, its year said beside it.
  static String monthsOf(DrawPeriod period) =>
      formatMMMs(period.first.month, period.second.month);
  static const pickPeriod = '選期別';
  static const backToDrawn = '回最新一期';
  static const previous = Words.previousPeriod;
  static const next = Words.nextPeriod;

  /// Several facts on one line.
  static String line(Iterable<String> facts) => facts.join(' · ');

  // The draw to come.
  static String inDays(int days) =>
      days == 0 ? Words.today : '${StatusWords.daysLeft} $days 天';
  static String sheets(int invoices) => '$invoices 張';
  static const from = '掃過或匯入的才會對';

  // What came of a period.
  static const noWin = '沒中';
  static String wins(int count) => '${countOf(count, CountUnit.sheets)}中獎';
  static String claimFrom(DateTime day) => '${formatMd(day)} 開始領';
  static String claimUntil(DateTime day) => '領到 ${formatMd(day)}';
  static const lastDay = '今天是最後一天';
  static const over = '已經過了領獎期限';
  static const waits = '還沒開獎';
  static const noInvoices = '這一期沒有發票';

  // The numbers not here yet.
  static const noNumbers = '還沒有中獎號碼';
  static const outToday = '今天下午開獎，財政部公布後就會自動對';
  static const looking = '正在下載中獎號碼';
  static const notListed = '財政部的檔案沒有這一期';
  static const download = '重新下載';
  static const typeIn = '自己輸入';

  // The invoices.
  static String others(int count) => '沒中的 ${countOf(count, CountUnit.sheets)}';
  static String collectedHead(int count) =>
      '這期的 ${countOf(count, CountUnit.sheets)}';

  /// How a winning number is read: which of its digits are the same.
  static String spokenWin(String number, Prize prize) => prize.digits == 8
      ? '$number，${prizeName(prize)}，號碼全部一樣'
      : '$number，${prizeName(prize)}，末 ${prize.digits} 碼一樣';

  static String prizeName(Prize prize) => switch (prize) {
    Prize.special => special,
    Prize.grand => grand,
    Prize.first => first,
    Prize.second => '二獎',
    Prize.third => '三獎',
    Prize.fourth => '四獎',
    Prize.fifth => '五獎',
    Prize.sixth => '六獎',
  };
  static const special = FeedWords.special;
  static const grand = FeedWords.grand;
  static const first = FeedWords.first;

  // How to claim.
  static const howTo = '怎麼領';
  static const paperHead = '紙本發票';
  static const carrierHead = '載具發票';
  static const taxHead = '所得稅';
  static const stampHead = '印花稅';
  static const _bring = '帶發票和身分證到';
  static const paper = '$_bring超商、全聯、第一銀行或農漁會';

  /// With a prize no shop pays ([Prize.isPaidInShops]): the two banks that
  /// pay every prize at every branch.
  static const paperLarge = '$_bring第一銀行或彰化銀行，超商、全聯只兌五獎和六獎';
  static const carrier = '在「統一發票兌獎」App 設好帳戶，自動匯入';
  static const tax = '三獎以上會先扣 20%';
  static const stamp = '五獎以上要付 0.4%，在「統一發票兌獎」App 設好帳戶就不用';
  static const cloudApart = '雲端專屬獎請到「統一發票兌獎」App 查';

  // The numbers.
  static const numbers = '中獎號碼';
  static const typedNote = '自己輸入的，之後會換成財政部的';
  static const lowerPrizes = '二獎到六獎：頭獎末 7～3 碼';

  // The form.
  static String formTitle(DrawPeriod period) => '${months(period)}$numbers';
  static String firstOf(int place) => '$first $place';
  static const digitsHint = '8 個數字';
  static const eightDigits = '每個號碼都是 $digitsHint';
}

/// What the ministry's file is read by: its own words, which the page
/// calls the prizes by as well ([LotteryWords.special]).
abstract final class FeedWords {
  static const special = '特別獎';
  static const grand = '特獎';
  static const first = '頭獎';

  /// The two months an item is about, the year as the Republic of China
  /// counts it: 「115年 09~10月」.
  static const months = r'(\d{2,3})年\s*(\d{2})\s*[~-]\s*(\d{2})月';
}
