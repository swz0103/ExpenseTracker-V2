/// Checks the account a new entry starts on, the one last used; and what
/// stays as the person picks another: the amount is
/// the number typed, whatever decimals the account's currency keeps, and
/// so are the shares paid for others; the same account picked again, or
/// gone back to, leaves the form as it stood.
library;

import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/codec/record_json.dart';
import 'package:expense_tracker/src/core/ledger/persistence/ledger_data_source.dart';
import 'package:expense_tracker/src/features/entries/model/compose_form.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_import_export/ledger_import_export.dart' show InvoiceQr;

final class _Nowhere implements LedgerDataSource {
  @override
  Future<void> keep(WriteBatch batch) async {}
  @override
  Future<Ledger> load() => throw UnimplementedError();
}

final _day = DateTime.utc(2026, 10, 4);

/// Accounts of no decimals (bank, cash, yen) and of two (usd, usd2, eur);
/// a dollar is worth 32.
Ledger _book([List<Entry> entries = const []]) => Ledger(
  today: _day,
  accounts: const [
    Account('bank', '銀行', AccountKind.bank, 100000),
    Account('cash', '現金', AccountKind.cash, 2000),
    Account('usd', '美元', AccountKind.bank, 100000, currency: 'USD'),
    Account('usd2', '美元二', AccountKind.bank, 0, currency: 'USD'),
    Account('eur', '歐元', AccountKind.bank, 0, currency: 'EUR'),
    Account('yen', '日圓', AccountKind.bank, 0, currency: 'JPY'),
    Account('ann', '阿安', AccountKind.receivable, 0),
    Account('ben', '阿本', AccountKind.receivable, 0),
  ],
  categories: [Category('飲食', 'food', 0xFF5C9A83)],
  entries: entries,
  holdings: const [],
  budgets: const [],
  recurring: const [],
  rates: const {'USD': 32.0, 'EUR': 35.0, 'JPY': 0.2},
  dataSource: _Nowhere(),
);

Entry _spent(
  String id,
  String account,
  int amount, {
  int? home,
  String merchant = '',
  DateTime? on,
}) => Entry(
  id: id,
  date: on ?? _day,
  type: EntryType.expense,
  amount: amount,
  account: account,
  category: '飲食',
  home: home,
  merchant: merchant,
);

Entry _moved(String id, String from, String to, int amount, {int? received}) =>
    Entry(
      id: id,
      date: _day,
      type: EntryType.transfer,
      amount: amount,
      account: from,
      category: '',
      to: to,
      received: received,
    );

void main() {
  ComposeForm spending([Ledger? ledger]) =>
      ComposeForm(ledger ?? _book(), type: EntryType.expense);

  group('an account of other decimals keeps the number typed', () {
    test('50 on an NT\$ account is 50.00 on a US\$ one, and 50 again', () {
      final form = spending()
        ..receiveInto('bank')
        ..setAmount(50)
        ..receiveInto('usd');
      // USD 50.00, in cents.
      expect((form.account, form.amount), ('usd', 5000));
      form.receiveInto('yen');
      expect((form.account, form.amount), ('yen', 50));
      form.receiveInto('eur');
      expect((form.account, form.amount), ('eur', 5000));
      form.receiveInto('cash');
      expect((form.account, form.amount), ('cash', 50));
    });

    test('decimals the account does not keep are rounded, and are there '
        'again on one that does', () {
      final form = spending()
        ..receiveInto('usd')
        ..setAmount(1250)
        ..receiveInto('bank');
      // 12.50: halves away from zero.
      expect(form.amount, 13);
      form.receiveInto('eur');
      expect(form.amount, 1250);
      form
        ..receiveInto('bank')
        ..receiveInto('usd');
      expect(form.amount, 1250);
      // Another amount typed in between is the one that stays.
      form
        ..receiveInto('bank')
        ..setAmount(20)
        ..receiveInto('usd');
      expect(form.amount, 2000);
    });

    test('nothing typed stays nothing', () {
      final form = spending()..receiveInto('usd');
      expect(form.amount, 0);
    });

    test('an entry being changed', () {
      final ledger = _book([
        _spent('lunch', 'bank', 50),
        _spent('coffee', 'usd', 450, home: 150),
      ]);
      Entry entry(String id) => ledger.entries.byId(id)!;
      final lunch = ComposeForm(
        ledger,
        type: EntryType.expense,
        editing: entry('lunch'),
      )..receiveInto('usd');
      // USD 50.00, worth 50 × 32.
      expect((lunch.build().amount, lunch.build().home), (5000, 1600));
      final coffee = ComposeForm(
        ledger,
        type: EntryType.expense,
        editing: entry('coffee'),
      )..receiveInto('cash');
      // 4.50 to the nearest NT\$.
      expect((coffee.build().amount, coffee.build().home), (5, null));
      // Opened and saved as it is, each is what it was.
      for (final id in ['lunch', 'coffee']) {
        final opened = ComposeForm(
          ledger,
          type: EntryType.expense,
          editing: entry(id),
        );
        expect(entryToJson(opened.build()), entryToJson(entry(id)));
      }
    });

    test('a transfer, paid from another account or turned round', () {
      final form = ComposeForm(_book(), type: EntryType.transfer)
        ..setFrom('bank')
        ..setTo('usd')
        ..setAmount(3200)
        ..received = 9969
        ..swapEnds();
      // USD 3,200.00 into the bank, what arrives worked out: 3200 × 32.
      expect((form.account, form.to, form.amount), ('usd', 'bank', 320000));
      expect((form.received, form.receivedValue), (null, 102400));
      // Turned back, it stands as it did.
      form.swapEnds();
      expect((form.account, form.to, form.amount), ('bank', 'usd', 3200));
      expect(form.received, 9969);
      form.setFrom('eur');
      expect((form.account, form.amount, form.received), ('eur', 320000, null));
      // What is paid keeps its decimals, whatever the other end keeps.
      form.setTo('yen');
      expect((form.to, form.amount), ('yen', 320000));
    });

    test('what is paid for others', () {
      final even = spending()
        ..receiveInto('usd')
        ..setAmount(10000)
        ..lendTo(['ann', 'ben'])
        ..receiveInto('bank');
      // 100 over three: 33 each, 34 one's own.
      expect(even.lent, [('ann', 33), ('ben', 33)]);
      expect(even.amount, 100);
      final typed = spending()
        ..setAmount(100)
        ..lendTo(['ann', 'ben'])
        ..setLent(0, 30)
        ..setLent(1, 20)
        ..receiveInto('usd');
      expect(typed.lent, [('ann', 3000), ('ben', 2000)]);
      expect((typed.amount, typed.own), (10000, 5000));
      // All of it for one: still all of it.
      final ledger = _book([_moved('taxi', 'bank', 'ann', 250)]);
      final whole = ComposeForm(
        ledger,
        type: EntryType.transfer,
        editing: ledger.entries.byId('taxi'),
      )..receiveInto('usd');
      expect(whole.lent, [('ann', 25000)]);
      expect((whole.amount, whole.own), (25000, 0));
    });

    test('代墊 and 對方還錢 started from a US\$ spending', () {
      final form = spending()
        ..receiveInto('usd')
        ..setAmount(5000)
        ..lend(back: false);
      // The main account keeps NT\$.
      expect((form.account, form.amount), ('bank', 50));
    });

    test('a usual transfer leaves the amount typed, on its own accounts', () {
      final usual = _moved('a', 'usd', 'bank', 10000, received: 3200);
      final typed = ComposeForm(_book([usual]), type: EntryType.transfer)
        ..setFrom('cash')
        ..setAmount(50)
        ..startTransferFrom(usual);
      expect((typed.account, typed.to, typed.amount), ('usd', 'bank', 5000));
      // Nothing typed: the usual amount.
      final fresh = ComposeForm(_book([usual]), type: EntryType.transfer)
        ..startTransferFrom(usual);
      expect((fresh.account, fresh.amount), ('usd', 10000));
    });

    test('a usual entry tapped after another still takes its place, the '
        'account changed in between', () {
      final ledger = _book();
      final form = spending(ledger)
        ..startFrom(_spent('tea', 'usd', 450))
        ..receiveInto('bank');
      expect(form.amount, 5);
      form.startFrom(_spent('rice', 'cash', 80));
      expect(form.amount, 80);
    });

    test('a form put aside on an account since closed', () {
      final ledger = _book();
      ledger.accountCommands.setArchived('usd2', archived: true);
      final form = spending(ledger)..restore(_spent('', 'usd2', 5000), null);
      expect((form.account, form.amount), ('bank', 50));
    });
  });

  group('the account it is on, picked again, changes nothing', () {
    test('nor does the amount it has, typed again', () {
      final form = spending()
        ..receiveInto('usd')
        ..setAmount(1000)
        ..home = 333
        ..setAmount(1000);
      expect(form.home, 333);
      form.setAmount(1001);
      expect(form.home, isNull);
    });

    test('the worth typed for a foreign spending stays', () {
      final form = spending()
        ..receiveInto('usd')
        ..setAmount(1000)
        ..home = 333
        ..receiveInto('usd');
      expect((form.account, form.home), ('usd', 333));
      // Also after another account was tried, and on one moved to.
      form
        ..receiveInto('bank')
        ..receiveInto('usd');
      expect((form.amount, form.home), (1000, 333));
      form
        ..receiveInto('usd2')
        ..home = 340
        ..receiveInto('usd2');
      expect((form.account, form.home), ('usd2', 340));
    });

    test('it is still picked: a merchant leaves it', () {
      final ledger = _book([_spent('old', 'cash', 100, merchant: '全聯')]);
      final form = spending(ledger)..receiveInto('bank');
      form
        ..receiveInto(form.account)
        ..pickMerchant('全聯');
      expect(form.account, 'bank');
    });

    test('what a transfer delivers, as typed, stays', () {
      final form = ComposeForm(_book(), type: EntryType.transfer)
        ..setFrom('bank')
        ..setTo('usd')
        ..setAmount(3200)
        ..received = 9969
        ..setFrom('bank')
        ..setTo('usd');
      expect((form.amount, form.received), (3200, 9969));
      form.setTo('eur');
      expect(form.received, isNull);
    });

    test('what someone pays back, as typed, stays', () {
      final ledger = _book([_moved('taxi', 'bank', 'ann', 4000)]);
      final form = ComposeForm(ledger, type: EntryType.income)
        ..lend(back: true)
        ..payAll()
        ..receiveInto('usd')
        // USD 120.00 came in for the 4,000 owed.
        ..setAmount(12000)
        ..received = 4000
        ..receiveInto('usd');
      expect((form.amount, form.received), (12000, 4000));
    });
  });

  group('a new entry starts on the account last used', () {
    DateTime before(int days) => _day.subtract(Duration(days: days));

    test('of those it can be paid from, the first of its row', () {
      final ledger = _book([
        _spent('a', 'bank', 100, on: before(3)),
        _spent('b', 'usd2', 100, home: 32, on: before(2)),
        _spent('c', 'cash', 100, on: before(1)),
        // What someone owes is moved by 代墊, and a day to come is not
        // used yet.
        _moved('d', 'yen', 'ann', 100, received: 20),
        _spent('e', 'eur', 100, home: 35, on: before(-5)),
      ]);
      ledger.entryCommands.remove('d');
      for (final type in [EntryType.expense, EntryType.income]) {
        final form = ComposeForm(ledger, type: type);
        expect(form.account, 'cash');
        expect(
          [for (final a in form.accountChoices()) a.id],
          // Those never used after, as they were added.
          ['cash', 'usd2', 'bank', 'usd', 'eur', 'yen'],
        );
      }
      ledger.entryCommands.add(_moved('d', 'bank', 'ann', 100));
      expect(spending(ledger).account, 'bank');
    });

    test('in a book with nothing written, the first', () {
      expect(spending().account, 'bank');
    });

    test('a transfer and a trade start where they did', () {
      final ledger = _book([_spent('a', 'cash', 100)]);
      for (final type in [EntryType.transfer, EntryType.buy]) {
        expect(ComposeForm(ledger, type: type).account, 'bank');
      }
    });

    test('a merchant, a usual entry and a draft bring their own', () {
      final ledger = _book([
        _spent('a', 'cash', 80, merchant: '全聯', on: before(5)),
        _spent('b', 'usd', 450, home: 144),
      ]);
      expect(spending(ledger).account, 'usd');
      expect((spending(ledger)..pickMerchant('全聯')).account, 'cash');
      // With an amount typed in dollars, it stays in dollars.
      final typed = spending(ledger)
        ..setAmount(900)
        ..pickMerchant('全聯');
      expect((typed.account, typed.amount), ('usd', 900));
      final usual = spending(ledger)..startFrom(ledger.entries.byId('a')!);
      expect((usual.account, usual.amount), ('cash', 80));
      final drafted = ComposeForm(
        ledger,
        type: EntryType.expense,
        draft: _spent('', 'bank', 0),
      );
      expect(drafted.account, 'bank');
    });

    test('an invoice, which is in NT\$, the last used in NT\$', () {
      final ledger = _book([
        _spent('a', 'cash', 80, on: before(5)),
        _spent('b', 'usd', 450, home: 144),
      ]);
      // Its number, day, a check number, 100 before tax and 105 with it in
      // hex, no buyer, the seller and a check code.
      final invoice = InvoiceQr.parse(
        'AB12345678'
        '1151004'
        '1234'
        '00000064'
        '00000069'
        '00000000'
        '12345678'
        'ABCDEFGHIJKLMNOPQRSTUVWX',
      )!;
      final form = spending(ledger)..fillInvoice(invoice);
      expect((form.account, form.amount), ('cash', 105));
    });
  });
}
