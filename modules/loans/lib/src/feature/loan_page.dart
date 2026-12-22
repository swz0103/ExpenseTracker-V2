import 'package:design/design_system.dart';
import 'package:design/display/amount.dart';
import 'package:design/display/date.dart';
import 'package:design/display/shown.dart';
import 'package:design/glyphs.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:design/words/progress_words.dart';
import 'package:design/words/words.dart';
import 'package:flutter/material.dart';
import 'package:ledger_entries/model.dart';
import 'package:shell/book.dart';

import '../model/debts_reads.dart';
import '../model/words.dart';
import 'debt_actions.dart';
import 'debt_head.dart';
import 'debt_record.dart';
import 'debts_loan_card.dart';
import 'loan_reading.dart';
import 'loans_looks.dart';

/// The page of one loan: what is left in the middle with the month's
/// payment under it, how far it is paid as a bar with the next payment,
/// what was taken out and paid; 記一筆還款 and 對帳; every payment with
/// the account it came from; and 編輯 at the top.
class LoanPage extends StatelessWidget {
  const LoanPage({
    super.key,
    required this.page,
    required this.debts,
    required this.looks,
    required this.loanId,
  });

  final PageContext page;
  final DebtsReads debts;
  final LoansLooks looks;
  final String loanId;

  static const _color = ToolColors.loans;

  BookView get _book => page.book;
  ShellNav get _nav => page.nav;
  Shown get _shown => Shown(_book.amountsHidden);

  String _spoken(int amount) => _shown.spoken(amount, sense: AmountSense.plain);

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      // The loan's terms, balance and payments.
      listenable: _book.watch(const {BookTopic.entries, BookTopic.accounts}),
      builder: (context, _) {
        if (!_book.contains(loanId)) {
          WidgetsBinding.instance.addPostFrameCallback((_) => _nav.back());
          return const SizedBox.shrink();
        }
        final loan = _book.account(loanId);
        final reading = LoanReading(
          loan,
          owed: debts.owedOn(loan.id),
          today: _book.today,
        );
        final entries = _book.entriesOf(loan.id);
        // Rows built as they come on screen, however many payments.
        return HeadedList.lazy(
          padding: const EdgeInsets.fromLTRB(Space.s5, 0, Space.s5, Space.s8),
          header: CenterHeader(
            loan.name,
            onBack: _nav.back,
            actions: [
              TextButton(
                onPressed: () async {
                  final gone = await page.edits.editLoan(context, loan.id);
                  // Deleted or archived there: back to the list.
                  if (gone) _nav.back();
                },
                style: wordButton(AppColors.accent),
                child: const Text(Words.edit),
              ),
            ],
          ),
          runs: [
            LineRun.each([
              _head(reading),
              LoanBar(
                share: debts.paidShare(loan.id),
                reading: reading,
                shown: _shown,
              ),
              ?_figures(reading),
              if (reading.aheadLine(_shown.money) case final ahead?)
                Padding(
                  padding: const EdgeInsets.only(bottom: Space.s2),
                  child: KeepFigures(
                    textAlign: TextAlign.center,
                    child: Text(
                      ahead,
                      semanticsLabel: reading.aheadLine(_spoken),
                      textAlign: TextAlign.center,
                      style: mutedSmall,
                    ),
                  ),
                ),
              if (loan.months != null && loan.paidPeriods == null)
                Center(
                  child: SmallLink(
                    LoansWords.askPeriods,
                    () => page.edits.editLoan(context, loan.id),
                    inset: 0,
                  ),
                ),
              _actions(context, loan),
              const SectionTitle(LoansWords.payments),
            ]),
            debtRecords(
              entries.length,
              (i, line) => _paymentRow(entries[i], loan, line),
              empty: LoansWords.noRecords,
            ),
          ],
        );
      },
    );
  }

  /// What is left, and how it is paid back.
  Widget _head(LoanReading reading) => DebtHead(
    color: _color,
    label: LoansWords.left,
    value: _shown.money(reading.owed),
    spoken: _spoken(reading.owed),
    ink: reading.owed > 0 ? AppColors.negative : AppColors.positive,
    note: reading.repayLine(_shown.money),
    noteSpoken: reading.repayLine(_spoken),
  );

  /// 原借 | 已還; none without the amount taken out.
  Widget? _figures(LoanReading reading) {
    final share = debts.paidShare(reading.loan.id);
    return switch ((reading.loan.principal, reading.repaid)) {
      (final principal?, final repaid?) => FigureColumns([
        FigureColumn(
          label: LoansWords.borrowed,
          value: _shown.money(principal),
          spoken: _spoken(principal),
        ),
        FigureColumn(
          label: ProgressWords.repaid,
          value: _shown.money(repaid),
          spoken: _spoken(repaid),
          color: AppColors.positive,
          sub: share == null ? null : ratioWholePercent(share),
        ),
      ]),
      _ => null,
    };
  }

  /// 記一筆還款 and 對帳, side by side.
  Widget _actions(BuildContext context, BookAccount loan) => DebtActions([
    looks.action(
      icon: Glyph.add,
      label: LoansWords.pay,
      solid: true,
      onTap: () => _pay(loan),
    ),
    looks.action(
      icon: Glyph.calculator,
      label: Words.reconcile,
      solid: false,
      onTap: () => page.edits.reconcile(context, loan.id),
    ),
  ]);

  /// Opens the composer on a payment into [loan], its interest and
  /// principal as the schedule has them this month (D131), paying the
  /// first period not yet paid (D144), which the person can change.
  void _pay(BookAccount loan) {
    final progress = progressOf(loan, debts.owedOn(loan.id), _book.today);
    _nav.compose(
      type: EntryType.transfer,
      draft: switch (progress.thisPeriod) {
        // The month's interest and principal from the schedule, to
        // confirm or change (D131).
        final period? => _book.transferDrafts.repay(
          loan.id,
          principal: period.principal,
          interest: period.interest,
          // No 第 1 期 for a loan partly paid back whose periods paid
          // are not known: the person says it, or adds the count.
          period: loan.months == null ? null : progress.knownNextPeriod,
        ),
        null => _book.transferDrafts.payInto(loan.id),
      },
    );
  }

  /// A payment into the loan with the account it came from, or the money
  /// taken out.
  Widget _paymentRow(
    Entry e,
    BookAccount loan,
    ({bool above, bool below}) line,
  ) {
    final paid = e.to == loan.id;
    // Exception to amounts with their currency: a loan is kept in NT$
    // (an account editor offers no other currency for a debt). A payment
    // from an account in another currency is what the loan received, not
    // what left that account.
    final amount = paid ? e.arrived : e.amount;
    return DebtRecord(
      onTap: () => _nav.showEntry(e),
      glyph: paid ? Glyph.check : Glyph.loan,
      color: _color,
      title: paid
          ? LoansWords.payment(formatMd(e.date))
          : '${e.title} ${formatMd(e.date)}',
      details: [if (paid) LoansWords.from(_book.account(e.account).name)],
      amount: _shown.money(amount),
      spoken: _spoken(amount),
      line: line,
    );
  }
}
