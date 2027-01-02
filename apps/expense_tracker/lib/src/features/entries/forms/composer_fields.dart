import 'package:flutter/material.dart';

import 'package:design/display/amount.dart';
import 'package:design/glyphs.dart';

import '../../../core/widgets/icons.dart';

import 'package:design/theme.dart';
import 'package:design/design_system.dart';

import '../model/compose_form.dart';
import '../../../core/ledger/ledger.dart' show LoanPrepay;
import '../../../core/messages/validation_messages.dart';

import 'package:ledger_loans/ledger_loans.dart' show prepayName;

import '../../../core/messages/installment_messages.dart';

import 'package:design/display/date.dart';
import 'package:design/spacing.dart';

import 'compose_cards.dart';
import 'compose_chips.dart';
import 'extras_fields.dart';
import 'fields_fold.dart';
import 'investment_fields.dart';
import 'lend_fields.dart';
import 'form_rows.dart';
import 'note_field.dart';

import 'package:design/words/words.dart';

import 'composer_state.dart';
import 'composer_pickers.dart';
import 'composer_amount.dart';
import 'composer_ends.dart';

/// The form's fields, one builder each, by kind of entry. Each kind's
/// list starts at the amount (a trade's at what is traded).
extension ComposerFields on ComposerState {
  /// Two cards side by side, such as the account and the day; with
  /// large text one over the other, each across the form, so the
  /// account's name and the day are whole.
  Widget pairCards(Widget left, Widget right) => Padding(
    padding: const EdgeInsets.only(top: Space.s3),
    child: largeText(context)
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              left,
              const SizedBox(height: Space.s2),
              right,
            ],
          )
        // As tall as each other: on a narrow page a line more in one, such
        // as 收盤 1,050, makes its card the taller.
        : IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: left),
                const SizedBox(width: Space.s2),
                Expanded(child: right),
              ],
            ),
          ),
  );

  Widget accountCard(String label) {
    final account = composerLedger.account(form.account);
    return PickCard(
      icon: accountIcon(account),
      label: label,
      value: account.name,
      onTap: viewing
          ? null
          : () async {
              final picked = await chooseAccount(label, form.account);
              if (picked == null) return;
              update(() => form.receiveInto(picked));
            },
    );
  }

  /// [field] with room above it.
  Widget _spaced(Widget field) => Padding(
    padding: const EdgeInsets.only(top: Space.s3),
    child: field,
  );

  /// The accounts to pay from or into, one row that slides sideways
  /// (記一筆, 2026-12-20): the last used first, the entry's own picked
  /// and in sight ([Picks.accountChoices]); the one a kept entry was on
  /// stays to go back to, and one archived says so.
  Widget _accountRow() {
    final label = form.mode == ComposeMode.income ? '收款帳戶' : '付款帳戶';
    final accounts = form.accountChoices(
      own: {form.account, ?form.editing?.account},
    );
    return _spaced(
      WordRow([
        for (final a in accounts)
          WordChip(
            a.archived ? '${a.name} · ${Words.archivedHead}' : a.name,
            key: ValueKey('account:${a.id}'),
            () => update(() => form.receiveInto(a.id)),
            color: color,
            picked: a.id == form.account,
            spoken: [
              '$label：${a.name}',
              if (a.archived) Words.archivedHead,
            ].join('，'),
          ),
      ], picked: accounts.indexWhere((a) => a.id == form.account)),
    );
  }

  /// The day, as a small pill before the amount: 今天, or the day and
  /// its weekday in the tab's colour when it is another.
  Widget dateChip() {
    final today = form.date == composerLedger.today;
    final day = formatDay(form.date, today: composerLedger.today);
    final words = today
        ? Words.today
        : largeText(context)
        ? day
        : '$day ${formatE(form.date)}';
    return TapArea(
      onTap: viewing ? null : chooseDate,
      // Read as the day's card was: 日期：今天 10/4.
      label: '${Words.date}：${dayWords()}',
      child: TintedChip(
        color: today ? AppColors.muted : color,
        picked: !today,
        padding: const EdgeInsets.symmetric(
          horizontal: Space.s2,
          vertical: Space.s1,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            GlyphIcon(
              Glyph.calendar,
              size: 14,
              color: TintedChip.inkOf(
                today ? AppColors.muted : color,
                picked: !today,
              ),
            ),
            const SizedBox(width: Space.s1),
            Text(
              words,
              style: TextStyle(
                fontSize: TextSize.small,
                fontWeight: FontWeight.w700,
                color: TintedChip.inkOf(
                  today ? AppColors.muted : color,
                  picked: !today,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The day as the form says it: 今天 10/4, or 10/3 週六.
  String dayWords() {
    final day = formatDay(form.date, today: composerLedger.today);
    return form.date == composerLedger.today
        ? '今天 $day'
        : '$day ${formatE(form.date)}';
  }

  Widget dateCard() {
    return PickCard(
      icon: Glyph.calendar,
      label: Words.date,
      value: dayWords(),
      onTap: viewing ? null : chooseDate,
    );
  }

  /// The note alone, folded away until opened.
  Widget _noteFold() {
    final written = note.text.trim();
    return FieldsFold(
      closed: written.isEmpty ? Words.note : written,
      brief: Words.note,
      open: form.more || viewing,
      viewing: viewing,
      onToggle: () => update(() => form.more = !form.more),
      body: [NoteField(controller: note, viewing: viewing)],
    );
  }

  List<Widget> kindFields() {
    // A refund, new or opened again, shows only what it keeps: no
    // category or tags of its own, they are its purchase's.
    if (form.refundedPurchase != null) {
      return [amountHero(), _spaced(accountCard('退回到')), _noteFold()];
    }
    switch (form.mode) {
      case ComposeMode.expense || ComposeMode.income:
        final expense = form.mode == ComposeMode.expense;
        final parts = form.parts;
        return [
          amountHero(
            under: form.lending
                ? LendFields(this).row()
                : parts == null
                ? UsualFields(this).spending()
                : CategoryFields(this).splitState(),
          ),
          if (parts != null)
            SplitBar(
              parts: [
                for (final (name, value) in parts)
                  (composerLedger.category(name), value),
              ],
            ),
          CategoryFields(this).row(expense: expense),
          _accountRow(),
          if (form.foreign) CurrencyFields(this).home(),
          if (form.onCard)
            Padding(
              padding: const EdgeInsets.only(top: Space.s2),
              child: PickCard(
                icon: Glyph.card,
                label: '分期付款',
                value: form.installments < 2
                    ? '不分期'
                    : installmentPlan(form.amount, form.installments),
                onTap: chooseInstallments,
              ),
            ),
          ExtrasFields(this).build(expense: expense),
        ];
      case ComposeMode.transfer:
        return [
          amountHero(under: UsualFields(this).transfers()),
          _ends(),
          if (form.crossing) CurrencyFields(this).received(),
          if (form.takesFee)
            _spaced(
              PickCard(
                icon: Glyph.coins,
                label: form.feeLabel,
                value: '${form.feeLabel} ${groupDigits(form.fee)}',
                valueColor: form.fee > 0 ? AppColors.negative : AppColors.ink,
                onTap: () async {
                  final value = await askAmount(form.feeLabel, form.fee);
                  if (value != null) {
                    update(() => form.fee = value);
                  }
                },
              ),
            ),
          if (form.repaysLoan) ..._loanRows(),
          _noteFold(),
        ];
      case ComposeMode.lend:
        return LendFields(this).build();
      case ComposeMode.investment:
        return InvestmentFields(this).build(context);
    }
  }

  /// A repayment into a loan: the period it pays, proposed by the
  /// draft and changed here; and, when it pays more principal than its
  /// periods ask, whether that shortens the term or lowers the payment,
  /// asked until chosen.
  List<Widget> _loanRows() {
    final period = form.loanPeriod;
    return [
      const SizedBox(height: Space.s3),
      PickCard(
        icon: Glyph.hourglass,
        label: LoanFormWords.period,
        value: period == null ? '—' : LoanFormWords.periodOf(period),
        onTap: () async {
          // A count, not money: the keypad says 期.
          final value = await askAmount(
            LoanFormWords.period,
            period ?? 1,
            unit: CountUnit.periods.word,
          );
          if (value != null) {
            update(() {
              form.loanPeriod = value > 0 ? value : null;
            });
          }
        },
      ),
      if (form.prepaid != null) ...[
        const SizedBox(height: Space.s3),
        Text(LoanFormWords.prepay, style: mutedBody),
        const SizedBox(height: Space.s1),
        Wrap(
          spacing: Space.s2,
          children: [
            for (final kind in LoanPrepay.values)
              ChoicePill(
                label: prepayName(kind),
                selected: form.prepay == kind,
                onTap: () => update(() => form.prepay = kind),
              ),
            // Neither: arrears caught up, or the bank takes it as the
            // next period.
            ChoicePill(
              label: LoanFormWords.plainRepay,
              selected: form.plainRepay,
              onTap: () => update(() => form.plainRepay = true),
            ),
          ],
        ),
      ],
    ];
  }

  /// The two accounts of a transfer side by side, each with what it will
  /// hold afterwards, and between them the arrow that turns them round.
  Widget _ends() => TransferEnds(
    ledger: composerLedger,
    from: composerLedger.account(form.account),
    to: composerLedger.account(form.to),
    amount: form.amount,
    fromAfter: form.fromAfter,
    toAfter: form.toAfter,
    onPickFrom: () => pickEnd(from: true),
    onPickTo: () => pickEnd(from: false),
    onSwap: () => update(form.swapEnds),
  );
}
