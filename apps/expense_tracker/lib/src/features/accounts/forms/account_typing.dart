import 'package:core/foundation_values.dart' show Currency;
import 'package:core/money/amount_parser.dart';
import 'package:design/display/amount.dart';
import 'package:design/number_pad.dart';
import 'package:design/theme.dart';
import 'package:flutter/services.dart' show TextInputFormatter;
import 'package:flutter/widgets.dart';

import '../../../core/ledger/ledger.dart' show homeCode;
import '../../../core/messages/account_messages.dart';
import '../../../core/messages/trade_messages.dart';
import '../../../core/widgets/calculator.dart';
import '../model/account_form_card.dart';
import 'account_editor_state.dart';

/// How the numbers of the account form are typed: on the app's own keys,
/// an amount on the calculator and any other number on the plain ones.
extension AccountTyping on AccountEditorState {
  /// An amount as its box shows it: grouped, or as typed while it is none
  /// in the account's currency.
  String shownSum(String typed) {
    final currency = accountForm.typedCurrency;
    return switch (parseAmount(typed, scale: Currency.scaleOf(currency))) {
      AmountOk(:final minor) => figuresIn(minor, currency),
      _ => typed.trim(),
    };
  }

  /// Opens the calculator on [field]'s amount, in the account's currency.
  /// [signed] takes one below zero; [noneAtZero] empties the field at 0,
  /// where no amount is meant by it.
  Future<void> typeSum(
    TextEditingController field,
    String title, {
    bool signed = false,
    bool noneAtZero = false,
  }) async {
    final currency = accountForm.typedCurrency;
    final scale = Currency.scaleOf(currency);
    final value = await showCalculator(
      context,
      title: title,
      initial: parseAmount(field.text, scale: scale).minorOrNull ?? 0,
      color: AppColors.accent,
      unit: currency,
      signed: signed,
    );
    if (value == null || !mounted) return;
    field.text = value == 0 && noneAtZero ? '' : plainIn(value, currency);
  }

  /// Types 本期應繳 of a card on the calculator.
  Future<void> typeBill() async {
    final had = accountForm.billShown;
    final value = await showCalculator(
      context,
      title: AccountWords.dueNow,
      initial: had,
      color: AppColors.accent,
      unit: homeCode,
    );
    if (value == null || value == had || !mounted) return;
    setFields(() => accountForm.bill = value);
  }

  /// Types [field]'s number on the plain keys.
  Future<void> typeNumber(
    TextEditingController field,
    String title, {
    String? hint,
    List<TextInputFormatter> formatters = const [],
  }) async {
    final typed = await showNumberPad(
      context,
      title: title,
      initial: field.text,
      hint: hint,
      formatters: formatters,
    );
    if (typed != null && mounted) field.text = typed;
  }

  /// Types 券商手續費折扣. The keys have no 折, so a number past 1 is one
  /// in it, as no share of the fee is: 6 is kept as 6 折.
  Future<void> typeDiscount() async {
    final had = discountField.text.replaceAll(RegExp('[^0-9.]'), '');
    final typed = await showNumberPad(
      context,
      title: BrokerDiscountText.title,
      body: BrokerDiscountText.accountHint,
      initial: had,
      decimal: true,
      formatters: [PlainNumberFormatter(whole: 2, decimals: 4)],
    );
    if (typed == null || typed == had || !mounted) return;
    discountField.text = BrokerDiscountText.fromKeys(typed);
  }
}
