import 'package:design/words/words.dart';

import '../../../core/ledger/ledger.dart';
import '../../../core/messages/validation_messages.dart';
import 'compose_form.dart';

// A transfer: its two ends, and what each holds once it is made.

extension TransferFields on ComposeForm {
  /// The category a transfer's fee is spending under: a payment into a
  /// loan pays interest (D131, [loanInterestOf]); any other, the
  /// [feeCategory] it always had (null). A transfer opened again keeps
  /// what its fee was under while it goes to the same account with the
  /// same fee: an old payment's bank fee is not turned into interest
  /// (review 62, 6).
  String? get feeAs {
    if (editing case final old?
        when old.type == EntryType.transfer && old.to == to && old.fee == fee) {
      return old.feeAs;
    }
    return ledger.account(to).kind == AccountKind.loan
        ? _loanInterest.name
        : null;
  }

  /// [loanInterestOf] the loan paid into, worked out once for it.
  ({String? name, Category? add}) get _loanInterest {
    if (_interestOf[this] case (final loan, final pick) when loan == to) {
      return pick;
    }
    final pick = loanInterestOf(
      ledger.categories,
      ledger.entries,
      loan: to,
      today: ledger.today,
    );
    _interestOf[this] = (to, pick);
    return pick;
  }

  /// For a repayment into a loan: the period it pays (D144), as the
  /// draft or the entry opened has it until the person changes it.
  int? get loanPeriod => switch (_loanOf[this]) {
    final kept? => kept.period,
    null => (editing ?? draft)?.loanPeriod,
  };
  set loanPeriod(int? period) =>
      _loanOf[this] = (period: period, prepay: _loanOf[this]?.prepay);

  /// For a repayment that prepays a loan: what the person chose it does
  /// (D145); null until chosen.
  LoanPrepay? get prepay => _loanOf[this]?.prepay;
  set prepay(LoanPrepay? kind) =>
      _loanOf[this] = (period: loanPeriod, prepay: kind);

  /// What stops a prepayment being saved: no choice made yet (D145).
  String? get prepayProblem =>
      prepaid != null && prepay == null ? LoanFormWords.prepayAsk : null;

  /// Whether the transfer is a repayment into a loan.
  bool get repaysLoan =>
      mode == ComposeMode.transfer &&
      ledger.accounts.contains(to) &&
      ledger.account(to).kind == AccountKind.loan;

  /// The principal beyond what the periods up to [loanPeriod] ask, when
  /// a new repayment prepays the loan (D145): then it asks whether that
  /// shortens the term or lowers the payment. Null otherwise, and for a
  /// repayment opened again, already counted in the loan.
  int? get prepaid {
    final period = loanPeriod;
    if (!repaysLoan || period == null || editing != null) return null;
    return ledger.balanceService
        .loanProgress(ledger.account(to))
        .prepaidBy(amount, period);
  }

  /// The loan's terms once this repayment's prepayment is saved as
  /// [prepay] chose (D145): shortened, fewer months at the payment kept;
  /// lowered, the same months. Null when nothing is prepaid or chosen.
  LoanTerms? get prepaidTerms {
    final kind = prepay;
    final period = loanPeriod;
    if (kind == null || period == null || prepaid == null) return null;
    final loan = ledger.account(to);
    final after = ledger.balanceService
        .loanProgress(loan)
        .afterPrepay(kind, principal: amount, period: period, day: date);
    if (after == null) return null;
    final kept = ledger.loanOf(to);
    return LoanTerms(
      rate: kept?.rate,
      months: after.months,
      repay: kept?.repay,
      payFrom: kept?.payFrom,
      start: kept?.start,
      changedOn: after.months == kept?.months ? kept?.changedOn : date,
      anchor: kept?.anchor,
      prepay: after.choice,
    );
  }

  /// The loan whose terms the save changes with a prepayment's choice
  /// ([prepaidTerms], D145), and the change; null when none is made.
  Account? get prepaidLoan => prepaidTerms == null ? null : ledger.account(to);
  ({LoanTerms? to})? get prepaidUpdate => switch (prepaidTerms) {
    final terms? => (to: terms),
    null => null,
  };

  /// What the fee is called: 利息 on a payment into a loan, else 手續費.
  String get feeLabel => feeAs == null ? Words.fee : Words.interest;

  /// What the account paid from holds once the transfer is made: less
  /// the amount and any fee.
  int get fromAfter =>
      ledger.balanceService.balance(account) - amount - (takesFee ? fee : 0);

  /// What the account paid into holds once the transfer is made: more
  /// what arrives, in its own currency when they differ.
  int get toAfter =>
      ledger.balanceService.balance(to) +
      (crossing ? receivedValue ?? 0 : amount);

  /// Pays from [id] instead; an amount received was in the other end's
  /// terms, so it is worked out again.
  void setFrom(String id) {
    account = id;
    received = null;
  }

  /// Pays into [id] instead, as [setFrom] does.
  void setTo(String id) {
    to = id;
    received = null;
  }
}

/// The spending category of [loan]'s interest in a book of [categories]
/// and [entries] by [today] ([loanInterestCategory]): its name, and the
/// category to make with the save when the book has none yet.
({String? name, Category? add}) loanInterestOf(
  CategoryReader categories,
  EntryReader entries, {
  required String loan,
  required DateTime today,
}) => loanInterestCategory(
  (name) {
    final found = categories.byName(name);
    return found.id.isEmpty ? null : found;
  },
  // Exception to as-of-today: one dated ahead is passed over in it.
  entries.all.reversed,
  loan: loan,
  today: today,
);

/// A repayment's period and prepayment choice as the person set them on
/// a form.
final _loanOf = Expando<({int? period, LoanPrepay? prepay})>();

/// The interest pick of a form, by the loan it was worked out for: the
/// book does not change while the form is open, so a rebuild does not
/// look through it again.
final _interestOf = Expando<(String, ({String? name, Category? add}))>();

/// The categories [made]'s fees go under that a book of [categories] and
/// [entries] by [today] has none of yet: a loan repayment's interest the
/// first time one is saved (D131), made in the same save (review 62, 8).
/// Looked up again here, once, should one have been added since.
List<Category> feeCategoriesOf(
  CategoryReader categories,
  EntryReader entries,
  List<Entry> made, {
  required DateTime today,
}) {
  for (final e in made) {
    final (loan, kept) = (e.to, e.feeAs);
    if (loan == null || kept == null) continue;
    final add = loanInterestOf(
      categories,
      entries,
      loan: loan,
      today: today,
    ).add;
    if (add != null && add.name == kept) return [add];
  }
  return const [];
}

/// [feeCategoriesOf] in the book of [form], as its save writes [made].
List<Category> feeCategoriesFor(ComposeForm form, List<Entry> made) =>
    feeCategoriesOf(
      form.ledger.categories,
      form.ledger.entries,
      made,
      today: form.ledger.today,
    );
