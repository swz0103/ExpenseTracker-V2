import 'package:core/foundation_values.dart' show Currency;

import 'amount.dart';

/// Amounts as a screen shows them: dots in place of every figure while
/// the book's 隱藏金額 switch is on ([hidden]). Each screen asks its own
/// book, so two books open at once (as in tests) never share the switch.
extension type const Shown(bool hidden) {
  /// [text], or dots while amounts are hidden.
  String orDots(String text) => hidden ? '••••' : text;

  /// [groupDigits], or dots while amounts are hidden.
  String money(int value) => orDots(groupDigits(value));

  /// A number of shares, grouped (`21,000`), or dots while amounts are
  /// hidden: a count, not money, so it has no currency.
  String shares(int count) => orDots(groupDigits(count));

  /// What a screen reader says for [shares]: the count grouped, or
  /// [hiddenSpoken] while amounts are hidden, never the dots.
  String spokenShares(int count) => hidden ? hiddenSpoken : groupDigits(count);

  /// [signed], or dots while amounts are hidden.
  String moneySigned(int value) => orDots(signed(value));

  /// [amountIn], or dots while amounts are hidden.
  String moneyIn(int minor, String currency) =>
      orDots(amountIn(minor, currency));

  /// [words] someone else wrote, such as a bank's notice that could not
  /// be read, with dots for every figure in them while amounts are
  /// hidden: which of them is an amount is not known.
  String othersWords(String words) =>
      hidden ? words.replaceAll(_figures, orDots('')) : words;

  /// What a screen reader says for [othersWords]: the figures left out and
  /// [hiddenSpoken] said once, last, never the dots.
  String spokenOthersWords(String words) => hidden && words.contains(_figures)
      ? '${words.replaceAll(_figures, '')}，$hiddenSpoken'
      : words;

  /// What a screen reader says for [value], with its direction in words
  /// ([spokenAmount]): 正 1,200 元 for a rise by default, 金額已隱藏 while
  /// amounts are hidden.
  String spoken(
    int value, {
    String currency = Currency.ntd,
    AmountSense sense = AmountSense.signed,
  }) => spokenAmount(value, currency: currency, sense: sense, hidden: hidden);

  /// [readOut]: [shown] with [value] in it said in words, 金額已隱藏 while
  /// amounts are hidden.
  String readAloud(
    String shown,
    int value, {
    String currency = Currency.ntd,
    AmountSense sense = AmountSense.signed,
  }) => readOut(shown, value, currency: currency, sense: sense, hidden: hidden);
}

/// A figure as anyone writes it, a day and a time too: 1,234.50,
/// 2026/10/02, 22:10; in full width, １，２００, the same.
final _figures = RegExp(
  r'[0-9０-９](?:[,.:/\-]?[0-9０-９]|(?<=[０-９])[，．：／－](?=[０-９]))*',
);
