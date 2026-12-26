/// The app's loan probes of reviews 82, 84 and 89, with the values they
/// should read under D151: a repayment the composer books says the next
/// period (R82-1), one with none settles only a period due, else is
/// principal paid ahead; a prepayment's choice keeps
/// the months so deleting, reducing or undoing it changes the end with it
/// (R82-2, R82-3), 一般還款 leaves the terms as they are (R82-4), the
/// change day is not sealed (R82-5), and the form asks again for another
/// loan or amount (R82-6). The kernel's count is the app's throughout.
library;

import 'dart:math';

import 'package:expense_tracker/src/app/ledger_book.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/codec/record_json.dart';
import 'package:expense_tracker/src/core/ledger/persistence/ledger_data_source.dart';
import 'package:expense_tracker/src/features/accounts/model/account_form.dart';
import 'package:expense_tracker/src/features/accounts/model/account_form_periods.dart';
import 'package:expense_tracker/src/features/entries/model/compose_form.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_loans/ledger_loans.dart' show LoanProgress;
import 'package:ledger_loans/testing.dart' show progressOf;

final class _Nowhere implements LedgerDataSource {
  @override
  Future<void> keep(WriteBatch batch) async {}
  @override
  Future<Ledger> load() => throw UnimplementedError();
}

final _today = DateTime.utc(2026, 10, 4);

/// 120,000 at no interest over 12 months, 50,000 owed: 7 paid as of 9/1
/// by the person's count; a second loan beside it.
Ledger _book() => Ledger(
  today: _today,
  loans: {
    'car': LoanTerms(
      rate: 0,
      months: 12,
      repay: LoanRepay.even,
      start: DateTime.utc(2026, 3, 4),
      anchor: (periods: 7, asOf: DateTime.utc(2026, 9)),
    ),
    'home': LoanTerms(
      rate: 0,
      months: 24,
      repay: LoanRepay.even,
      start: DateTime.utc(2026, 9, 4),
      anchor: (periods: 1, asOf: DateTime.utc(2026, 9, 10)),
    ),
  },
  accounts: const [
    Account('bank', '銀行', AccountKind.bank, 500000),
    Account('car', '車貸', AccountKind.loan, -50000, principal: 120000),
    Account('home', '房貸', AccountKind.loan, -230000, principal: 240000),
  ],
  categories: starterCategories(),
  entries: const [],
  holdings: const [],
  budgets: const [],
  recurring: const [],
  dataSource: _Nowhere(),
);

Entry _paid(String id, int amount, {int? period}) => TransferDrafts.between(
  id: id,
  date: _today,
  from: 'bank',
  to: 'car',
  amount: amount,
  loanPeriod: period,
);

LoanProgress _car(Ledger ledger) =>
    LoanProgress.of(ledger.balanceService.loanStanding(ledger.account('car')));

/// The kernel's count of the loan page, through the book it reads.
void _sameInKernel(Ledger ledger) {
  final app = _car(ledger);
  final kernel = progressOf(
    LedgerBook(ledger).account('car'),
    app.owed!,
    _today,
  );
  expect(
    (kernel.periodsPaid, kernel.plan, kernel.term, kernel.paidAhead),
    (app.periodsPaid, app.plan, app.term, app.paidAhead),
  );
}

/// Saves [form] as the composer does.
void _save(ComposeForm form, {Iterable<String> replacing = const []}) =>
    form.ledger.entryCommands.save(
      form.buildAll(),
      replacing: replacing,
      updating: form.prepaidLoan,
      updatingLoan: form.prepaidUpdate,
    );

void main() {
  test('P1, D151: a transfer after period 8 pays period 9 as the composer '
      'books it; booked with no period and nothing due, it is held for '
      'period 9\'s day', () {
    // As the composer books it: the next period proposed and said.
    final booked = _book();
    booked.entryCommands.save([_paid('a', 10000, period: 8)]);
    final draft = ComposeForm(
      booked,
      type: EntryType.transfer,
      draft: booked.transferDrafts.payInto('car', amount: 10000),
    );
    expect(draft.loanPeriod, 9);
    _save(draft);
    final car9 = _car(booked);
    expect((car9.periodsPaid, car9.nextPeriod, car9.overdue), (9, 10, 0));
    expect(car9.plan, (first: 10000, last: 10000, interest: 0));
    _sameInKernel(booked);
    // With no period (an import, or an older app). The person's count, 7
    // by 9/1, is a period ahead of the calendar, so today, 10/4, is
    // period 9's day: the transfer settles it.
    final ledger = _book();
    ledger.entryCommands.save([_paid('a', 10000, period: 8)]);
    ledger.entryCommands.save([_paid('b', 10000)]);
    final car = _car(ledger);
    expect((car.periodsPaid, car.nextPeriod, car.overdue), (9, 10, 0));
    expect(car.paidAhead, 0);
    expect(car.plan, (first: 10000, last: 10000, interest: 0));
    expect(car.schedule!.length, 3);
    _sameInKernel(ledger);
    // Another 10,000 a month before period 10's day: held for it (預繳
    // 1 期), what is owed not lowered before then.
    ledger.entryCommands.save([_paid('d', 10000)]);
    final ahead = _car(ledger);
    expect((ahead.periodsPaid, ahead.paidAhead), (9, 1));
    expect(ahead.plan, (first: 10000, last: 10000, interest: 0));
    _sameInKernel(ledger);
    // While it is held, the composer proposes the first period not paid
    // nor paid ahead (review 99, 5).
    expect(ahead.nextPeriod, 11);
    final next = ComposeForm(
      ledger,
      type: EntryType.transfer,
      draft: ledger.transferDrafts.payInto('car', amount: 10000),
    );
    expect(next.loanPeriod, 11);
    // A small extra says no period and pays none: principal paid ahead.
    ledger.entryCommands.save([_paid('c', 1000)]);
    expect((_car(ledger).periodsPaid, _car(ledger).paidAhead), (9, 1));
    _sameInKernel(ledger);
    // A repayment opened again proposes none.
    final again = ComposeForm(
      ledger,
      type: EntryType.transfer,
      editing: ledger.entries.all.firstWhere((e) => e.id == 'b'),
    );
    expect(again.loanPeriod, isNull);
  });

  test('P2: 縮短年限 for a period stated below the count leaves the months '
      'what is owed asks', () {
    final ledger = _book();
    final form = ComposeForm(
      ledger,
      type: EntryType.transfer,
      draft: ledger.transferDrafts.repay(
        'car',
        principal: 30000,
        interest: 0,
        period: 5,
      ),
    );
    expect(form.prepaid, 20000);
    form.prepay = LoanPrepay.shorten;
    _save(form);
    final terms = ledger.loanOf('car')!;
    expect(terms.months, 12);
    expect(terms.prepay?.keep, 10000);
    final car = _car(ledger);
    expect((car.owed, car.periodsPaid), (20000, 7));
    expect([for (final p in car.schedule!) p.payment], [10000, 10000]);
    expect(car.term, 9);
    _sameInKernel(ledger);
  });

  test('P3: a 縮短年限 prepayment deleted, reduced or undone changes the '
      'end with it', () {
    final ledger = _book();
    final form = ComposeForm(
      ledger,
      type: EntryType.transfer,
      draft: ledger.transferDrafts.repay(
        'car',
        principal: 30000,
        interest: 0,
        period: 8,
      ),
    );
    form.prepay = LoanPrepay.shorten;
    _save(form);
    final p = ledger.entries.all.single;
    List<int> left() => [for (final x in _car(ledger).schedule!) x.payment];
    expect(left(), [10000, 10000]);
    expect(_car(ledger).term, 10);
    _sameInKernel(ledger);
    // Deleted: 50,000 at 10,000 a month, 5 months, no last that takes all.
    ledger.entryCommands.remove(p.id);
    expect(_car(ledger).owed, 50000);
    expect(left(), [10000, 10000, 10000, 10000, 10000]);
    expect(_car(ledger).term, 12);
    _sameInKernel(ledger);
    // Undone.
    expect(ledger.entryCommands.restore(p), isTrue);
    expect(left(), [10000, 10000]);
    _sameInKernel(ledger);
    // Reduced to one period's 10,000.
    ledger.entryCommands.save(
      [
        TransferDrafts.between(
          id: p.id,
          date: p.date,
          from: 'bank',
          to: 'car',
          amount: 10000,
          loanPeriod: 8,
        ),
      ],
      replacing: [p.id],
    );
    expect(left(), [10000, 10000, 10000, 10000]);
    _sameInKernel(ledger);
  });

  test('P5: a change day an app without the seal wrote is kept', () {
    final terms = LoanTerms(
      rate: 200,
      months: 120,
      changedOn: _today,
      prepay: (kind: LoanPrepay.shorten, on: _today, keep: 5000),
    );
    final json = accountToJson(
      Account('car', '車貸', AccountKind.loan, -120000),
      terms,
    );
    final changed = loanTermsFromJson({
      ...json,
      'rate': 250,
      'loanChangedOn': '2026-10-20',
    })!;
    expect(
      (changed.changedOn, changed.prepay),
      (DateTime.utc(2026, 10, 20), null),
    );
  });

  test('P6/R82-6: 一般還款 keeps the terms; another loan or amount asks '
      'again', () {
    final ledger = _book();
    ComposeForm repay() => ComposeForm(
      ledger,
      type: EntryType.transfer,
      draft: ledger.transferDrafts.repay(
        'car',
        principal: 30000,
        interest: 0,
        period: 8,
      ),
    );
    final form = repay();
    expect(form.prepayProblem, isNotNull);
    form.prepay = LoanPrepay.lower;
    expect(form.prepay, LoanPrepay.lower);
    // Below the threshold and back: asked again.
    form.amount = 10000;
    expect((form.prepaid, form.prepay), (null, null));
    form.amount = 30000;
    expect(form.prepay, isNull);
    expect(form.prepayProblem, isNotNull);
    // To another loan: its own next period, nothing chosen.
    form
      ..prepay = LoanPrepay.shorten
      ..loanPeriod = 8
      ..setTo('home');
    expect((form.loanPeriod, form.prepay), (2, null));
    form.setTo('car');
    expect(form.loanPeriod, 8);
    // 一般還款: saved as it is, the terms untouched.
    final plain = repay()..plainRepay = true;
    expect(
      (plain.prepay, plain.prepayProblem, plain.prepaidTerms),
      (null, null, null),
    );
    _save(plain);
    expect(ledger.loanOf('car')!.prepay, isNull);
    expect(ledger.loanOf('car')!.months, 12);
    final car = _car(ledger);
    // 30,000 pays periods 8 to 10 in full (review 84, 4): 20,000 over
    // the 2 left.
    expect(ledger.entries.all.single.loanPeriod, 10);
    expect((car.periodsPaid, car.plan?.first), (10, 10000));
    _sameInKernel(ledger);
  });

  /// The `car` loan after a 縮短年限 of 30,000 for period 8: 20,000 owed
  /// at 10,000 a month, a term of 10.
  Ledger shortened() {
    final ledger = _book();
    final form = ComposeForm(
      ledger,
      type: EntryType.transfer,
      draft: ledger.transferDrafts.repay(
        'car',
        principal: 30000,
        interest: 0,
        period: 8,
      ),
    )..prepay = LoanPrepay.shorten;
    _save(form);
    expect(_car(ledger).term, 10);
    return ledger;
  }

  test('R84-1, R84-2: a shortened loan\'s form shows its term, counts '
      '剩餘期數 against it, and keeps the shortening through a rate edit', () {
    final ledger = shortened();
    final car = ledger.account('car');
    final form = AccountForm(ledger, old: car);
    expect(form.months, '10');
    // Left as it is: the terms as kept, the choice live.
    expect(form.loanTerms!.months, 12);
    expect(form.loanTerms!.prepay?.kind, LoanPrepay.shorten);
    expect(form.loanTerms!.changedOn, isNull);
    // 剩餘期數: 2, as the page says; typed so, 8 paid.
    expect(form.periods, '8');
    form.turnPeriods();
    expect(form.periods, '2');
    form.periods = '2';
    expect(form.keptAnchor?.periods, 8);
    // The rate goes to 1%: the shortening is the months now, the payment
    // kept: 10,000 a month, the interest the rate adds left for a third
    // month of a few dollars (not 5,021 over 4).
    final rated = AccountForm(ledger, old: car)..rate = '1';
    expect(rated.loanTerms!.months, 10);
    expect(rated.loanTerms!.prepay?.keep, 10000);
    final plan = LoanProgress.of(
      ledger.balanceService.loanStanding(car, terms: rated.loanTerms),
    ).schedule!;
    expect([plan[0].payment, plan[1].payment], [10000, 10000]);
    expect(plan.length, 3);
    expect(plan.last.payment, lessThan(100));
    // The months changed by hand: as typed, the choice let go.
    final typed = AccountForm(ledger, old: car)..months = '11';
    expect((typed.loanTerms!.months, typed.loanTerms!.prepay), (11, null));
  });

  test('R84-1: a 降低月付金 after a 縮短年限 keeps the shortened term', () {
    final ledger = shortened();
    final form = ComposeForm(
      ledger,
      type: EntryType.transfer,
      draft: ledger.transferDrafts.repay(
        'car',
        principal: 15000,
        interest: 0,
        period: 9,
      ),
    );
    expect(form.prepaid, isNotNull);
    form.prepay = LoanPrepay.lower;
    _save(form);
    final terms = ledger.loanOf('car')!;
    expect((terms.months, terms.prepay?.kind), (10, LoanPrepay.lower));
    final car = _car(ledger);
    expect((car.term, car.periodsPaid, car.owed), (10, 9, 5000));
    expect([for (final p in car.schedule!) p.payment], [5000]);
    _sameInKernel(ledger);
  });

  test('R84-5: a small extra proposes no period and pays none', () {
    final ledger = _book();
    ledger.entryCommands.save([_paid('a', 10000, period: 8)]);
    final form = ComposeForm(
      ledger,
      type: EntryType.transfer,
      draft: ledger.transferDrafts.payInto('car', amount: 2000),
    );
    expect((form.loanPeriod, form.prepaid), (null, null));
    _save(form);
    expect(_car(ledger).periodsPaid, 8);
    _sameInKernel(ledger);
    // Half a period or more proposes the next.
    final half = ComposeForm(
      ledger,
      type: EntryType.transfer,
      draft: ledger.transferDrafts.payInto('car', amount: 5000),
    );
    expect(half.loanPeriod, 9);
  });

  test('R89-2: the period 一般還款 worked out holds for its amount only', () {
    final ledger = _book();
    final form = ComposeForm(
      ledger,
      type: EntryType.transfer,
      draft: ledger.transferDrafts.repay(
        'car',
        principal: 30000,
        interest: 0,
        period: 8,
      ),
    );
    expect((form.loanPeriod, form.prepaid), (8, 20000));
    form.plainRepay = true;
    expect(form.loanPeriod, 10);
    // Corrected to one period's amount: back to the period proposed.
    form.amount = 10000;
    expect((form.loanPeriod, form.prepaid), (8, null));
    _save(form);
    final car = _car(ledger);
    expect(ledger.entries.all.single.loanPeriod, 8);
    expect(
      (car.periodsPaid, car.plan?.first, car.schedule?.length),
      (8, 10000, 4),
    );
    _sameInKernel(ledger);
    // A period typed by hand stays whatever the amount.
    final typed = ComposeForm(
      ledger,
      type: EntryType.transfer,
      draft: ledger.transferDrafts.payInto('car', amount: 10000),
    )..loanPeriod = 9;
    typed.amount = 12000;
    expect(typed.loanPeriod, 9);
    // With no period in the draft, another amount goes back to what it
    // proposes itself (half a period or more: the next).
    final plain = ComposeForm(
      ledger,
      type: EntryType.transfer,
      draft: ledger.transferDrafts.payInto('car', amount: 30000),
    )..plainRepay = true;
    expect(plain.loanPeriod, 11);
    plain.amount = 2000;
    expect(plain.loanPeriod, isNull);
    plain.amount = 30000;
    expect(plain.loanPeriod, 11);
    plain.prepay = LoanPrepay.lower;
    expect(plain.loanPeriod, 9);
  });

  test('R89-2: random amounts edited after 一般還款 save the period their '
      'amount proposes', () {
    final rng = Random(89);
    for (var trial = 0; trial < 60; trial++) {
      final ledger = _book();
      final first = 10000 * (2 + rng.nextInt(3));
      final form = ComposeForm(
        ledger,
        type: EntryType.transfer,
        draft: ledger.transferDrafts.payInto('car', amount: first),
      )..plainRepay = true;
      expect(form.loanPeriod, 7 + first ~/ 10000, reason: '$first');
      final then = 1000 + rng.nextInt(45000);
      form.amount = then;
      final proposed = _car(ledger).paysAPeriod(then) ? 8 : null;
      expect(
        form.loanPeriod,
        then == first ? 7 + first ~/ 10000 : proposed,
        reason: '$first -> $then',
      );
      final period = form.loanPeriod;
      _save(form);
      expect(ledger.entries.all.single.loanPeriod, period);
      _sameInKernel(ledger);
    }
  });

  test('R89-3: a 降低月付金 after a 縮短年限 keeps the change day', () {
    final ledger = shortened();
    final before = ledger.loanOf('car')!.changedOn;
    final form = ComposeForm(
      ledger,
      type: EntryType.transfer,
      draft: ledger.transferDrafts.repay(
        'car',
        principal: 15000,
        interest: 0,
        period: 9,
      ),
    )..prepay = LoanPrepay.lower;
    _save(form);
    final terms = ledger.loanOf('car')!;
    expect((terms.months, terms.changedOn), (10, before));
    _sameInKernel(ledger);
  });

  test('R92-7: 一般還款 keeps a period the person typed', () {
    final ledger = _book();
    final form = ComposeForm(
      ledger,
      type: EntryType.transfer,
      draft: ledger.transferDrafts.repay(
        'car',
        principal: 30000,
        interest: 0,
        period: 8,
      ),
    )..loanPeriod = 9;
    expect(form.prepaid, isNotNull);
    form.plainRepay = true;
    expect(form.loanPeriod, 9);
    _save(form);
    expect(ledger.entries.all.single.loanPeriod, 9);
    _sameInKernel(ledger);
  });

  test('R99-7: an overpaid loan reads paid off in the app and the kernel '
      'alike, with no 每月約', () {
    final ledger = _book();
    ledger.entryCommands.save([_paid('a', 60000)]);
    final car = _car(ledger);
    expect(car.owed, -10000);
    expect(
      (car.periodsPaid, car.paidAhead, car.overdue, car.plan),
      (12, 0, 0, null),
    );
    _sameInKernel(ledger);
  });

  test('a loan partly paid back with no count proposes no period, and its '
      'bank payment is no prepayment', () {
    // 400,000 at 2.5% over 60 months, 286,000 owed; no first payment day
    // and no periods paid given: 7,099 a month, 596 of it interest now.
    final ledger = Ledger(
      today: _today,
      loans: {
        'old': const LoanTerms(rate: 250, months: 60, repay: LoanRepay.even),
      },
      accounts: const [
        Account('bank', '銀行', AccountKind.bank, 500000),
        Account('old', '車貸', AccountKind.loan, -286000, principal: 400000),
      ],
      categories: starterCategories(),
      entries: const [],
      holdings: const [],
      budgets: const [],
      recurring: const [],
      dataSource: _Nowhere(),
    );
    final form = ComposeForm(
      ledger,
      type: EntryType.transfer,
      draft: ledger.transferDrafts.payInto('old', amount: 7099 - 596),
    );
    expect(form.repaysLoan, isTrue);
    expect(form.loanPeriod, isNull);
    expect(form.prepaid, isNull);
  });

  test('a new transfer starts from an account with money in it (A56, F16)', () {
    Ledger book(List<Account> accounts) => Ledger(
      today: _today,
      accounts: accounts,
      categories: starterCategories(),
      entries: const [],
      holdings: const [],
      budgets: const [],
      recurring: const [],
      dataSource: _Nowhere(),
    );
    (String, String) ends(Ledger ledger) {
      final form = ComposeForm(ledger, type: EntryType.transfer);
      return (form.account, form.to);
    }

    const empty = Account('empty', '空的', AccountKind.bank, 0);
    const owes = Account('card', '卡', AccountKind.card, -500);
    const usd = Account('usd', '美元', AccountKind.bank, 900, currency: 'USD');
    const bank = Account('bank', '銀行', AccountKind.bank, 500);
    const cash = Account('cash', '現金', AccountKind.cash, 80);
    expect(ends(book(const [empty, owes, usd, bank, cash])), ('bank', 'empty'));
    expect(ends(book(const [empty, usd])), ('usd', 'empty'));
    expect(ends(book(const [empty])), ('empty', 'empty'));
  });
}
