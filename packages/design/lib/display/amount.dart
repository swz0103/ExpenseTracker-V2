/// How every amount, count, price and percentage is written for people,
/// and how an amount is read out. The only place that turns a number into
/// what the user sees; the figures themselves come from
/// `package:core/money` and `package:core/percent`.
library;

import 'package:core/foundation_values.dart' show Currency;
import 'package:core/fx/fixed_point.dart' show rateScale;
import 'package:core/money/amount_format.dart' hide groupDigits;
import 'package:core/money/amount_format.dart' as plain show groupDigits;
import 'package:core/percent/percent.dart';

import '../words/words.dart';

export 'package:core/percent/percent.dart' show divideRounded, isOver, percent;

/// The minus every figure shown is written with: the true minus sign
/// (U+2212), as wide as `+` and the digits, never the hyphen `-` a
/// field takes. A screen reader reads the amount from [spokenAmount],
/// in words (負, 支出), not this sign.
const minusSign = '\u2212';

/// [text], figures as `package:core` writes them, with its leading `-`
/// written as [minusSign].
String _shown(String text) =>
    text.startsWith('-') ? '$minusSign${text.substring(1)}' : text;

/// `1234567` → `1,234,567`; a negative with the true minus: `−1,200`.
String groupDigits(int value) => _shown(plain.groupDigits(value));

/// The home currency, whose amounts are written without a code.
const _home = Currency.ntd;

/// What a currency is called beside its figures: NT\$ for New Taiwan
/// dollars, the code for the others, such as `USD`.
String currencyLabel(String currency) => currency == _home ? r'NT$' : currency;

/// What a currency is called aloud: 美元 for USD. The code itself for one
/// the app does not name.
String currencyName(String currency) => _names[currency] ?? currency;

/// The name of each of [Currency.supported], in its order; then of those
/// only 匯率 shows, which no account is kept in.
const _names = {
  Currency.ntd: '新台幣',
  'USD': '美元',
  'JPY': '日圓',
  'EUR': '歐元',
  'CNY': '人民幣',
  'HKD': '港幣',
  'KRW': '韓圓',
  'GBP': '英鎊',
  'AUD': '澳幣',
  'CAD': '加幣',
  'SGD': '新加坡幣',
  'CHF': '瑞士法郎',
  'NZD': '紐西蘭幣',
  'THB': '泰銖',
  'MOP': '澳門幣',
  'VND': '越南盾',
  'MYR': '馬來幣',
  'IDR': '印尼盾',
  'PHP': '菲律賓披索',
  'INR': '印度盧比',
  'CZK': '捷克克朗',
  'SEK': '瑞典克朗',
  'NOK': '挪威克朗',
  'DKK': '丹麥克朗',
  'PLN': '波蘭幣',
  'TRY': '土耳其里拉',
  'MXN': '墨西哥披索',
};

/// [minor] units of [currency] as typed into a field, without grouping:
/// `1234.50` for 123450 US cents, `300` for 300 NT\$.
String plainIn(int minor, String currency) =>
    figures(minor, Currency.scaleOf(currency), grouped: false);

/// [minor] units of [currency] as figures only, grouped and with its
/// decimals but without its code, for a place that shows the currency
/// beside them: `1,234.50` for 123450 US cents, `−0.05` for -5.
String figuresIn(int minor, String currency) =>
    _shown(figures(minor, Currency.scaleOf(currency)));

/// [minor] units of [currency] as people write them: NT\$ as [groupDigits],
/// others with their code and decimals, such as `USD 1,234.50`; below
/// zero with [minusSign]: `−300`, `USD −3.00`.
String amountIn(int minor, String currency) => currency == _home
    ? groupDigits(minor)
    : '$currency ${figuresIn(minor, currency)}';

/// [minor] units with [scale] decimals as the amount keys write them,
/// to go on typing: `1200` NT\$, `12` for 1200 US cents, `12.50` for 1250.
String keyedAmount(int minor, int scale) {
  final text = figures(minor, scale, grouped: false);
  final zeros = '.${'0' * scale}';
  return scale > 0 && text.endsWith(zeros)
      ? text.substring(0, text.length - zeros.length)
      : text;
}

/// A sum on the amount keys as it comes to, [minor] units with [scale]
/// decimals: grouped whole units (`1,234`), or as typed with decimals
/// (`1234.50`, `12`); below zero with [minusSign].
String keyedResult(int minor, int scale) =>
    scale == 0 ? groupDigits(minor) : _shown(keyedAmount(minor, scale));

/// `1200` → `+1,200`, `-80` → `−80` (a true minus sign), `0` → `0`.
String signed(int value) => value > 0
    ? '+${groupDigits(value)}'
    : value < 0
    ? '$minusSign${groupDigits(-value)}'
    : '0';

/// An amount written with the sign of its direction: spending `−200`.
String spent(int value) => '$minusSign${groupDigits(value)}';

/// Axis labels in 萬 with one decimal: `52000` → `5.2`, `-52000` →
/// `−5.2`.
String tenThousands(int value) =>
    _shown(figures(divideRounded(value, 1000), 1, grouped: false));

/// Short amounts: `8500` → `8,500`, `125000` → `12.5萬`.
String shortAmount(int value) {
  if (value.abs() < 100000) return groupDigits(value);
  final text = tenThousands(value);
  return '${text.endsWith('.0') ? text.substring(0, text.length - 2) : text}萬';
}

/// An estimate, written after 約: `約 1,200`, `約 3 個月`. Every figure
/// that is worked out rather than known is written this way.
String about(String figure) => '${Words.about} $figure';

/// What a count is counted in.
enum CountUnit {
  /// Records: 8,177 筆.
  entries('筆'),

  /// Shares: 21,000 股.
  shares('股'),

  /// Days: 1,780 天.
  days('天'),

  /// Instalments or months of a loan: 12 期.
  periods('期'),

  /// Stocks held: 3 檔.
  stocks('檔'),

  /// Things counted as such: 5 個.
  pieces('個'),

  /// Items of a list: 2 項.
  items('項'),

  /// Times: 4 次.
  times('次'),

  /// People: 2 人.
  people('人'),

  /// Notifications or messages: 1 則.
  notes('則'),

  /// Hours: 1 小時.
  hours('小時'),

  /// Months: 14 個月.
  months('個月'),

  /// Shops: 32 家.
  shops('家'),

  /// Receipts: 6 張.
  sheets('張'),

  /// Lines of a file: 1,204 行.
  lines('行');

  const CountUnit(this.word);

  final String word;
}

/// A count with its unit, grouped: `8,177 筆`, `21,000 股`, `1,780 天`.
/// Every count, share number and number of days is written this way.
String countOf(int count, CountUnit unit) =>
    '${groupDigits(count)} ${unit.word}';

/// A share price with up to two decimals, trailing zeros trimmed and
/// grouped: `128.5`, `1,045`, `23.45`. Never rounds away a real tick.
String stockPrice(double price) => _shown(trimmedDecimals(price, 2));

/// A file's size in MiB to one decimal, as 1.5 MB; in KiB when that would
/// say 0.0 MB (A56, G26).
String fileSize(int bytes) => bytes >= 1024 * 1024 / 10
    ? '${fixedDecimals(bytes / (1024 * 1024), 1)} MB'
    : '${(bytes / 1024).ceil()} KB';

/// A price on a chart's axis, a tick rather than a close: one decimal
/// under 100 (`23.5`), whole above (`129`).
String priceTick(double price) =>
    _shown(fixedDecimals(price, price < 100 ? 1 : 0));

/// A count on a chart's axis: `850`, `1.5k` for 1,500.
String countTick(int count) => count >= 1000
    ? '${figures(divideRounded(count, 100), 1, grouped: false)}k'
    : '$count';

/// An exchange rate as quoted, to the steps a rate is kept in
/// ([rateScale]), trailing zeros trimmed and not grouped: `32` for 32.0,
/// `32.155`, `0.2105` (D118). Every rate shown is written by it.
String exchangeRate(double rate) =>
    trimmedDecimals(rate, _rateDecimals, grouped: false);

/// The decimals of a step of [rateScale]: 6 for 1/1,000,000.
final _rateDecimals = '$rateScale'.length - 1;

/// A share price as typed into a field: `128.5`, `194.35`, `600`.
String plainPrice(double price) => trimmedDecimals(price, 2, grouped: false);

/// A change of a share price with exactly two decimals and no sign:
/// `0.50`, `12.00`.
String priceMove(double move) => fixedDecimals(move.abs(), 2, grouped: true);

/// A percent in tenths (from `percentTenths`) with one decimal and a `%`:
/// `12.5%`, `−0.9%`; with [sign], `+12.5%` for a rise.
String tenthsPercent(int tenths, {bool sign = false}) =>
    '${sign && tenths > 0 ? '+' : ''}${_shown(figures(tenths, 1))}%';

/// [part] of [whole] as a signed percentage with one decimal: `+12.5%`,
/// `−4.0%`; `0%` when [whole] is 0.
String percentOf(int part, int whole) =>
    whole == 0 ? '0%' : tenthsPercent(percentTenths(part, whole), sign: true);

/// [part] of [whole] as a percentage with one decimal and no sign, its
/// size alone: `0.8%` for a fall of 800 in 100,000 as for a rise, for a
/// line whose words say the direction (R136-1); `0.0%` when [whole] is
/// 0, as for no change, with the one decimal of every other (R140-6).
String percentSize(int part, int whole) =>
    tenthsPercent(whole == 0 ? 0 : percentTenths(part.abs(), whole).abs());

/// A ratio held as a double (0.125 for 12.5%) as a signed percentage
/// with one decimal: `+12.5%`.
String ratioPercent(double ratio) =>
    tenthsPercent(ratioTenths(ratio), sign: true);

/// A rate in millionths as a percent, trailing zeros dropped: 1425 as
/// `0.1425%`, 3000 as `0.3%`.
String perMillionPercent(int perMillion) =>
    '${_shown(trimmedDecimals(perMillion / _millionthsPerPercent, 4))}%';

/// Millionths in a percent: 10,000.
const _millionthsPerPercent = 10000;

/// [part] of [whole] as a whole percent: `33%`. `0%` when [whole] is 0.
String wholePercent(int part, int whole) =>
    '${_shown('${percent(part, whole)}')}%';

/// A ratio held as a double (0.125 for 12.5%) as a whole percent: `13%`.
String ratioWholePercent(double ratio) =>
    '${_shown('${roundHalfAwayFromZero(ratio * 100, 0)}')}%';

/// What an amount says by its sign, for reading it out.
enum AmountSense {
  /// Money out, written `−200`: read 支出.
  spending,

  /// Money in, written `+200`: read 收入.
  income,

  /// Spending given back, written `+200` as income is: read 退款, as it
  /// gives back what was spent rather than bringing income (D9).
  refund,

  /// A rise or a fall, written `+200` or `−200`: read 正 or 負.
  signed,

  /// A market's move, written `▲ 漲 200` or `▼ 跌 200`: read 漲 or 跌.
  /// Red for a rise as on Taiwan's exchanges, so the arrow and the word
  /// tell it from spending's red (D165, UX-09).
  market,

  /// A gain or a loss on stocks, written `+200` or `−200`: read 賺 or 賠
  /// (UX-06).
  gain,

  /// An amount with no direction, such as a balance or a transfer: read
  /// as it is, 負 only when below zero.
  plain,
}

/// What a screen reader says in place of a figure while amounts are
/// hidden: of an amount ([spokenAmount]), or of a number of shares
/// (`Shown.spokenShares`).
const hiddenSpoken = '金額已隱藏';

/// What a screen reader says for an amount: the direction in words and
/// the size with its currency, never a sign character. `支出 1,844 元`,
/// `收入 25,000 元`, `退款 300 元`, `美元 12.50`, `負 300 元`; `支出 金額已隱藏`
/// while amounts are hidden, and only [hiddenSpoken] for an amount whose
/// direction is its sign ([AmountSense.signed], [AmountSense.plain],
/// [AmountSense.market], [AmountSense.gain]): the
/// dots shown hide whether a gain is one, so the words do too. [minor]
/// keeps its sign; for [AmountSense.spending], [AmountSense.income] and
/// [AmountSense.refund] only its size counts.
String spokenAmount(
  int minor, {
  String currency = _home,
  AmountSense sense = AmountSense.plain,
  bool hidden = false,
}) {
  final direction = switch (sense) {
    AmountSense.spending => Words.expense,
    AmountSense.income => Words.income,
    AmountSense.refund => Words.refund,
    AmountSense.signed ||
    AmountSense.plain ||
    AmountSense.market ||
    AmountSense.gain when hidden => '',
    AmountSense.market when minor > 0 => Words.rise,
    AmountSense.market when minor < 0 => Words.fall,
    AmountSense.gain when minor > 0 => Words.earned,
    AmountSense.gain when minor < 0 => Words.lost,
    AmountSense.market || AmountSense.gain => '',
    AmountSense.signed when minor > 0 => '正',
    AmountSense.signed || AmountSense.plain when minor < 0 => '負',
    _ => '',
  };
  final size = hidden
      ? hiddenSpoken
      : currency == _home
      ? '${groupDigits(minor.abs())} 元'
      : '${currencyName(currency)} ${figuresIn(minor.abs(), currency)}';
  return direction.isEmpty ? size : '$direction $size';
}

/// [shown], a line with [minor] written in it as [shownAmount] writes it,
/// as a screen reader should say it: the amount in words in its place.
/// `已實現 +1,200` → `已實現 正 1,200 元`. [shown] itself when it does not
/// hold the amount.
String readOut(
  String shown,
  int minor, {
  String currency = _home,
  AmountSense sense = AmountSense.signed,
  bool hidden = false,
}) {
  final written = shownAmount(
    minor,
    currency: currency,
    sense: sense,
    hidden: hidden,
  );
  final spoken = spokenAmount(
    minor,
    currency: currency,
    sense: sense,
    hidden: hidden,
  );
  // A market's move written with its sign alone (`今天 +800`) is read
  // 漲 or 跌 all the same.
  if (sense == AmountSense.market && !shown.contains(written)) {
    final signedForm = shownAmount(
      minor,
      currency: currency,
      sense: AmountSense.signed,
      hidden: hidden,
    );
    return shown.replaceFirst(signedForm, spoken);
  }
  return shown.replaceFirst(written, spoken);
}

/// A market's move where there is no room for its word: `▲ 800`,
/// `▼ 130`, `0`; read it as [AmountSense.market] (D165, UX-09). The
/// space after the arrow does not break (U+00A0): an arrow alone at the
/// end of a line, its figure on the next, read as two (review 143 MED-2).
String marketMove(int minor, {String currency = _home}) {
  final size = amountIn(minor.abs(), currency);
  return minor > 0
      ? '▲\u00A0$size'
      : minor < 0
      ? '▼\u00A0$size'
      : size;
}

/// An amount as it is written beside [spokenAmount]: `−1,844`, `+25,000`,
/// `USD 12.50`, `−USD 3.00`; `••••` while [hidden]. Every minus is
/// [minusSign], whatever [sense].
String shownAmount(
  int minor, {
  String currency = _home,
  AmountSense sense = AmountSense.plain,
  bool hidden = false,
}) {
  if (hidden) return '••••';
  final size = amountIn(minor.abs(), currency);
  return switch (sense) {
    AmountSense.spending => '$minusSign$size',
    AmountSense.income || AmountSense.refund => '+$size',
    AmountSense.signed || AmountSense.gain when minor > 0 => '+$size',
    AmountSense.signed || AmountSense.gain when minor < 0 => '$minusSign$size',
    AmountSense.market when minor > 0 => '▲ ${Words.rise} $size',
    AmountSense.market when minor < 0 => '▼ ${Words.fall} $size',
    AmountSense.plain when minor < 0 => amountIn(minor, currency),
    _ => size,
  };
}
