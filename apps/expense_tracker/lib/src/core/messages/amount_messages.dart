import 'package:core/money/amount_parser.dart';
import 'package:domain/investments.dart' show doubtfulMoveKeptDays;
import 'package:ledger_entries/rules.dart' show MissingAmount;

import 'package:design/display/amount.dart';
import 'package:design/display/date.dart' show formatDay, formatYM;

import 'validation_messages.dart' show validationMessage;

/// What the person is told when what they typed or imported is not an
/// amount: every reason's words, in one place.
String amountProblemMessage(AmountProblem problem) => switch (problem) {
  // The one sentence for no amount.
  AmountProblem.empty => validationMessage(const MissingAmount(trade: false)),
  AmountProblem.notANumber => '不是有效的金額',
  AmountProblem.tooManyDecimals => '小數位數比這個幣別多',
  AmountProblem.tooLarge => '金額不能超過 ${groupDigits(maxAmountUnits)}',
  AmountProblem.ambiguous => '看不出是哪個數字，請寫成 1,234.50 這樣',
  AmountProblem.divisionByZero => '不能除以 0',
  AmountProblem.negative => '金額不能小於 0',
  AmountProblem.otherCurrency => '寫的幣別和帳戶的不同',
};

/// The largest share a percent is written in figures: past it, as one
/// slip of the keys can make it (a budget of 1, an amount with zeros too
/// many), its digits say nothing more.
const percentShownMost = 999;

/// [value] as a percent, 55%; past [percentShownMost] either way, in
/// words: 超過 999%, 低於 -999%. Only how it is written: the figures it
/// comes from stay as they are.
String percentShown(int value) => value > percentShownMost
    ? '超過 $percentShownMost%'
    : value < -percentShownMost
    ? '低於 -$percentShownMost%'
    : '$value%';

/// The share of a budget spent, said as spent: 已用 55%, so it is not
/// read as what is left beside 還能花.
String usedShare(int value) => '已用 ${percentShown(value)}';

/// Why what was typed into an amount field is not an amount, said under
/// the field; null when it is one or the field is left empty.
String? typedProblem(AmountResult typed) => switch (typed) {
  AmountOk() || AmountRefused(problem: AmountProblem.empty) => null,
  AmountRefused(:final problem) => amountProblemMessage(problem),
};

/// Under 篩選's 最多 when it is below 最少: no entry could be both.
const boundsReversedWords = '最多要大於或等於最少';

/// The calculator's title over the filter's 最少 or 最多.
String boundTitle(String name) => '$name金額';

/// A sign between figures read as a word: 減 for −, 加 for + or ＋.
String spokenSign(String sign) => sign == '−' ? '減' : '加';

/// Under a foreign amount's worth in NT$ on a day gone by, worked out at
/// today's [rate] until typed: an estimate, as no board of that day or
/// before it is kept. The rate is written by [exchangeRate]: 32, not 32.0.
String estimatedAtTodaysRate(double rate) =>
    '以今日匯率 ${exchangeRate(rate)} 估算，請改成當日金額';

/// Why a day gone by is valued at today's rate though a board before it
/// is kept: the nearest is more than [doubtfulMoveKeptDays] older.
const boardTooOldWords = '最近的匯率早於當日 $doubtfulMoveKeptDays 天以上，不採用';

/// On the accounts page, the currencies whose kept rate stopped long ago,
/// each with the month and day it is of: 「美元匯率停在 9/1」.
String ratesStoppedWords(List<(String, int, int)> stopped) => [
  for (final (currency, month, day) in stopped)
    '${currencyName(currency)}匯率停在 $month/$day',
].join('、');

/// Under a foreign amount's worth in NT$ on a day gone by whose nearest
/// earlier board is too old to take: [estimatedAtTodaysRate], with
/// why.
String estimatedPastOldBoard(double rate) =>
    '$boardTooOldWords；${estimatedAtTodaysRate(rate)}';

/// Under a foreign amount's worth in NT\$: a [rate] the boards since
/// [day] no longer quote, kept from that day's, standing in for
/// the entry's day: named by its day, and an estimate.
String estimatedAtKeptRate(
  double rate,
  DateTime day, {
  required DateTime today,
}) =>
    '以 ${formatDay(day, today: today)} 匯率 ${exchangeRate(rate)} 估算，'
    '請改成當日金額';

/// Under a foreign amount's worth in NT$ today: the [rate] it is worked
/// out at, written by [exchangeRate].
String todaysRate(double rate) => '匯率 ${exchangeRate(rate)}';

/// Under a foreign amount's worth in NT\$: the [rate] of a month kept as
/// one figure, its last (`MarketHistory.foldedMonths`): the month named,
/// not a day, as 2025/6 月底匯率 30.
String rateOfMonthEnd(double rate, DateTime month) =>
    '${formatYM(month)} 月底匯率 ${exchangeRate(rate)}';

/// Under a foreign amount's worth in NT$: the [rate] of the board of
/// [day] it is worked out at, that day's or the nearest earlier one kept,
/// its day named as [formatDay] writes it next to [today].
String rateOfDay(double rate, DateTime day, {required DateTime today}) =>
    '${formatDay(day, today: today)} 匯率 ${exchangeRate(rate)}';
