/// Every word the lottery module says, in one place (rule B9 for a
/// module): its button on 更多, 發票對獎 and the form of its numbers.
library;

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
  static String periodName(DrawPeriod period) =>
      formatYMMMs(period.first.asUtcMidnight, period.second.asUtcMidnight);
  static String spokenPeriod(DrawPeriod period) =>
      '${formatYMMM(period.first.asUtcMidnight)}到 ${period.second.month} 月';
  static const previous = Words.previousPeriod;
  static const next = Words.nextPeriod;

  /// Several facts on one line.
  static String line(Iterable<String> facts) => facts.join(' · ');

  // The draw to come.
  static String nextDraw(DrawPeriod period) => '$next ${months(period)}';
  static String inDays(int days) =>
      days == 0 ? Words.today : '${StatusWords.daysLeft} $days 天';
  static String collected(int invoices, String amount) =>
      '已收集 $invoices 張 · 共 $amount';
  static const noneYet = '還沒有發票';
  static const from = '掃發票和匯入的都算，手動記的沒有號碼';

  // What came of a period.
  static String wonIn(DrawPeriod period) => '${months(period)}中了';
  static String noWin(DrawPeriod period) => '${months(period)}沒中';
  static String wins(int count) => '$count 張中獎';
  static String checked(int count) => '對完 $count 張';
  static String claimFrom(DateTime day) => '${formatMd(day)} 開始領';
  static String claimUntil(DateTime day) => '領到 ${formatMd(day)}';
  static const lastDay = '今天是最後一天';
  static const over = '已經過了領獎期限';
  static String waits(DrawPeriod period) => '${months(period)}還沒開獎';
  static const noInvoices = '這一期沒有發票';

  // The numbers not here yet.
  static const noNumbers = '還沒有中獎號碼';
  static const outToday = '今天下午開獎，財政部公布後就會自動對';
  static const looking = '正在下載中獎號碼';
  static const notListed = '財政部的檔案裡沒有這一期，可以自己輸入';
  static const download = '重新下載';
  static const typeIn = '自己輸入';

  // The invoices.
  static const winners = '中獎的發票';
  static String others(int count) => '其他 $count 張沒中';
  static String collectedHead(int count) => '這一期的 $count 張';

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
  static const claimWhen = '什麼時候領';
  static const paperHead = '紙本發票';
  static const carrierHead = '載具發票';
  static const taxHead = '所得稅';
  static const severalHead = '同時中好幾個獎';
  static String claimWindow(DateTime from, DateTime until) =>
      '${formatYMd(from)} 到 ${formatYMd(until)}，過了就不能領';
  static const paper =
      '帶身分證和中獎的發票，到超商、全聯、美廉社、第一銀行、彰化銀行、'
      '信用合作社或農漁會信用部領；金額大的先問櫃台能不能領';
  static const carrier = '在「統一發票兌獎」App 設好領獎帳戶，中獎會直接匯入';
  static const tax = '三獎以上會先扣 20%';
  static const onlyOne = '一張發票只能領最大的那個';
  static const cloudApart =
      '載具發票另外抽的「雲端發票專屬獎」號碼太多，這裡沒有對，'
      '要到「統一發票兌獎」App 查';

  // The numbers.
  static const numbers = '中獎號碼';
  static const official = '財政部公布的號碼';
  static const typedNote = '自己輸入的號碼，下載到財政部的就會換掉';
  static const lowerPrizes = '二獎到六獎：和頭獎末 7 到末 3 碼一樣';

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
