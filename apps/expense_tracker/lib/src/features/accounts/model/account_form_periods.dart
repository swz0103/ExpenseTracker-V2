import '../../../core/ledger/ledger.dart';

import 'package:ledger_loans/calc/loan_progress.dart' show LoanProgress;

import '../../../core/messages/validation_messages.dart';
import 'account_form.dart';

// A loan's own count of its periods paid on its form (D144): 目前已繳幾期,
// or 剩餘期數 typed instead, kept with the terms from the day it is given.

/// The count's field of the loan [loan] (none for a new one): it reads
/// where the loan stands through [balances] (`loanProgress`), the count
/// the loan keeps ([kept]) and the day ([today]), and nothing else of
/// the book.
final class LoanPeriods {
  LoanPeriods({
    required this.balances,
    required this.loan,
    required this.kept,
    required this.today,
  }) : atOpen = kept == null || loan == null
           ? ''
           : '${LoanProgress.of(balances.loanStanding(loan)).periodsPaid}' {
    typed = atOpen;
  }

  final BalanceService balances;
  final Account? loan;
  final LoanAnchor? kept;
  final DateTime today;

  /// The count as the form opened with it: the loan's own as of today,
  /// empty when it has none (its count then worked out from payments).
  final String atOpen;

  /// 目前已繳幾期 as typed, or the periods left when [asLeft]; empty
  /// leaves the count to the payments.
  late String typed;
  bool asLeft = false;

  /// The periods paid as typed against [months]; null while none is
  /// typed or what is typed is no count from nothing to the months.
  int? paid(int? months) {
    final n = AccountForm.wholeOf(typed);
    if (n == null || n < 0 || (months != null && n > months)) return null;
    if (!asLeft) return n;
    return months == null ? null : months - n;
  }

  /// Types the count the other way, turned while [months] is known.
  void turn(int? months) {
    final count = paid(months);
    asLeft = !asLeft;
    if (count != null && months != null) {
      typed = '${asLeft ? months - count : count}';
    }
  }

  /// The count kept with the terms: as it was when left as opened, none
  /// once emptied, else the one typed, from [today].
  LoanAnchor? anchor(int? months) {
    if (!asLeft && typed.trim() == atOpen) return kept;
    if (typed.trim().isEmpty) return null;
    final count = paid(months);
    return count == null ? kept : (periods: count, asOf: today);
  }

  /// The count the payments give on [terms] from [start].
  int inferred(LoanTerms? terms, DateTime? start) => switch (loan) {
    final loan? => LoanProgress.of(
      balances.loanStanding(loan, terms: terms, start: start),
    ).periodsPaid,
    null => 0,
  };
}

/// The months a loan kept as [kept] runs as it stands: as kept, or for a
/// term a 縮短年限 shortened, the shortened term ([progress]'s `term`,
/// review 84, 1 and 2), which the form shows and counts 剩餘期數 against,
/// and which becomes the loan's months when its terms are changed.
int? monthsAsTheyStand(LoanTerms? kept, LoanProgress Function() progress) =>
    kept?.prepay?.kind == LoanPrepay.shorten
    ? progress().term ?? kept?.months
    : kept?.months;

/// The prepayment's choice the form keeps with the terms: as kept while
/// the terms it was made on are not [changed]; a shortened term's also
/// across a change of the rate alone ([rateOnly], review 84, 1), the bank
/// keeping the payment and the term following what is owed.
LoanPrepayChoice? choiceKept(
  LoanTerms? kept, {
  required bool changed,
  required bool rateOnly,
}) => !changed || (rateOnly && kept?.prepay?.kind == LoanPrepay.shorten)
    ? kept?.prepay
    : null;

extension LoanPeriodsFields on AccountForm {
  LoanPeriods get _state => _periodsOf[this] ??= LoanPeriods(
    balances: ledger.balanceService,
    loan: old,
    kept: switch (old) {
      final old? => ledger.loanOf(old.id)?.anchor,
      null => null,
    },
    today: ledger.today,
  );

  /// 目前已繳幾期 as typed ([LoanPeriods.typed]).
  String get periods => _state.typed;
  set periods(String typed) => _state.typed = typed;
  bool get periodsAsLeft => _state.asLeft;

  /// Types the count as the periods left instead, or back.
  void turnPeriods() => _state.turn(typedMonths);

  /// The count as typed, whichever way; null when it is no number.
  int? get periodsTyped => AccountForm.wholeOf(periods);

  /// The periods paid as typed ([LoanPeriods.paid]).
  int? get typedPeriods => _state.paid(typedMonths);

  /// What is wrong with the count as typed; null when it is fine or empty.
  String? get periodsProblem =>
      loan && periods.trim().isNotEmpty && typedPeriods == null
      ? LoanFormWords.periodsBad
      : null;

  /// The count the payments give, shown while none is typed.
  int get inferredPeriods => _state.inferred(loanTerms, start);

  /// The count kept with the terms ([LoanPeriods.anchor]).
  LoanAnchor? get keptAnchor => _state.anchor(typedMonths);

  /// [monthsAsTheyStand] of the loan opened; null for a new one.
  int? get monthsStanding => switch (old) {
    final old? => monthsAsTheyStand(
      ledger.loanOf(old.id),
      () => LoanProgress.of(ledger.balanceService.loanStanding(old)),
    ),
    null => null,
  };

  /// Whether the loan's rate, months (against [monthsStanding]) or way of
  /// paying back differ from those kept; never for a new loan.
  bool get loanTermsChanged {
    final account = old;
    if (account == null) return false;
    return ledger.loanOf(account.id)?.rate != typedRate ||
        monthsStanding != typedMonths ||
        !sameRepay;
  }

  /// Whether the way of paying back is the one kept.
  bool get sameRepay =>
      (switch (old) {
            final old? => ledger.loanOf(old.id)?.repay,
            null => null,
          } ??
          LoanRepay.even) ==
      repay;
}

/// The count's field of each form, kept beside it.
final _periodsOf = Expando<LoanPeriods>();
