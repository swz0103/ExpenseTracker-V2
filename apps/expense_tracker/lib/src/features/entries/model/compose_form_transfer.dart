import 'package:design/words/words.dart';
import 'package:ledger_loans/ledger_loans.dart' show LoanProgress;

import '../../../core/ledger/ledger.dart';
import '../../../core/messages/validation_messages.dart';
import 'compose_form.dart';

// A transfer: its two ends, and what each holds once it is made.

extension TransferFields on ComposeForm {
  /// Where a new transfer starts (A56, F16): from the main account, or
  /// when that one has nothing in it the first that does, one in NT$
  /// before others; to the next one in its currency.
  void startEnds() {
    final open = [
      for (final a in startAccounts)
        if (a.kind != AccountKind.receivable) a,
    ];
    if (open.isEmpty) return;
    bool holds(Account a) =>
        !a.kind.isDebt && ledger.balanceService.balance(a.id) > 0;
    final main = ledger.accounts.main;
    final from =
        open.where((a) => a.id == main && holds(a)).firstOrNull ??
        open.where((a) => a.currency == homeCode && holds(a)).firstOrNull ??
        open.where(holds).firstOrNull ??
        open.first;
    account = from.id;
    final others = [
      for (final a in open)
        if (a.id != from.id) a,
    ];
    if (others.isEmpty) return;
    to =
        (others.where((a) => a.currency == from.currency).firstOrNull ??
                others.first)
            .id;
  }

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

  /// For a repayment into a loan: the period it pays (D144). As the
  /// person set it for this loan; else as the entry opened or the draft
  /// has it, while it goes to the same loan; else, for a new repayment,
  /// the loan's next period when it is known
  /// ([LoanProgress.knownNextPeriod]), as the 記一筆還款 draft proposes it
  /// (review 82, 1), when the amount pays one: half a period's principal or more
  /// (review 84, 5). A small extra, or the second part of a split
  /// payment, proposes none, so the count reads it as one that says none.
  /// An entry opened again proposes none: the count reads it in the order
  /// of its day.
  int? get loanPeriod {
    if (_loanOf[this] case (:final loan, :final period, :final forAmount)
        when loan == to && (forAmount == null || forAmount == amount)) {
      return period;
    }
    if (editing ?? draft case final opened? when opened.to == to) {
      if (editing != null || opened.loanPeriod != null) {
        return opened.loanPeriod;
      }
    }
    if (editing != null || !repaysLoan) return null;
    final progress = LoanProgress.of(
      ledger.balanceService.loanStanding(ledger.account(to)),
    );
    return progress.paysAPeriod(amount) ? progress.knownNextPeriod : null;
  }

  set loanPeriod(int? period) =>
      _loanOf[this] = (loan: to, period: period, forAmount: null);

  /// For a repayment that prepays a loan: what the person chose it does
  /// (D145); null until chosen, or once [plainRepay] is.
  LoanPrepay? get prepay => _answer?.kind;
  set prepay(LoanPrepay? kind) {
    _letDerivedGo();
    _prepayOf[this] = (
      loan: to,
      amount: amount,
      answer: (kind: kind, plain: false),
    );
  }

  /// Lets go a period 一般還款 worked out ([plainRepay]); one the person
  /// typed stays.
  void _letDerivedGo() {
    if (_loanOf[this]?.forAmount != null) _loanOf[this] = null;
  }

  /// Whether the person answered the prepayment's question 一般還款
  /// (review 82, 4): saved as a repayment, the loan's terms untouched.
  /// Answered for an amount of several periods, the period becomes the
  /// last it pays in full (review 84, 4: arrears caught up, or periods
  /// paid ahead), and the count steps by them all; the period can still
  /// be changed. That period holds for the amount it was worked out for
  /// (review 89, 2): another amount, or another answer, goes back to the
  /// period proposed for it.
  bool get plainRepay => _answer?.plain ?? false;
  set plainRepay(bool plain) {
    // A period the person typed for this loan stays (review 92, R92-7).
    final kept = _loanOf[this];
    final typed = kept != null && kept.loan == to && kept.forAmount == null;
    if (plain && repaysLoan && editing == null && !typed) {
      final progress = LoanProgress.of(
        ledger.balanceService.loanStanding(ledger.account(to)),
      );
      final periods = progress.periodsCoveredBy(amount);
      if (periods > 1) {
        _loanOf[this] = (
          loan: to,
          period: progress.nextPeriod - 1 + periods,
          forAmount: amount,
        );
      }
    } else {
      _letDerivedGo();
    }
    _prepayOf[this] = (
      loan: to,
      amount: amount,
      answer: (kind: null, plain: plain),
    );
  }

  /// The answer to the prepayment's question, while it is asked of the
  /// same loan and amount it was given for (review 82, 6): a change of
  /// either asks again.
  ({LoanPrepay? kind, bool plain})? get _answer => switch (_prepayOf[this]) {
    (:final loan, :final amount, :final answer)
        when loan == to && amount == this.amount && prepaid != null =>
      answer,
    _ => null,
  };

  /// What stops a prepayment being saved: no answer given yet (D145).
  String? get prepayProblem => prepaid != null && prepay == null && !plainRepay
      ? LoanFormWords.prepayAsk
      : null;

  /// Whether the transfer is a repayment into a loan.
  bool get repaysLoan =>
      mode == ComposeMode.transfer &&
      ledger.accounts.contains(to) &&
      ledger.account(to).kind == AccountKind.loan;

  /// The principal beyond what the periods up to [loanPeriod] ask, when
  /// a new repayment prepays the loan (D145): then it asks whether that
  /// shortens the term or lowers the payment. Null otherwise, and for a
  /// repayment opened again, already counted in the loan.
  ///
  /// Read as each change of the form is shown: once nothing is prepaid,
  /// an answer given is let go, so a prepayment again asks again (review
  /// 82, 6).
  int? get prepaid {
    final period = loanPeriod;
    final extra = !repaysLoan || period == null || editing != null
        ? null
        : LoanProgress.of(
            ledger.balanceService.loanStanding(ledger.account(to)),
          ).prepaidBy(amount, period);
    if (extra == null) _prepayOf[this] = null;
    return extra;
  }

  /// The loan's terms once this repayment's prepayment is saved as
  /// [prepay] chose (D145): the choice kept, the months as they are
  /// (review 82, 3), but for a 降低月付金 over a shortened term, whose
  /// shortening becomes the loan's months (review 84, 1: the bank lowers
  /// the payment over the months the shortening left). Null when nothing
  /// is prepaid or chosen, and for 一般還款.
  LoanTerms? get prepaidTerms {
    final kind = prepay;
    if (kind == null || prepaid == null) return null;
    final progress = LoanProgress.of(
      ledger.balanceService.loanStanding(ledger.account(to)),
    );
    final choice = progress.prepayChoice(kind, date);
    if (choice == null) return null;
    final kept = ledger.loanOf(to);
    final months = kind == LoanPrepay.lower && progress.shortened
        ? progress.term
        : kept?.months;
    return LoanTerms(
      rate: kept?.rate,
      months: months,
      repay: kept?.repay,
      payFrom: kept?.payFrom,
      start: kept?.start,
      // The shortened term written as the months is bookkeeping, not the
      // bank changing its terms: the change day stays (review 89, 3).
      changedOn: kept?.changedOn,
      anchor: kept?.anchor,
      prepay: choice,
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
  int get fromAfter => _before(account) - amount - (takesFee ? fee : 0);

  /// What the account paid into holds once the transfer is made: more
  /// what arrives, in its own currency when they differ.
  int get toAfter => _before(to) + (crossing ? receivedValue ?? 0 : amount);

  /// What [id] holds today without the entries the form was opened from:
  /// saving an edit replaces them, so they are not counted twice (ENT-06).
  /// Only one that counts today is in today's balance to take out; one
  /// dated ahead never was (review 109, R109-3).
  int _before(String id) {
    final balances = ledger.balanceService;
    var held = balances.balance(id);
    for (final opened in openedIds) {
      final was = ledger.entries.byId(opened);
      if (was != null && countsOn(was.date, ledger.today)) {
        held -= balances.effect(was, id);
      }
    }
    return held;
  }

  /// Pays from [id] instead; an amount received was in the other end's
  /// terms, so it is worked out again.
  void setFrom(String id) {
    pickAccount(id);
    received = null;
  }

  /// Pays into [id] instead, as [setFrom] does.
  void setTo(String id) {
    to = id;
    received = null;
    // Another loan counts its own periods (review 82, 6).
    _loanOf[this] = null;
    _prepayOf[this] = null;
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

/// A repayment's period as the person set it on a form, by the loan; or
/// as 一般還款 worked it out, for the amount it was worked out for.
final _loanOf = Expando<({String loan, int? period, int? forAmount})>();

/// A prepayment's answer as the person gave it on a form, by the loan
/// and the amount it was given for.
final _prepayOf =
    Expando<
      ({String loan, int amount, ({LoanPrepay? kind, bool plain}) answer})
    >();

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
