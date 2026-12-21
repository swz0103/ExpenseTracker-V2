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

import 'extras_fields.dart';

import '../../../core/messages/compose_messages.dart';

import 'composer_pickers.dart';
import 'composer_ends.dart';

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
          : typing.gave == form.amount && (typing.keys?.working ?? false)
          ? typing.keys!.expression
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
  /// spending or income, those in its place; its ✓ read as [done] and
  /// doing [onDone].
  Widget lowerPanel(String done, VoidCallback onDone) {
    final extras =
        form.more &&
        form.refundedPurchase == null &&
        (form.mode == ComposeMode.expense || form.mode == ComposeMode.income);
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

  /// The keypad, its ✓ read as [done] and doing [onDone].
  Widget amountPad(String done, VoidCallback onDone) => AmountPad(
    color: color,
    done: done,
    decimal: _scale > 0,
    onKey: _press,
    onDone: onDone,
  );

  int get _scale => Currency.scaleOf(form.currency);

  /// The keys, afresh from the amount when it was set another way, such
  /// as by 常用 or another tab.
  AmountKeys get _keys {
    if (typing.keys == null || typing.gave != form.amount) {
      final scale = _scale;
      typing
        ..keys = AmountKeys(
          form.amount <= 0 ? '' : keyedAmount(form.amount, scale),
          decimal: scale > 0,
          scale: scale,
        )
        ..gave = form.amount;
    }
    return typing.keys!;
  }

  /// Takes [key] into the amount: what the keys come to, or nothing when
  /// cleared; a sum past what an amount can be says why and keeps the
  /// amount it had.
  void _press(String key) {
    final keys = _keys..press(key);
    update(() {
      switch (keys.amount) {
        case _ when keys.expression.isEmpty:
          form.setAmount(0);
          shownProblem = null;
        case AmountOk(:final minor):
          form.setAmount(minor);
          shownProblem = null;
        case AmountRefused(:final problem):
          shownProblem = amountProblemMessage(problem);
      }
      typing.gave = form.amount;
    });
  }
}

/// What 記一筆's keypad has typed: the keys, and the amount they last
/// gave the form, so an amount set another way starts them afresh.
final class PadTyping {
  AmountKeys? keys;
  int? gave;

  /// A transfer's end whose account is being picked in the keypad's
  /// place: true for 轉出, false for 轉入, null for none.
  bool? fromEnd;

  /// Holds the keypad or what stands in its place, so what floats over
  /// the form can open just above it.
  final area = GlobalKey();

  /// How far the keypad's top stands off the screen's foot; 0 before it
  /// is laid out.
  double heightIn(BuildContext context) {
    final box = area.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.attached) return 0;
    return MediaQuery.sizeOf(context).height -
        box.localToGlobal(Offset.zero).dy;
  }
}
