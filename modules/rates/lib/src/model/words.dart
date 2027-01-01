/// Every word the rates module says, in one place (rule B9 for a module):
/// 匯率, a currency's line, 選國家 and the button on 更多.
library;

import 'package:core/money/amount_format.dart' show fixedDecimals;
import 'package:core/percent/percent.dart' show ratioTenths;
import 'package:design/display/amount.dart'
    show currencyName, ratioPercent, tenthsPercent;
import 'package:design/display/date.dart';
import 'package:design/words/words.dart';

import '../calc/rate_line.dart';

/// The words of 匯率.
abstract final class RateWords {
  /// The page's name.
  static const title = Words.rates;

  /// Under the button on 更多 while there are no rates of these days.
  static const invites = '換算外幣';

  // The two ends of an exchange.
  static const sum = Words.amount;
  static const swap = Words.swap;
  static String spokenSum(String name, String sum) => '$name $sum';
  static String spokenEnd(String name, String sum) => '換成$name $sum';

  /// What one unit of [name] is worth: 「1 日圓 = 0.2042」.
  static String worth(String name, double worth) {
    final scale = RateScale.of(worth);
    return '${_units(scale)} $name = ${rate(worth, scale)}';
  }

  /// On 更多: 「日圓 0.2042」.
  static String brief(String code, double worth) {
    final scale = RateScale.of(worth);
    return '${named(currencyName(code), scale)} ${rate(worth, scale)}';
  }

  /// What a rate is of where one unit goes without saying: 「日圓」,
  /// 「1,000 越南盾」.
  static String named(String name, RateScale scale) =>
      scale.units == 1 ? name : unit(name, scale);

  /// What a rate is of: 「1 日圓」, 「1,000 越南盾」.
  static String unit(String name, RateScale scale) => '${_units(scale)} $name';

  static String _units(RateScale scale) =>
      fixedDecimals(scale.units.toDouble(), 0, grouped: true);

  /// [worth], of one unit, as a rate is written.
  static String rate(double worth, RateScale scale) =>
      fixedDecimals(worth * scale.units, scale.decimals);

  /// A sum worked out, no more exact than its rate: 「4,897」, 「236.2」,
  /// 「30.26」, 「0.0013」.
  static String amount(double amount) => fixedDecimals(
    amount,
    amount >= 1000
        ? 0
        : amount >= 100
        ? 1
        : amount >= 1
        ? 2
        : 4,
    grouped: true,
  );

  /// A sum as it was typed, its zeros left off: 「1,000」, 「12.5」.
  static String typed(int hundredths) => fixedDecimals(
    hundredths / 100,
    hundredths % 100 == 0
        ? 0
        : hundredths % 10 == 0
        ? 1
        : 2,
    grouped: true,
  );

  // How far it moved.
  static const flat = '持平';
  static const overWeek = '比上週';

  /// The size of a [move]; null for one that rounds to nothing.
  static String? size(double move) {
    final tenths = ratioTenths(move).abs();
    return tenths == 0 ? null : tenthsPercent(tenths);
  }

  static String spokenMove(double move) => switch (size(move)) {
    null => '跟上週一樣',
    final size => '$overWeek${move > 0 ? Words.rise : Words.fall} $size',
  };

  /// A place's card, read out.
  static String spokenCard(String name, double? worth, double? move) => [
    worth == null ? '$name，沒有$title' : RateWords.worth(name, worth),
    if (move != null) spokenMove(move),
  ].join('，');

  /// Under the rates: what the moves are against, and whose rate of when
  /// the one looked at is; [at] for a rate of the moment.
  static String foot(DateTime day, {DateTime? at}) => [
    '漲跌$overWeek',
    at == null
        ? '${formatMd(day)} 各國央行公布的中間價'
        : '$source ${formatMd(at)} ${formatHm(at.hour, at.minute)}',
  ].join(' · ');

  /// Who gives the rates of the moment: to be named wherever they are
  /// shown (CC BY-SA; the licence and the address are in 資料與隱私).
  static const source = '即匯站';

  static const looking = '正在下載匯率';
  static const nothing = '還沒有匯率';
  static const again = Words.retry;

  // 選國家.
  static const add = Words.add;
  static const pick = '選國家';
  static const done = Words.done;
  static const search = '找國家';
  static const hint = '國家或幣別，例如日本';
  static String spokenPlace(String country, String currency) =>
      '$country，$currency';
  static String notFound(String typed) => '沒有叫「$typed」的國家';
  static const asia = '亞洲';
  static const europe = '歐洲';
  static const far = '美洲與大洋洲';

  /// The country, or the area, whose money [code] is.
  static String country(String code) => _countries[code] ?? currencyName(code);
  static const _countries = {
    'JPY': '日本',
    'KRW': '韓國',
    'CNY': '中國',
    'HKD': '香港',
    'MOP': '澳門',
    'THB': '泰國',
    'VND': '越南',
    'SGD': '新加坡',
    'MYR': '馬來西亞',
    'IDR': '印尼',
    'PHP': '菲律賓',
    'INR': '印度',
    'EUR': '歐元區',
    'GBP': '英國',
    'CHF': '瑞士',
    'CZK': '捷克',
    'SEK': '瑞典',
    'NOK': '挪威',
    'DKK': '丹麥',
    'PLN': '波蘭',
    'TRY': '土耳其',
    'USD': '美國',
    'CAD': '加拿大',
    'MXN': '墨西哥',
    'AUD': '澳洲',
    'NZD': '紐西蘭',
  };
}

/// The words of a currency's line over time.
abstract final class RateLineWords {
  static const title = Words.trend;

  /// The spans to pick, and what each is over the line.
  static String span(RateSpan span) => switch (span) {
    RateSpan.month => Words.range1Month,
    RateSpan.quarter => Words.range3Months,
    RateSpan.halfYear => Words.range6Months,
    RateSpan.year => Words.range1Year,
  };
  static String past(RateSpan span) => switch (span) {
    RateSpan.month => '近一個月',
    RateSpan.quarter => '近三個月',
    RateSpan.halfYear => '近半年',
    RateSpan.year => '近一年',
  };

  /// [placed], a rate as the chart places it (`RateScale.placed`): as a
  /// rate is written, or with the decimals round ones [step] apart need.
  static String written(int placed, RateScale scale, {int? step}) =>
      fixedDecimals(
        scale.written(placed),
        step == null ? scale.decimals : scale.decimalsOf(step),
      );

  /// How far the rate moved over a span: 「+1.4%」.
  static String move(double move) => ratioPercent(move);

  /// A day's rate against the last: [move] is how far it was from it.
  static String toNow(double move) => switch (RateWords.size(move)) {
    null => '跟現在一樣',
    final size => '比現在${move < 0 ? '便宜' : '貴'} $size',
  };

  /// The line as a screen reader says it.
  static String spoken({
    required RateSpan span,
    required String from,
    required String to,
    required String move,
    required String high,
    required String low,
  }) => '$title，${past(span)}，從 $from 到 $to，$move，最高 $high，最低 $low';

  static const looking = '讀取$title…';
  static const nothing = '現在讀不到$title';

  /// Under a line of an earlier time, whose last day is [day].
  static String old(DateTime day) => '沒有連上，$title到 ${formatMd(day)}';
}
