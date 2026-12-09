import 'package:core/foundation_values.dart' show Currency;
import 'package:design/display/amount.dart' show AmountSense;
import 'package:design/display/shown.dart';

import '../ledger/ledger.dart' show Ledger;

/// Amounts as a ledger shows them: the design system's [Shown] on this
/// ledger's 隱藏金額 switch, so the app's screens write `ledger.money(…)`
/// as a module's write `Shown(book.amountsHidden).money(…)`.
extension ShownAmounts on Ledger {
  Shown get _shown => Shown(amounts.hidden);

  /// [Shown.orDots] on this ledger.
  String orDots(String text) => _shown.orDots(text);

  /// [Shown.money] on this ledger.
  String money(int value) => _shown.money(value);

  /// [Shown.shares] on this ledger.
  String shares(int count) => _shown.shares(count);

  /// [Shown.moneySigned] on this ledger.
  String moneySigned(int value) => _shown.moneySigned(value);

  /// [Shown.spoken] on this ledger.
  String spoken(
    int value, {
    String currency = Currency.ntd,
    AmountSense sense = AmountSense.signed,
  }) => _shown.spoken(value, currency: currency, sense: sense);

  /// [Shown.readAloud] on this ledger.
  String readAloud(
    String shown,
    int value, {
    String currency = Currency.ntd,
    AmountSense sense = AmountSense.signed,
  }) => _shown.readAloud(shown, value, currency: currency, sense: sense);

  /// [Shown.moneyIn] on this ledger.
  String moneyIn(int minor, String currency) => _shown.moneyIn(minor, currency);
}
