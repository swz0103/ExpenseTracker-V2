import 'package:ledger_accounts/model/loan_terms.dart';
import 'package:design/design_system.dart';
import 'package:design/display/date.dart';
import 'package:design/display/shown.dart';
import 'package:design/glyphs.dart';
import 'package:design/spacing.dart';
import 'package:design/words/words.dart';
import 'package:flutter/material.dart';
import 'package:ledger_entries/model.dart';
import 'package:shell/book.dart';

import '../calc/loan_plan.dart';
import '../calc/loan_progress.dart';
import '../model/debts_reads.dart';
import '../model/words.dart';
import 'debts_loan_card.dart';
import 'debts_page.dart';

/// How a loan is paid back, by the name the book keeps
/// ([BookAccount.repay]); 本息平均 when none is kept.
LoanRepay repayOf(String? name) =>
    LoanRepay.values.asNameMap()[name] ?? LoanRepay.even;

/// Where [loan], owing [owed], stands on [today] ([LoanProgress]): the one
/// count its page, its 每月約 and its 記一筆還款 draft read.
LoanProgress progressOf(BookAccount loan, int owed, DateTime today) =>
    LoanProgress(
      owed: owed,
      rate: loan.rate,
      months: loan.months,
      repay: repayOf(loan.repay),
      start: loan.start,
      today: today,
      anchor: switch ((loan.paidPeriods, loan.paidAsOf)) {
        (final int periods, final DateTime asOf) => (
          periods: periods,
          asOf: asOf,
        ),
        _ => null,
      },
      marks: loan.marks,
      unmarked: loan.unmarked,
      paid: loan.paid,
      whole: loan.paidWhole,
      since: loan.changedOn,
      borrowed: loan.principal,
      prepay: switch (loan.prepay) {
        final p? => switch (LoanPrepay.values.asNameMap()[p.kind]) {
          final kind? => (kind: kind, on: p.on, keep: p.keep),
          null => null,
        },
        null => null,
      },
    );

/// The page of one loan: how much is paid as a big ring, what is left,
/// what was taken out and paid; ⋯ with 編輯 and 對帳; 記一筆還款; and
/// every payment with the account it came from.
class LoanPage extends StatelessWidget {
  const LoanPage({
    super.key,
    required this.page,
    required this.debts,
    required this.loanId,
  });

  final PageContext page;
  final DebtsReads debts;
  final String loanId;

  BookView get _book => page.book;
  ShellNav get _nav => page.nav;
  Shown get _shown => Shown(_book.amountsHidden);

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
        final owed = debts.owedOn(loan.id);
        final share = debts.paidShare(loan.id);
        final color = nameColor(loan.name);
        final entries = _book.entriesOf(loan.id);
        // Rows built as they come on screen, however many payments.
        return HeadedList.lazy(
          padding: const EdgeInsets.fromLTRB(Space.s5, 0, Space.s5, Space.s8),
          header: CenterHeader(loan.name, onBack: _nav.back),
          runs: [
            LineRun.each([
              DebtHero(
                color: color,
                lead: share == null
                    ? SquareIcon(Glyph.loan, color, size: 60)
                    : PaidRing(share: share, color: color, size: 96),
                label: LoansWords.left,
                value: _shown.money(owed),
                lines: _lines(loan, owed),
                menu: DotsMenu([
                  DotsItem(Glyph.edit, Words.edit, () async {
                    final gone = await page.edits.editLoan(context, loan.id);
                    if (gone) _nav.back();
                  }),
                  DotsItem(
                    Glyph.check,
                    LoansWords.reconcile,
                    () => page.edits.reconcile(context, loan.id),
                  ),
                ]),
              ),
              if (loan.months != null && loan.paidPeriods == null)
                Align(
                  alignment: Alignment.centerLeft,
                  child: SmallLink(
                    LoansWords.askPeriods,
                    () => page.edits.editLoan(context, loan.id),
                    inset: 0,
                  ),
                ),
              const SizedBox(height: Space.s3),
              _payButton(loan, color),
            ]),
            ...debtBoardRuns(
              LoansWords.payments,
              entries.length,
              (i) => _paymentRow(entries[i], loan, color),
            ),
          ],
        );
      },
    );
  }

  /// The lines under what is owed: what was borrowed and paid, the
  /// periods paid by the person's count (D144), and the month's payment
  /// when the loan's terms give one, with what a prepayment chose (D145).
  List<String> _lines(BookAccount loan, int owed) {
    final principal = loan.principal;
    final repay = repayOf(loan.repay);
    final progress = progressOf(loan, owed, _book.today);
    final chosen = progress.prepay?.kind;
    return [
      if (principal != null) ...[
        LoansWords.borrowed(_shown.money(principal)),
        LoansWords.repaid(
          _shown.money(principal - owed < 0 ? 0 : principal - owed),
        ),
      ],
      // A shortened term's months are what its balance leaves (review 82,
      // 3).
      if ((loan.paidPeriods, progress.term) case (final int _, final int term))
        LoansWords.periodsPaid('${progress.periodsPaid}', '$term'),
      // Paid ahead, held for its payment days (D151).
      if (progress.paidAhead case final ahead when ahead > 0)
        switch (progress.prepaidBeside) {
          0 => LoansWords.paidAhead(ahead),
          final rest => LoansWords.paidAheadAndPrepaid(
            ahead,
            _shown.money(rest),
          ),
        },
      // What is still owed over the months left, once there is a count;
      // before it, the loan as taken out (review 53, 2).
      if (progress.plan ??
              (progress.counted
                  ? null
                  : loanPlan(
                      amount: principal,
                      rate: loan.rate,
                      months: loan.months,
                      repay: repay,
                    ))
          case final plan?)
        switch ((
          repay == LoanRepay.principal
              // The period a repayment made now pays, past those held
              // ahead, as 記一筆還款 drafts it (review 103).
              ? LoansWords.thisMonth(
                  repayName(repay),
                  _shown.money(
                    progress.plan == null
                        ? plan.first
                        : progress.thisPeriod?.payment ?? plan.first,
                  ),
                )
              : LoansWords.monthly(repayName(repay), _shown.money(plan.first)),
          chosen,
        )) {
          (final line, final kind?) => LoansWords.prepaid(line, kind),
          (final line, null) => line,
        },
    ];
  }

  /// 記一筆還款: opens the composer on a payment into [loan], its interest
  /// and principal as the schedule has them this month (D131), paying the
  /// first period not yet paid (D144), which the person can change.
  Widget _payButton(BookAccount loan, Color color) {
    return DebtAction(
      glyph: Glyph.add,
      label: LoansWords.pay,
      color: color,
      solid: true,
      onTap: () {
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
              period: loan.months == null ? null : progress.nextPeriod,
            ),
            null => _book.transferDrafts.payInto(loan.id),
          },
        );
      },
    );
  }

  /// A payment into the loan with the account it came from, or the money
  /// taken out.
  Widget _paymentRow(Entry e, BookAccount loan, Color color) {
    return QuoteRow(
      onTap: () => _nav.showEntry(e),
      lead: SquareIcon(
        e.to == loan.id ? Glyph.check : Glyph.loan,
        color,
        size: 40,
      ),
      title: e.to == loan.id
          ? LoansWords.payment(formatMd(e.date))
          : '${e.title} ${formatMd(e.date)}',
      detail: e.to == loan.id
          ? LoansWords.from(_book.account(e.account).name)
          : null,
      // Exception to amounts with their currency: a loan is kept in NT$
      // (an account editor offers no other currency for a debt).
      trailing: RowFigure(_shown.money(e.amount)),
    );
  }
}
