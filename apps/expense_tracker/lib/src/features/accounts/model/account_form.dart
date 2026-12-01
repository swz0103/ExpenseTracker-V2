// Exception to file length: the one model of the account editor, every
// kind's fields and what each asks of the others (a loan's terms, its
// plan and its 開始日 among them), read as one form.
// Exception to models take what they use: the account form is the page's
// state; it reads balances and writes accounts and entries (ADR-0013).

import 'package:core/foundation_values.dart' show Currency;
import 'package:core/money/amount_parser.dart';
import 'package:domain/credit_cards.dart' show CardSchedule;

import 'package:design/display/amount.dart';

import '../../../core/ledger/ledger.dart';
import '../../../core/messages/amount_messages.dart';
import '../../../core/messages/validation_messages.dart';

import 'package:ledger_loans/calc/loan_plan.dart';
import 'package:ledger_loans/model/rate.dart';
import 'package:ledger_trade_costs/calc/broker_discount.dart';

import '../../../core/messages/trade_messages.dart';
import '../../../core/messages/flow_messages.dart';
import 'reconcile.dart' show countedBalance, reconcile, reconcileNote;

/// What the account form holds while it is filled in, and what saving
/// it does to the ledger: a new account, or the changes to [old] with
/// its balance set to what was typed. The screen only shows it.
final class AccountForm {
  AccountForm(this.ledger, {this.old})
    : name = old?.name ?? '',
      balance = _startBalance(ledger, old),
      opening = _startOpening(old),
      _balanceAtOpen = _startBalance(ledger, old),
      _openingAtOpen = _startOpening(old),
      limit = '${old?.limit ?? ''}',
      kind = old?.kind ?? AccountKind.bank,
      icon = old?.icon,
      closing = old?.closingDay ?? CardSchedule.defaultClosingDay,
      due = old?.dueDay ?? CardSchedule.defaultDueDay,
      counted = old?.inNetWorth ?? true,
      currency = old?.currency ?? homeCode,
      principal = '${old?.principal ?? ''}',
      color = old?.color,
      rate = rateText(_termsOf(ledger, old)?.rate),
      months = '${_termsOf(ledger, old)?.months ?? ''}',
      repay = _termsOf(ledger, old)?.repay ?? LoanRepay.even,
      payFrom = _termsOf(ledger, old)?.payFrom,
      start = old == null ? null : ledger.balanceService.loanStart(old),
      periods = _startPeriods(ledger, old),
      _periodsAtOpen = _startPeriods(ledger, old),
      discount = discountTyped(old?.brokerDiscount);

  final Ledger ledger;

  /// The terms [old]'s loan keeps (D142); null for a new account.
  static LoanTerms? _termsOf(Ledger ledger, Account? old) =>
      old == null ? null : ledger.loanOf(old.id);

  /// [old]'s own count of periods paid as of today (D144); empty when it
  /// has none, its count then worked out from its payments.
  static String _startPeriods(Ledger ledger, Account? old) {
    if (old == null || ledger.loanOf(old.id)?.anchor == null) return '';
    return '${ledger.balanceService.loanProgress(old).periodsPaid}';
  }

  /// The count as it was when the form opened: left so, the loan keeps
  /// the count it had, from the day it was given.
  final String _periodsAtOpen;

  /// The balance as it was when the form opened: left so, saving neither
  /// adjusts it nor sets it.
  final String _balanceAtOpen;

  /// The opening as it was when the form opened.
  final String _openingAtOpen;

  /// Every field as typed or chosen, to tell whether the form changed
  /// since it opened (D83).
  List<Object?> get fields => [
    name,
    balance,
    opening,
    limit,
    kind,
    icon,
    closing,
    due,
    counted,
    currency,
    principal,
    color,
    rate,
    months,
    repay,
    payFrom,
    start,
    periods,
    periodsAsLeft,
    discount,
    fundInto,
  ];

  /// The account being changed; null for a new one.
  final Account? old;

  String name;

  /// The balance as typed: what is owed, for a card or loan.
  String balance;

  /// The opening as typed, what was owed at the start for a card or
  /// loan (D134): what the account held before its first record.
  String opening;

  /// A card's credit limit as typed.
  String limit;
  AccountKind kind;
  String? icon;
  int closing;
  int due;

  /// Whether the account counts in net worth.
  bool counted;

  /// Chosen when the account is opened; fixed after that.
  String currency;

  /// A loan's amount when taken out, as typed.
  String principal;

  /// The colour picked; null keeps the kind's.
  int? color;

  /// A loan's yearly rate in percent and its months as typed, how it is
  /// paid back and the account it is paid from.
  String rate;
  String months;
  LoanRepay repay;
  String? payFrom;

  /// A loan's 開始日, the day of its first payment, as chosen (D135):
  /// as its terms keep it, else the first payment into it; null for a
  /// new loan until chosen, which then starts at its first payment.
  DateTime? start;

  /// 目前已繳幾期 as typed (D144), or the periods left when
  /// [periodsAsLeft]; empty leaves the count to the payments.
  String periods;
  bool periodsAsLeft = false;

  /// Types the count as the periods left instead, or back, the typed
  /// count turned the other way while the months are known.
  void turnPeriods() {
    final paid = typedPeriods;
    periodsAsLeft = !periodsAsLeft;
    final term = typedMonths;
    if (paid != null && term != null) {
      periods = '${periodsAsLeft ? term - paid : paid}';
    }
  }

  /// The periods paid as typed; null while none is typed or what is
  /// typed is no count from nothing to the months ([periodsProblem]).
  /// The count as typed, whichever way; null when it is no number.
  int? get periodsTyped => _whole(periods);

  int? get typedPeriods {
    final n = periodsTyped;
    final term = typedMonths;
    if (n == null || n < 0 || (term != null && n > term)) return null;
    if (!periodsAsLeft) return n;
    return term == null ? null : term - n;
  }

  /// What is wrong with the count as typed; null when it is fine or empty.
  String? get periodsProblem =>
      loan && periods.trim().isNotEmpty && typedPeriods == null
      ? LoanFormWords.periodsBad
      : null;

  /// The count the payments give, shown while none is typed.
  int get inferredPeriods => switch (old) {
    final old? =>
      ledger.balanceService
          .loanProgress(old, terms: loanTerms, start: start)
          .periodsPaid,
    null => 0,
  };

  /// The count kept with the terms: as it was when left as opened, none
  /// once emptied, else the one typed, from today.
  LoanAnchor? get _anchor {
    final kept = old == null ? null : ledger.loanOf(old!.id)?.anchor;
    if (!periodsAsLeft && periods.trim() == _periodsAtOpen) return kept;
    if (periods.trim().isEmpty) return null;
    final paid = typedPeriods;
    return paid == null ? kept : (periods: paid, asOf: ledger.today);
  }

  /// The first payment into the loan being changed; null for a new one
  /// or one with none yet. [start] is no later than it.
  DateTime? get firstPaid =>
      old == null ? null : ledger.balanceService.loanFirstPaid(old!.id);

  /// What is wrong with [start]: after the first payment into the loan,
  /// whose schedule would then count that payment as made early.
  String? get startProblem {
    final chosen = start;
    final first = firstPaid;
    if (!loan || chosen == null || first == null) return null;
    return chosen.isAfter(first) ? LoanFormWords.startAfterFirstPaid : null;
  }

  /// [start] as kept on the terms: null while it is the first payment and
  /// the terms kept none, so it moves with that payment as before.
  DateTime? get _keptStart {
    final chosen = start;
    if (chosen == null) return null;
    if (_termsOf(ledger, old)?.start == null && chosen == firstPaid) {
      return null;
    }
    return chosen;
  }

  /// The account's own broker discount as typed (0.6, 2.8 折); empty
  /// takes the phone-wide one.
  String discount;

  /// Whether the account can pay for or receive a trade, and so keeps a
  /// broker discount of its own: an account of money in NT\$, not a card,
  /// loan or person.
  bool get trades =>
      !kind.isDebt &&
      kind != AccountKind.receivable &&
      (old?.currency ?? (foreignAllowed ? currency : homeCode)) == homeCode;

  /// The discount as typed, read against `BrokerDiscountRange`.
  DiscountReading get _discountRead => readBrokerDiscount(discount);

  /// The account's own broker discount, in basis points; null when left
  /// empty, not typed right ([discountProblem]) or not an account that
  /// trades.
  int? get typedDiscount => trades && discount.trim().isNotEmpty
      ? switch (_discountRead) {
          DiscountRead(:final basisPoints) => basisPoints,
          _ => null,
        }
      : null;

  /// What is wrong with the discount as typed; null when it is fine or
  /// left empty.
  String? get discountProblem => !trades || discount.trim().isEmpty
      ? null
      : switch (_discountRead) {
          DiscountRead() => null,
          DiscountOutOfRange() => BrokerDiscountText.outOfRange,
          DiscountUnreadable() => BrokerDiscountText.unreadable,
        };

  int? get typedRate => loan ? rateOf(rate) : null;

  /// A whole number as typed; null for anything else.
  static int? _whole(String typed) => int.tryParse(typed.trim());

  int? get typedMonths {
    final n = _whole(months);
    return loan && n != null && n > 0 ? n : null;
  }

  /// The loan's terms as typed; null for any other account.
  LoanTerms? get loanTerms => loan
      ? LoanTerms(
          rate: typedRate,
          months: typedMonths,
          repay: repay,
          payFrom: payFrom,
          start: _keptStart,
          changedOn: _changedOn,
          anchor: _anchor,
          // A prepayment's choice holds while the terms it was made on do.
          prepay: _termsChanged
              ? null
              : old == null
              ? null
              : ledger.loanOf(old!.id)?.prepay,
        )
      : null;

  bool get _termsChanged {
    final account = old;
    if (account == null) return false;
    final kept = ledger.loanOf(account.id);
    return kept?.rate != typedRate ||
        kept?.months != typedMonths ||
        (kept?.repay ?? LoanRepay.even) != repay;
  }

  /// The day the loan's terms last changed (review 76, 2): today when
  /// its rate, months or way of paying back differ from those kept, else
  /// as kept; null for a new loan, whose terms hold from its start.
  DateTime? get _changedOn {
    final account = old;
    if (account == null) return null;
    return _termsChanged ? ledger.today : ledger.loanOf(account.id)?.changedOn;
  }

  /// What the loan as typed costs; null while something is missing.
  LoanPlan? get plan => switch (old) {
    // A loan being changed: on what it still owes over the months left
    // (review 53, 2), the new rate applying to that.
    // From the 開始日 as chosen (D135), and from the day the terms change
    // as saving would keep it, as the loan's page counts (review 76, 2).
    // The count as typed (D144) or worked out, as the loan's page reads
    // it.
    final old? when start != null || _anchor != null =>
      ledger.balanceService
          .loanProgress(
            old,
            terms: loanTerms,
            start: start,
            borrowed: typedPrincipal,
          )
          .plan,
    _ => loanPlan(
      amount: typedPrincipal ?? (typedBalance == null ? null : -typedBalance!),
      rate: typedRate,
      months: typedMonths,
      repay: repay,
    ),
  };

  /// The account a new loan's money went into; null when only the debt
  /// is kept.
  String? fundInto;

  /// A debt is shown as what is owed: a card at −500 reads 500, and one
  /// overpaid by 300 reads −300.
  static String _startBalance(Ledger ledger, Account? account) {
    if (account == null) return '';
    final balance = ledger.balanceService.balance(account.id);
    return plainIn(account.kind.isDebt ? -balance : balance, account.currency);
  }

  /// [account]'s opening as its field shows it: what is owed, for a
  /// card or loan.
  static String _startOpening(Account? account) {
    if (account == null) return '';
    final opening = account.opening;
    return plainIn(account.kind.isDebt ? -opening : opening, account.currency);
  }

  /// Whether the 期初餘額 field is shown (D134): on an account with
  /// records in the book, where 目前餘額 writes a 對帳調整 instead. A new
  /// account's 目前餘額 is its opening.
  bool get opensApart {
    final before = old;
    return before != null && ledger.accountCommands.inBook(before.id);
  }

  /// Whether the book has records dated before [old]'s first one (D134):
  /// one more written back to then changes 目前餘額, which the opening
  /// can be changed to keep. Against the book's first day, which it
  /// keeps: read on each rebuild of the form, it does not look through
  /// the book (review 69, 3).
  bool get backdatedAhead {
    final before = old;
    if (before == null) return false;
    // Exception to as-of-today: a record of any day may be older than the account's first.
    final own = ledger.entries.ofAccount(before.id);
    final bookFirst = ledger.entries.firstDate;
    if (own.isEmpty || bookFirst == null) return false;
    return bookFirst.isBefore(own.first.date);
  }

  /// Whether the balance was typed over since the form opened.
  bool get _balanceTyped => balance != _balanceAtOpen;

  /// Whether the opening was typed over since the form opened.
  bool get _openingTyped => opensApart && opening != _openingAtOpen;

  /// What is wrong with the opening as typed: not an amount, or typed
  /// with the balance at once (each moves the other).
  String? get openingProblem {
    if (!_openingTyped) return null;
    if (_balanceTyped) return OpeningWords.bothChanged;
    return typedProblem(
      parseAmount(opening, scale: Currency.scaleOf(_balanceCurrency)),
    );
  }

  /// The opening typed, in the ledger's sign; null when not changed.
  int? get typedOpening {
    if (!_openingTyped || openingProblem != null) return null;
    final typed = _amountOf(opening, _balanceCurrency) ?? 0;
    return kind.isDebt ? -typed : typed;
  }

  /// Whether the account's kind can no longer change: entries, deleted
  /// ones that may come back or recurring items name it, kept by the
  /// rules of its kind (D125).
  bool get kindLocked {
    final before = old;
    return before != null && ledger.accountCommands.isUsed(before.id);
  }

  /// Whether [next] is offered: a card or loan is kept in NT\$ only, so
  /// an account kept in another currency is never turned into one.
  bool kindOffered(AccountKind next) {
    final before = old;
    return before == null || !next.isDebt || before.currency == homeCode;
  }

  /// Whether picking [next] asks first: an account already kept, with
  /// nothing naming it, starts its balance and rules over (D125).
  bool asksBeforeKind(AccountKind next) =>
      old != null && next != kind && !kindLocked && kindOffered(next);

  /// The kind agreed to through [changeKind], for an account already
  /// kept: a kind set any other way is not saved (D125).
  AccountKind? _kindAgreed;

  /// The kind picked. An account already kept starts over as the new
  /// kind (D125): no balance, no credit limit, the usual billing days,
  /// and in NT\$ when the kind is kept in NT\$ only. One with records
  /// keeps its kind ([kindLocked]).
  void changeKind(AccountKind next) {
    if (next == kind || kindLocked || !kindOffered(next)) return;
    kind = next;
    if (old == null) return;
    _kindAgreed = next;
    balance = '0';
    limit = '';
    closing = 1;
    due = 15;
    if (!foreignAllowed) currency = homeCode;
  }

  /// Cards and loans are kept in NT$.
  bool get foreignAllowed => !kind.isDebt;

  bool get card => kind == AccountKind.card;

  bool get loan => kind == AccountKind.loan;

  /// Why the account cannot be saved yet; null when it can: the ledger's
  /// write rules, which the save asks again (a loan's rate below nothing,
  /// D116, or above 100%, D118, among them), then the rate, credit limit
  /// and discount as typed. A kind changed on an account already kept
  /// only as [changeKind] changes it (D125).
  String? get problem {
    final account = build();
    final found = accountIssues(
      name: account.name,
      closingDay: account.closingDay,
      dueDay: account.dueDay,
      limit: account.limit,
      // As typed, with its sign and past 100%: 「-2」 and 「120」 are
      // refused, not kept as no rate.
      loanRate: switch (_rateRead) {
        RateRead(:final hundredths) => hundredths,
        _ => null,
      },
    );
    final before = old;
    if (found.isEmpty && before != null && kind != before.kind) {
      if (kindLocked) return kindChangeInUseWords;
      // Not asked first, so its balance was never started over.
      if (kind != _kindAgreed || !kindOffered(kind)) return kindNotAgreedWords;
    }
    return found.isEmpty
        ? balanceProblem ??
              openingProblem ??
              rateProblem ??
              startProblem ??
              periodsProblem ??
              limitProblem ??
              discountProblem
        : validationMessage(found.first);
  }

  /// The loan's rate as typed; null when left empty or not a loan.
  RateReading? get _rateRead =>
      loan && rate.trim().isNotEmpty ? readRate(rate) : null;

  /// What is wrong with the loan's rate as typed when it is no number:
  /// 「abc」 is said so rather than kept as no rate (D118); nor is
  /// 「0.004」, less than the least rate kept (review 33). Null when it is
  /// a number or left empty.
  String? get rateProblem => switch (_rateRead) {
    RateUnreadable() => loanRateUnreadable,
    RateTooSmall() => loanRateTooSmall,
    _ => null,
  };

  /// What is wrong with the card's credit limit as typed: 80,000 and
  /// 80000.0 are 80,000, but 8萬 or 1.234,5 is not a limit, and is said
  /// so rather than kept as no limit. Null when it is fine or left empty.
  String? get limitProblem => card ? typedProblem(_limitTyped) : null;

  /// The card's credit limit as typed; null when left empty or not a
  /// limit ([limitProblem]).
  int? get typedLimit => card ? _limitTyped.minorOrNull : null;

  AmountResult get _limitTyped =>
      parseAmount(limit, scale: Currency.scaleOf(homeCode));

  /// What is wrong with the balance as typed: 1000.5 on an NT\$ account,
  /// 8萬 or 1.234,5 is not a balance, and is said so rather than kept as
  /// none (review 43 3). Null when it is fine or left empty.
  String? get balanceProblem => typedProblem(
    parseAmount(balance, scale: Currency.scaleOf(_balanceCurrency)),
  );

  /// The currency the balance is typed in: cards and loans in NT\$.
  String get _balanceCurrency => foreignAllowed ? currency : homeCode;

  /// [text] in minor units of [code], exactly as typed; null when it is
  /// empty or not an amount.
  static int? _amountOf(String text, String code) =>
      parseAmount(text, scale: Currency.scaleOf(code)).minorOrNull;

  /// The balance typed, in the ledger's sign; null when left empty, which
  /// keeps the balance of an account being changed.
  int? get typedBalance {
    final typed =
        _amountOf(balance, _balanceCurrency) ??
        (loan && old == null ? typedPrincipal : null);
    if (typed == null) return null;
    return kind.isDebt ? -typed : typed;
  }

  /// What is owed on a loan as typed, in NT\$; null when left empty.
  int? get typedOwed => _amountOf(balance, homeCode);

  /// A loan's amount when taken out, from what was typed; null when left
  /// empty or not a loan.
  int? get typedPrincipal => loan ? _amountOf(principal, homeCode) : null;

  /// The place after every placed account, so a new one comes last on
  /// 我的帳戶; null while none has been placed.
  int? get _nextPlace {
    int? last;
    for (final a in ledger.accounts.all) {
      final place = a.place;
      if (place != null && (last == null || place > last)) last = place;
    }
    return last == null ? null : last + 1;
  }

  /// A new loan whose money went into [fundInto] opens at nothing owed;
  /// the transfer [save] adds then sets what is owed.
  bool get _funded => old == null && loan && fundInto != null;

  /// The account as the form now stands.
  Account build() {
    final before = old;
    final terms = (
      closingDay: card ? closing : null,
      dueDay: card || loan ? due : null,
      limit: typedLimit,
    );
    if (before == null) {
      return Account(
        ledger.newId(),
        name.trim(),
        kind,
        _funded ? 0 : typedBalance ?? 0,
        icon: icon,
        closingDay: terms.closingDay,
        dueDay: terms.dueDay,
        limit: terms.limit,
        inNetWorth: counted,
        currency: foreignAllowed ? currency : homeCode,
        principal: typedPrincipal,
        color: color,
        place: kind == AccountKind.loan || kind == AccountKind.receivable
            ? null
            : _nextPlace,
        brokerDiscount: typedDiscount,
      );
    }
    return Account(
      before.id,
      name.trim(),
      kind,
      typedOpening ?? before.opening,
      icon: icon,
      closingDay: terms.closingDay,
      dueDay: terms.dueDay,
      limit: terms.limit,
      archived: before.archived,
      inNetWorth: counted,
      // An account starting over as a card or loan (D125) is in NT\$.
      currency: foreignAllowed ? before.currency : homeCode,
      closes: before.closes,
      history: before.history,
      principal: typedPrincipal,
      color: color,
      place: before.place,
      brokerDiscount: typedDiscount,
    );
  }

  /// Writes the account to the ledger; false when it cannot be saved.
  bool save() {
    if (problem != null) return false;
    final account = build();
    if (old == null) {
      ledger.accountCommands.addAccount(account, loan: loanTerms);
      final into = fundInto;
      final owed = typedBalance;
      if (_funded && into != null && owed != null && owed < 0) {
        ledger.entryCommands.add(
          TransferDrafts.between(
            id: ledger.newId(),
            date: ledger.today,
            amount: -owed,
            from: account.id,
            note: '${account.name}撥款',
            to: into,
          ),
        );
      }
      return true;
    }
    final adjustment = _adjustment(account, id: ledger.newId());
    if (adjustment != null) {
      // One change: the account and the gap, or neither.
      ledger.entryCommands.save(
        [adjustment],
        updating: ledger.accountCommands.checked(
          account,
          loan: (to: loanTerms),
        ),
        updatingLoan: (to: loanTerms),
      );
      return true;
    }
    ledger.accountCommands.updateAccount(account, loan: (to: loanTerms));
    // A changed opening moves the balance with it (D134), as the
    // balance left as it opened does not set it back.
    if (typedOpening != null || !_balanceTyped) return true;
    final typed = typedBalance;
    if (typed != null && typed != ledger.balanceService.balance(account.id)) {
      ledger.accountCommands.setBalance(account.id, typed);
    }
    return true;
  }

  /// The 對帳調整 saving writes for the balance typed (D130): an account
  /// with records in the book keeps its past, so the difference is an
  /// entry dated today, as 對帳 writes it, and no statement closed nor
  /// month gone by moves (review 51 1). Null for one with none, a
  /// recurring item or the trash not counting (review 61 3), or in
  /// another currency (no adjustment without a rate): its opening moves.
  Entry? _adjustment(Account account, {required String id}) {
    final typed = typedBalance;
    if (old == null || typed == null || !_balanceTyped) return null;
    if (typed == ledger.balanceService.balance(account.id)) return null;
    if (!ledger.accountCommands.inBook(account.id)) return null;
    return reconcile(
      ledger.balanceService,
      account,
      countedBalance(account, typed),
      id: id,
      today: ledger.today,
    );
  }

  /// The line under the balance when saving writes a 對帳調整, signed by
  /// how the field changes; null when it moves the opening instead.
  String? get adjustmentAhead {
    if (old == null || problem != null) return null;
    final entry = _adjustment(build(), id: '');
    if (entry == null) return null;
    // Signed as the field changes (review 63, 2): typing 1,500 where a
    // card owes 1,000 is +500, though the entry is spending.
    final change = typedBalance! - ledger.balanceService.balance(old!.id);
    final sign = (kind.isDebt ? -change : change) < 0 ? '−' : '+';
    return FlowWords.reconcileAhead(
      reconcileNote,
      '$sign${amountIn(entry.amount, currency)}',
    );
  }

  /// The transfer that settles [account] before it is archived: what is
  /// left once what is dated ahead has come moves to [into], or a debt is
  /// paid from it, on the day of the last entry dated ahead or today when
  /// none is (D120).
  static Entry settlement(Ledger ledger, Account account, String into) {
    final balances = ledger.balanceService;
    final left = balances.finalBalance(account.id);
    return TransferDrafts.between(
      id: ledger.newId(),
      date: balances.lastDayAhead(account.id),
      amount: left.abs(),
      from: left > 0 ? account.id : into,
      note: '${account.name}結清',
      to: left > 0 ? into : account.id,
    );
  }
}
