import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/ledger_data_source.dart';
import 'package:expense_tracker/src/features/accounts/model/account_form.dart';
import 'package:expense_tracker/src/features/accounts/model/account_form_card.dart';
import 'package:flutter_test/flutter_test.dart';

/// Keeps nothing.
final class _Nowhere implements LedgerDataSource {
  @override
  Future<void> keep(WriteBatch batch) async {}

  @override
  Future<Ledger> load() => throw UnimplementedError();
}

/// A card closing on the 7th, due on the 22nd: the bill of 11/8 to 12/7
/// was due on Tuesday 12/22.
Ledger _book({
  DateTime? today,
  Account? card,
  List<Entry> entries = const [],
}) => Ledger(
  today: today ?? DateTime.utc(2027, 1, 1),
  accounts: [const Account('bank', '銀行', AccountKind.bank, 50000), ?card],
  categories: [],
  entries: entries,
  holdings: const [],
  budgets: const [],
  recurring: const [],
  dataSource: _Nowhere(),
);

/// The form of a card being added, owing [debt].
AccountForm _adding(Ledger ledger, String debt) => AccountForm(ledger)
  ..kind = AccountKind.card
  ..name = '卡'
  ..closing = 7
  ..due = 22
  ..balance = debt;

Account _old(int opening, {({int owed, DateTime on})? unbilled}) => Account(
  'card',
  '卡',
  AccountKind.card,
  opening,
  closingDay: 7,
  dueDay: 22,
  unbilledOpening: unbilled,
);

Entry _entry(
  String id,
  DateTime date,
  int amount, {
  EntryType type = EntryType.expense,
}) => Entry(
  id: id,
  date: date,
  type: type,
  amount: amount,
  account: type == EntryType.transfer ? 'bank' : 'card',
  to: type == EntryType.transfer ? 'card' : null,
  category: type == EntryType.transfer ? '' : '購物',
);

void main() {
  group('a card added', () {
    /// What the one card of [ledger] asks on its last bill and holds for
    /// the next.
    (int, int) billed(Ledger ledger) {
      final card = ledger.accounts.all.last;
      final statements = ledger.statementService;
      return (statements.statementDue(card), statements.openedSince(card));
    }

    test('after the last bill was due: what it owes is for the next one', () {
      final l = _book();
      final form = _adding(l, '5000');
      expect(form.asksBill, isTrue);
      expect(form.billClosed, DateTime.utc(2026, 12, 7));
      expect(form.billShown, 0);
      expect(form.save(), isTrue);
      expect(l.accounts.all.last.opening, -5000);
      expect(billed(l), (0, 5000));
    });

    test('is billed by the next close, as a purchase of that day is', () {
      final l = _book();
      _adding(l, '5000').save();
      final card = l.accounts.all.last;
      // Closing on the 7th, its bill is out from the 8th.
      expect(billed(_book(today: DateTime.utc(2027, 1, 7), card: card)), (
        0,
        5000,
      ));
      expect(billed(_book(today: DateTime.utc(2027, 1, 8), card: card)), (
        5000,
        0,
      ));
    });

    test('while the last bill can still be paid: all of it is on it', () {
      final l = _book(today: DateTime.utc(2026, 12, 22));
      final form = _adding(l, '5000');
      expect(form.billShown, 5000);
      form.save();
      expect(l.accounts.all.last.unbilledOpening, isNull);
      expect(billed(l), (5000, 0));
    });

    test('a bill due on a day off can be paid the business day after', () {
      // 12/20 is a Sunday.
      int shown(int day) => (_adding(
        _book(today: DateTime.utc(2026, 12, day)),
        '5000',
      )..due = 20).billShown;
      expect((shown(21), shown(22)), (5000, 0));
    });

    test('with part of it on the bill, as typed', () {
      final l = _book(today: DateTime.utc(2026, 12, 15));
      final form = _adding(l, '5000')..bill = 3200;
      expect(form.billProblem, isNull);
      expect(form.billShown, 3200);
      form.save();
      expect(billed(l), (3200, 1800));
    });

    test('with more on the bill than is owed says so', () {
      final form = _adding(_book(), '5000')..bill = 5001;
      expect(form.billProblem, '要在 0 到 5,000 之間');
      expect(form.save(), isFalse);
      form.bill = 5000;
      expect(form.problem, isNull);
    });

    test('owing nothing, or overpaid, is not asked', () {
      for (final debt in ['', '0', '-300']) {
        final l = _book();
        final form = _adding(l, debt);
        expect(form.asksBill, isFalse, reason: debt);
        expect(form.save(), isTrue);
        expect(l.accounts.all.last.unbilledOpening, isNull);
      }
    });

    test('and no other kind is asked', () {
      final form = AccountForm(_book())
        ..name = '錢包'
        ..balance = '5000';
      expect(form.asksBill, isFalse);
      expect(form.build().unbilledOpening, isNull);
    });
  });

  group('a card kept', () {
    test('before this was asked: its debt is on the last bill until it is '
        'said not to be', () {
      final l = _book(card: _old(-5000));
      final form = AccountForm(l, old: l.account('card'));
      expect((form.asksBill, form.billShown), (true, 5000));
      // Left alone, it stays so.
      expect(form.save(), isTrue);
      expect(l.account('card').unbilledOpening, isNull);

      final again = AccountForm(l, old: l.account('card'))..bill = 0;
      expect(again.save(), isTrue);
      final card = l.account('card');
      expect(card.unbilledOpening, (owed: 5000, on: DateTime.utc(2027, 1, 1)));
      expect(l.statementService.statementDue(card), 0);
      expect(l.balanceService.balance('card'), -5000);
    });

    test('keeps the day it was said, and follows its debt', () {
      final on = DateTime.utc(2026, 12, 20);
      final l = _book(card: _old(-5000, unbilled: (owed: 5000, on: on)));
      final form = AccountForm(l, old: l.account('card'));
      expect(form.billShown, 0);
      form.balance = '6000';
      expect(form.billShown, 0);
      form.save();
      final card = l.account('card');
      expect(
        (card.opening, card.unbilledOpening),
        (-6000, (owed: 6000, on: on)),
      );
      expect(l.statementService.statementDue(card), 0);
    });

    test('with records since: what was paid is off the bill', () {
      final l = _book(
        card: _old(-5000),
        entries: [
          _entry(
            'pay',
            DateTime.utc(2026, 12, 23),
            2000,
            type: EntryType.transfer,
          ),
          _entry('lunch', DateTime.utc(2026, 12, 30), 100),
        ],
      );
      final form = AccountForm(l, old: l.account('card'));
      expect(form.billShown, 3000);
      form.bill = 3001;
      expect(form.billProblem, isNotNull);
      form.bill = 0;
      expect(form.save(), isTrue);
      final card = l.account('card');
      expect(card.unbilledOpening!.owed, 3000);
      expect(l.statementService.statementDue(card), 0);
      // The opening typed over moves with it.
      final opened = AccountForm(l, old: card)..opening = '5500';
      expect(opened.billShown, 0);
      opened.save();
      expect(l.account('card').unbilledOpening!.owed, 3500);
    });

    test('with purchases on the bill: no less than those', () {
      final l = _book(
        card: _old(-5000),
        entries: [_entry('shoes', DateTime.utc(2026, 12, 1), 800)],
      );
      final form = AccountForm(l, old: l.account('card'));
      expect(form.billShown, 5800);
      form.bill = 799;
      expect(form.billProblem, '要在 800 到 5,800 之間');
      form.bill = 800;
      form.save();
      expect(l.statementService.statementDue(l.account('card')), 800);
    });

    test('paid in full before its bill: saved as it was', () {
      final part = (owed: 5000, on: DateTime.utc(2027, 1, 1));
      final l = _book(
        today: DateTime.utc(2027, 1, 3),
        card: _old(-5000, unbilled: part),
        entries: [
          _entry(
            'pay',
            DateTime.utc(2027, 1, 2),
            5000,
            type: EntryType.transfer,
          ),
        ],
      );
      final form = AccountForm(l, old: l.account('card'));
      expect(form.asksBill, isFalse);
      form.save();
      expect(l.account('card').unbilledOpening, part);
    });

    test('with records older than its last bill is not asked', () {
      final l = _book(
        card: _old(-5000),
        entries: [_entry('old', DateTime.utc(2026, 11, 7), 800)],
      );
      expect(AccountForm(l, old: l.account('card')).asksBill, isFalse);
    });

    test('from another kind is asked as one added', () {
      final l = _book();
      final form = AccountForm(l, old: l.account('bank'))
        ..changeKind(AccountKind.card)
        ..closing = 7
        ..due = 22
        ..balance = '5000';
      expect((form.asksBill, form.billShown), (true, 0));
      expect(form.save(), isTrue);
      final card = l.account('bank');
      expect((card.opening, l.statementService.statementDue(card)), (-5000, 0));
    });
  });

  test('a limit and the fours as typed', () {
    final form = _adding(_book(), '')
      ..limit = '80,000'
      ..lastFour = '0012、5678';
    expect((form.typedLimit, form.limitProblem), (80000, null));
    expect(form.typedFours, ['0012', '5678']);
    expect(form.lastFourProblem, isNull);
    form
      ..limit = '8萬'
      ..lastFour = '12';
    expect(form.typedLimit, isNull);
    expect(form.limitProblem, isNotNull);
    expect(form.typedFours, isEmpty);
    expect(form.lastFourProblem, isNotNull);
  });
}
