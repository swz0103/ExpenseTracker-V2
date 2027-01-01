import 'package:flutter/material.dart';

import 'package:design/display/amount.dart';

import '../../../core/ledger/ledger.dart';
import '../model/compose_form.dart';
import '../../../core/widgets/shown_amounts.dart';
import 'compose_widgets.dart';

import 'package:design/words/words.dart';

import 'composer_state.dart';

import 'package:core/foundation_values.dart' show Currency;

import '../../../core/messages/amount_messages.dart' show amountProblemMessage;
import '../../../core/widgets/amount_pad.dart';
import '../../../core/widgets/amount_keys.dart';

import 'package:core/money/amount_parser.dart';
import 'package:core/money/amount_format.dart' show roundHalfAwayFromZero;

import 'extras_fields.dart';

import '../../../core/messages/compose_messages.dart';

import 'composer_pickers.dart';
import 'composer_ends.dart';
import 'pad_typing.dart';

// The amount on top: its label and the block it stands in, and the
// keypad under the form that types it.

extension ComposerAmount on ComposerState {
  /// What a screen reader calls the amount, and the keypad's title.
  String get _amountLabel => switch (form.type) {
    _ when form.refundedPurchase != null => '退款金額',
    _ when form.mode == ComposeMode.lend => form.back ? '還款金額' : '代墊金額',
    EntryType.transfer => '轉出金額',
    EntryType.dividend when form.reducing => '退還股款',
    EntryType.dividend => '股息金額',
    _ => Words.amount,
  };

  /// The amount in the middle of the form, [under] it such as 常用.
  Widget amountHero({Widget? under, String? unit}) {
    final refunded = form.refundedPurchase;
    final most = refunded == null
        ? 0
        : composerLedger.entryQueryService.refundable(refunded) +
              (widget.entry?.amount ?? 0);
    return AmountHero(
      label: _amountLabel,
      // Beside its currency the amount is figures only; beside a word
      // such as 實收 it keeps its currency.
      unit: unit ?? currencyLabel(form.currency),
      value:
          '${form.sign}${unit == null ? figuresIn(form.amount, form.currency) : amountIn(form.amount, form.currency)}',
      spoken: spokenAmount(
        form.amount,
        currency: form.currency,
        sense: form.amount == 0
            ? AmountSense.plain
            : form.refunded != null || (form.editing?.isRefund ?? false)
            ? AmountSense.refund
            : switch (form.type) {
                EntryType.expense || EntryType.buy => AmountSense.spending,
                EntryType.transfer => AmountSense.plain,
                _ => AmountSense.income,
              },
      ),
      color: color,
      empty: form.amount == 0,
      // Only while editing: an entry looked at shows no calculator.
      onTap: viewing ? null : typeAmount,
      sub: refunded != null
          ? '最多可退 ${composerLedger.moneyIn(most, form.currency)}'
          // A sum being typed, such as 120+35, over what it comes to.
          : padField == PadField.amount
          ? switch (_typed) {
              final keys? when keys.working => keys.expression,
              _ => null,
            }
          : null,
      under: under,
    );
  }

  /// What the main button, or the keypad's ✓, says.
  String get actionWord {
    if (widget.entry != null) return SaveWords.edit;
    if (form.refunded != null) return SaveWords.refund;
    if (form.lending && form.own <= 0) return SaveWords.lend;
    return switch (form.type) {
      EntryType.expense => SaveWords.expense,
      EntryType.income => SaveWords.income,
      EntryType.transfer when form.mode == ComposeMode.lend =>
        form.back ? SaveWords.repay : SaveWords.lend,
      EntryType.transfer => SaveWords.transfer,
      EntryType.buy => SaveWords.buy,
      EntryType.sell => SaveWords.sell,
      EntryType.dividend => SaveWords.dividend,
    };
  }

  /// Under the form: the keypad, or with 商家、標籤、備註 open on a
  /// spending, an income or 代墊, those in its place; its ✓ read as [done] and
  /// doing [onDone].
  Widget lowerPanel(String done, VoidCallback onDone) {
    final extras =
        form.more &&
        form.refundedPurchase == null &&
        switch (form.mode) {
          ComposeMode.expense || ComposeMode.income || ComposeMode.lend => true,
          ComposeMode.transfer || ComposeMode.investment => false,
        };
    final end = form.mode == ComposeMode.transfer ? typing.fromEnd : null;
    return KeyedSubtree(
      key: typing.area,
      child: end != null
          ? endsPanel(from: end)
          : extras
          ? ExtrasFields(this).panel(
              expense: form.mode == ComposeMode.expense,
              done: done,
              onDone: onDone,
            )
          : amountPad(done, onDone),
    );
  }

  /// The keypad, its ✓ read as [done] and doing [onDone]; a trade's
  /// takes a point in place of 00, for a price such as 612.5.
  Widget amountPad(String done, VoidCallback onDone) => AmountPad(
    color: color,
    done: done,
    decimal: form.mode == ComposeMode.investment || _scale > 0,
    onKey: _press,
    onDone: onDone,
  );

  int get _scale => Currency.scaleOf(form.currency);

  /// What the keys type into: a buy or sale's boxed figure, otherwise
  /// the amount.
  PadField get padField => form.mode == ComposeMode.investment && form.trading
      ? typing.tradeField
      : PadField.amount;

  /// [field]'s figure in minor units, and the decimals it keeps.
  (int, int) _figure(PadField field) => switch (field) {
    PadField.amount => (form.amount, _scale),
    PadField.shares => (form.shares, 0),
    PadField.price => (roundHalfAwayFromZero(form.price, 2), 2),
  };

  /// The keys as last typed on, while the figure is still the one they
  /// gave, in the decimals they take; null once it was set another way,
  /// such as by 常用 or the calculator, or the keys moved to another
  /// figure or tab, or the account to another currency.
  AmountKeys? get _typed =>
      typing.keysFor == (form.tab, padField) &&
          (typing.gave, typing.keys?.scale) == _figure(padField)
      ? typing.keys
      : null;

  /// The keys to type on: as last typed on, or afresh from the figure.
  AmountKeys get _keys {
    if (_typed case final keys?) return keys;
    final (value, scale) = _figure(padField);
    typing
      ..keysFor = (form.tab, padField)
      ..gave = value;
    return typing.keys = AmountKeys(
      value <= 0 ? '' : keyedAmount(value, scale),
      decimal: scale > 0,
      scale: scale,
    );
  }

  /// Why the sum on the keys is not an amount, which ✓ says rather than
  /// keep the entry; null when it is one or nothing is typed.
  String? get refusedSum => switch (_typed?.amount) {
    AmountRefused(:final problem) => amountProblemMessage(problem),
    AmountOk() || null => null,
  };

  /// Takes [key] into the figure: what the keys come to, or nothing when
  /// cleared. A sum that is no amount (below zero, past the most one may
  /// be) says why and is nothing too: what it came to a key before is not
  /// what was typed, and must not be kept as if it were.
  void _press(String key) {
    final keys = _keys..press(key);
    final field = padField;
    final minor = keys.amount.minorOrNull ?? 0;
    update(() {
      switch (field) {
        case PadField.amount:
          form.setAmount(minor);
        case PadField.shares:
          form.setShares(minor);
        case PadField.price:
          form.setPrice(minor / 100);
      }
      typing.gave = _figure(field).$1;
      shownProblem = refusedSum;
    });
  }
}
