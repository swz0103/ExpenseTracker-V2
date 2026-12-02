/// Review 82's probes, with the values they should read: a repayment that
/// says no period still pays the next (R82-1), a prepayment's choice keeps
/// the months so deleting, reducing or undoing it changes the end with it
/// (R82-2, R82-3), 一般還款 leaves the terms as they are (R82-4), the
/// change day is not sealed (R82-5), and the form asks again for another
/// loan or amount (R82-6). The kernel's count is the app's throughout.
library;

import 'package:expense_tracker/src/app/ledger_book.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/codec/record_json.dart';
import 'package:expense_tracker/src/core/ledger/persistence/ledger_data_source.dart';
import 'package:expense_tracker/src/features/entries/model/compose_form.dart';
import 'package:expense_tracker/src/features/entries/model/compose_form_transfer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model/transfer_drafts.dart';
import 'package:ledger_loans/calc/loan_progress.dart' show LoanProgress;
import 'package:ledger_loans/feature/loan_page.dart' show progressOf;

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
    ledger.balanceService.loanProgress(ledger.account('car'));

/// The kernel's count of the loan page, through the book it reads.
void _sameInKernel(Ledger ledger) {
  final app = _car(ledger);
  final kernel = progressOf(
    LedgerBook(ledger).account('car'),
    app.owed!,
    _today,
  );
  expect(
    (kernel.periodsPaid, kernel.plan, kernel.term),
    (app.periodsPaid, app.plan, app.term),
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
  test('P1: a plain transfer after period 8 pays period 9', () {
    final ledger = _book();
    ledger.entryCommands.save([_paid('a', 10000, period: 8)]);
    ledger.entryCommands.save([_paid('b', 10000)]);
    final car = _car(ledger);
    expect((car.periodsPaid, car.nextPeriod, car.overdue), (9, 10, 0));
    expect(car.plan, (first: 10000, last: 10000, interest: 0));
    expect(car.schedule!.length, 3);
    _sameInKernel(ledger);
    // A small extra says no period and pays none.
    ledger.entryCommands.save([_paid('c', 1000)]);
    expect(_car(ledger).periodsPaid, 9);
    _sameInKernel(ledger);
    // The composer proposes the next period for a plain transfer into
    // the loan (R82-1a), and none for a repayment opened again.
    final form = ComposeForm(
      ledger,
      type: EntryType.transfer,
      draft: ledger.transferDrafts.payInto('car', amount: 9000),
    );
    expect(form.loanPeriod, 10);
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
    expect((car.periodsPaid, car.plan?.first), (8, 5000));
    _sameInKernel(ledger);
  });
}
