import 'package:flutter/material.dart';

import 'package:design/display/amount.dart' show figuresIn;
import 'package:design/display/date.dart' show formatMd;
import 'package:design/glyphs.dart';
import 'package:design/theme.dart';
import 'package:design/design_system.dart';
import 'package:design/number_pad.dart';

import '../../../core/ledger/ledger.dart';

import 'package:design/shape.dart';
import 'package:design/sizes.dart';
import 'package:design/spacing.dart';
import 'package:design/words/words.dart';

import '../../../core/messages/account_messages.dart';
import '../../../core/messages/trade_messages.dart';
import '../model/account_form_card.dart';
import 'account_editor_state.dart';
import 'account_typing.dart';
import 'fours_formatter.dart';

/// The card on top of the form, and its first fields: the mark, the name
/// typed straight onto it and a dot of its colour that opens the
/// colours, over the balance.
class AccountEditCard extends StatelessWidget {
  const AccountEditCard({
    super.key,
    required this.color,
    required this.icon,
    required this.kind,
    required this.name,
    required this.balance,
    required this.balanceLabel,
    required this.onColor,
    required this.onBalance,
    this.balanceError,
    this.balanceNote,
  });

  final Color color;
  final Glyph icon;
  final String kind;
  final TextEditingController name;

  /// The balance as shown, empty until one is typed.
  final String balance;
  final String balanceLabel;
  final VoidCallback onColor;

  /// Opens the calculator on the balance.
  final VoidCallback onBalance;

  /// What is wrong with the balance typed, shown under it.
  final String? balanceError;

  /// What saving the balance typed writes, shown under it.
  final String? balanceNote;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: tintOf(color, 0.18),
      borderRadius: BorderRadius.circular(Radii.largeIncreased),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          Space.s4,
          Space.s2,
          Space.s2,
          Space.s1,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [_nameRow(context), _balanceRow()],
        ),
      ),
    );
  }

  /// The mark, the name typed onto the card, its kind and the dot of its
  /// colour.
  Widget _nameRow(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 28,
          height: 28,
          decoration: const BoxDecoration(
            color: AppColors.glass,
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: GlyphIcon(icon, size: 17, color: color),
        ),
        const SizedBox(width: Space.s2),
        Expanded(
          child: TextField(
            controller: name,
            style: const TextStyle(
              fontSize: TextSize.title,
              fontWeight: FontWeight.w700,
            ),
            decoration: bareField.copyWith(
              hintText: '帳戶名稱',
              hintMaxLines: hintLines(context),
              // On the card's tint, a shade darker than on a plain box.
              hintStyle: hintText.copyWith(color: AppColors.muted),
            ),
          ),
        ),
        Text(kind, style: mutedSmall),
        ReadAsButton(
          label: '卡片顏色',
          onTap: onColor,
          child: InkResponse(
            onTap: onColor,
            radius: 24,
            child: SizedBox.square(
              dimension: 48,
              child: Center(
                child: Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    color: markOf(color),
                    shape: BoxShape.circle,
                    border: _ring,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// [balanceLabel] and the balance at the end of the line, typed on the
  /// calculator.
  Widget _balanceRow() {
    return Row(
      children: [
        Text(balanceLabel, style: mutedSmall),
        const SizedBox(width: Space.s3),
        Expanded(
          child: PadBox(
            key: Keys.accountBalance,
            label: balanceLabel,
            text: balance,
            hint: '0',
            error: balanceError,
            note: balanceNote,
            sum: true,
            onTap: onBalance,
            textAlign: TextAlign.end,
            style: const TextStyle(
              fontSize: TextSize.large,
              fontWeight: FontWeight.w700,
            ),
            decoration: bareField,
          ),
        ),
      ],
    );
  }
}

/// A number of the account form in its box, typed on the app's own keys
/// ([PadBox]): [sum] for an amount, on the calculator.
class AccountField extends StatelessWidget {
  const AccountField({
    super.key,
    required this.label,
    required this.text,
    required this.hint,
    required this.onTap,
    this.sum = false,
    this.error,
  });

  final String label;
  final String text;
  final String hint;
  final VoidCallback onTap;
  final bool sum;

  /// What is wrong with what was typed, shown under the field.
  final String? error;

  @override
  Widget build(BuildContext context) => PadBox(
    label: label,
    text: text,
    hint: hint,
    error: error,
    sum: sum,
    onTap: onTap,
    style: const TextStyle(fontSize: TextSize.title),
    decoration: InputDecoration(
      contentPadding: const EdgeInsets.symmetric(
        horizontal: Space.s3,
        vertical: Space.s3,
      ),
      filled: true,
      fillColor: AppColors.group,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Radii.large),
        borderSide: BorderSide.none,
      ),
    ),
  );
}

/// A day of the month in the closing or due day picker: a 48 dp key
/// named for a screen reader.
class AccountDayKey extends StatelessWidget {
  const AccountDayKey({
    super.key,
    required this.day,
    required this.picked,
    required this.onTap,
  });

  final int day;
  final bool picked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return TapArea(
      label: '$day 日',
      selected: picked,
      onTap: onTap,
      child: Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: picked ? solidFill(AppColors.accent) : PressColors.pill,
          borderRadius: BorderRadius.circular(Radii.small),
        ),
        child: Text(
          '$day',
          style: TextStyle(
            fontWeight: FontWeight.w600,
            color: picked ? solidInk(AppColors.accent) : AppColors.ink,
          ),
        ),
      ),
    );
  }
}

/// The white ring round the chosen colour's dot.
const _ring = Border.fromBorderSide(
  BorderSide(color: AppColors.white, width: 3),
);

/// Parts of the account form kept apart from its state's file: the
/// account as it stands, a card's own fields, and its own broker discount.
extension AccountBlocks on AccountEditorState {
  /// The account as the form stands, for its colour and label.
  Account get previewAccount => Account(
    oldAccount?.id ?? '',
    accountForm.name.trim(),
    accountForm.kind,
    0,
    icon: accountForm.icon,
    dueDay: accountForm.card ? accountForm.due : null,
    currency: accountForm.foreignAllowed ? accountForm.currency : homeCode,
    color: accountForm.color,
  );

  /// 這是證券交割戶？, in place of the discount until pressed.
  Widget brokerAsk() => Align(
    alignment: AlignmentDirectional.centerStart,
    child: TextButton(
      key: Keys.accountBroker,
      onPressed: () => setFields(() => brokerShown = true),
      style: wordButton(AppColors.accent),
      child: const Text(BrokerDiscountText.showOnAccount),
    ),
  );

  /// 信用額度 and 卡號末四碼 of a credit card, side by side.
  Widget cardFields() => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: FormGroup(
          title: AccountWords.creditLimit,
          child: AccountField(
            key: Keys.accountLimit,
            label: AccountWords.creditLimit,
            text: shownSum(accountForm.limit),
            hint: AccountWords.limitHint,
            sum: true,
            onTap: () =>
                typeSum(limitField, AccountWords.creditLimit, noneAtZero: true),
            error: accountForm.limitProblem,
          ),
        ),
      ),
      const SizedBox(width: Space.s2),
      Expanded(
        child: FormGroup(
          title: AccountWords.lastFour,
          child: AccountField(
            key: Keys.accountLastFour,
            label: AccountWords.lastFour,
            text: accountForm.lastFour,
            hint: AccountWords.lastFourHint,
            onTap: () => typeNumber(
              lastFourField,
              AccountWords.lastFour,
              hint: AccountWords.lastFourHint,
              formatters: const [FoursFormatter()],
            ),
            error: accountForm.lastFourProblem,
          ),
        ),
      ),
    ],
  );

  /// 本期應繳 of a card that owes something: how much of it the last bill
  /// asks, and which bill that is.
  Widget billGroup() => FormGroup(
    title: AccountWords.dueNow,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AccountField(
          key: Keys.accountBill,
          label: AccountWords.dueNow,
          text: figuresIn(accountForm.billShown, homeCode),
          hint: '0',
          sum: true,
          onTap: typeBill,
          error: accountForm.billProblem,
        ),
        const SizedBox(height: Space.s1),
        Text(
          AccountWords.billNote(formatMd(accountForm.billClosed)),
          style: mutedSmall,
        ),
      ],
    ),
  );

  /// 券商手續費折扣 of an account that trades: its own, or empty for the
  /// phone-wide one.
  Widget discountGroup() => FormGroup(
    title: BrokerDiscountText.title,
    child: AccountField(
      key: Keys.accountDiscount,
      label: BrokerDiscountText.title,
      text: accountForm.discount,
      hint: BrokerDiscountText.accountHint,
      onTap: typeDiscount,
      error: accountForm.discountProblem,
    ),
  );
}

/// The account form's foot, apart from its fields.
extension AccountEditorActions on AccountEditorState {
  /// 刪除, 封存 or 恢復 when changing, and 儲存; what is left under it.
  Widget buttons(Account? old) {
    final removable =
        old != null && !widget.ledger.accountCommands.usedOutsideTrash(old.id);
    final problem = shownProblem;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (problem != null)
          Padding(
            padding: const EdgeInsets.only(top: Space.s3),
            child: Sentence(problem, style: dangerText),
          ),
        const SizedBox(height: Space.s4),
        Row(
          children: [
            if (old != null)
              TextButton(
                onPressed: removable ? deleteAccount : archiveAccount,
                style: wordButton(
                  removable || !old.archived
                      ? AppColors.danger
                      : AppColors.accent,
                  minimumSize: Size(Controls.wordWidth, Controls.button),
                ),
                child: Text(
                  removable
                      ? Words.delete
                      : old.archived
                      ? Words.unarchive
                      : widget.ledger.balanceService.balance(old.id) == 0
                      ? Words.archive
                      : Words.settleArchive,
                ),
              ),
            const Expanded(child: CancelButton()),
            const SizedBox(width: Space.s2),
            Expanded(
              flex: 2,
              child: FilledButton(
                onPressed: saveAccount,
                style: solidButton(
                  AppColors.accent,
                  minimumSize: Size.fromHeight(Controls.button),
                  radius: Radii.medium,
                ),
                child: const Text(Words.save),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
