import 'package:expense_tracker/src/core/ledger/persistence/ledger_data_source.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/messages/validation_messages.dart';
import 'package:expense_tracker/src/features/accounts/model/account_form.dart';
import 'package:expense_tracker/src/features/accounts/model/account_form_doubts.dart';
import 'package:expense_tracker/src/features/accounts/model/settlement.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_loans/ledger_loans.dart';

/// Keeps nothing.
final class _Nowhere implements LedgerDataSource {
  @override
  Future<void> keep(WriteBatch batch) async {}

  @override
  Future<Ledger> load() => throw UnimplementedError();
}

/// Keeps nothing, noting each batch it is handed.
final class _Noting implements LedgerDataSource {
  final batches = <WriteBatch>[];

  @override
  Future<void> keep(WriteBatch batch) async => batches.add(batch);

  @override
  Future<Ledger> load() => throw UnimplementedError();
}

/// What settles [account] of [ledger] into [into], as the editor asks it.
Entry settle(Ledger ledger, Account account, String into) =>
    settlementOf(ledger.balanceService, account, into, id: ledger.newId());

void main() {
  group('review 61 3: D130 asks the book, not the recurring items', () {
    Ledger fresh({List<Entry> entries = const [], LedgerDataSource? kept}) =>
        Ledger(
          today: DateTime.utc(2026, 12, 1),
          accounts: const [Account('bank', '新戶', AccountKind.bank, 0)],
          categories: [],
          entries: entries,
          holdings: const [],
          budgets: const [],
          recurring: [
            Recurring(
              id: 'rent',
              name: '房租',
              amount: 15000,
              day: 25,
              account: 'bank',
              category: '居家',
              start: DateTime.utc(2026, 12, 1),
            ),
          ],
          dataSource: kept ?? _Nowhere(),
        );

    test('an account named only by a recurring item moves its opening', () {
      final l = fresh();
      final form = AccountForm(l, old: l.account('bank'))..balance = '50000';
      expect(form.adjustmentAhead, isNull);
      expect(form.save(), isTrue);
      expect(l.entries.all, isEmpty, reason: 'no 其他收入 written');
      expect(l.account('bank').opening, 50000);
      expect(l.balanceService.balance('bank'), 50000);
    });

    test('one with records says the adjustment and keeps it with the '
        'account, as one change', () async {
      final kept = _Noting();
      final l = fresh(
        kept: kept,
        entries: [
          Entry(
            id: 'e',
            date: DateTime.utc(2026, 11, 30),
            type: EntryType.expense,
            amount: 1000,
            account: 'bank',
            category: '居家',
          ),
        ],
      );
      final form = AccountForm(l, old: l.account('bank'))
        ..name = '新戶二'
        ..balance = '500';
      expect(form.adjustmentAhead, '會在今天新增一筆對帳調整 +1,500');
      expect(form.save(), isTrue);
      expect(l.account('bank').opening, 0);
      expect(l.account('bank').name, '新戶二');
      expect(l.balanceService.balance('bank'), 500);
      await pumpEventQueue();
      final batch = kept.batches.first;
      expect(batch.accounts.single.name, '新戶二');
      expect(batch.entries.single.amount, 1500);
    });
  });

  Ledger book() => Ledger(
    today: DateTime.utc(2026, 10, 4),
    accounts: const [
      Account('bank', '銀行', AccountKind.bank, 5000),
      Account('card', '卡', AccountKind.card, -1200, closingDay: 25, dueDay: 10),
    ],
    categories: [],
    entries: const [],
    holdings: const [],
    budgets: const [],
    recurring: const [],
    dataSource: _Nowhere(),
  );

  test('a blank name is said, in the words of the rule (F68)', () {
    final form = AccountForm(book())..name = '   ';
    expect(form.problem, '請輸入帳戶名稱');
    expect(form.save(), isFalse);
  });

  group('ACC-05: a credit limit is read with the one parser', () {
    AccountForm card(String limit) => AccountForm(book())
      ..kind = AccountKind.card
      ..name = '卡'
      ..limit = limit;

    test('80,000 and 80000.0 are 80,000', () {
      expect(card('80,000').build().limit, 80000);
      expect(card('80000.0').build().limit, 80000);
      expect(card('80,000').limitProblem, isNull);
    });
    test('left empty, there is no limit and nothing is wrong', () {
      expect(card('').build().limit, isNull);
      expect(card('').limitProblem, isNull);
      expect(card('').problem, isNull);
    });
    test('what is not a limit is said so, and is not saved as none', () {
      final form = card('8萬');
      expect(form.limitProblem, '不是有效的金額');
      expect(form.problem, '不是有效的金額');
      expect(form.save(), isFalse);
      expect(card('80000.5').limitProblem, '小數位數比這個幣別多');
    });
  });

  group('a card keeps the last four digits of its number', () {
    AccountForm card(String digits) => AccountForm(book())
      ..kind = AccountKind.card
      ..name = '卡'
      ..lastFour = digits;

    test('four digits are kept, noughts and all; none are none', () {
      expect(card('0012').build().lastFour, '0012');
      expect(card('').build().lastFour, isNull);
      expect(card('').problem, isNull);
    });
    test('fewer are said so, and nothing is saved', () {
      final form = card('12');
      expect(form.problem, '每組要 4 個數字');
      expect(form.save(), isFalse);
    });
    test('more than one is kept, each four digits', () {
      final ledger = book();
      final form = AccountForm(ledger)
        ..kind = AccountKind.card
        ..name = '卡'
        ..lastFour = '0012、5678';
      expect(form.save(), isTrue);
      final kept = ledger.accounts.all.last;
      expect(kept.fours, ['0012', '5678']);
      expect(AccountForm(ledger, old: kept).lastFour, '0012、5678');
      expect(card('0012、56').problem, '每組要 4 個數字');
    });
    test('only a card keeps them', () {
      final form = card('12')..kind = AccountKind.bank;
      expect((form.problem, form.build().lastFour), (null, null));
    });
    test('a change to another field keeps them, and emptied they go', () {
      final ledger = book();
      final form = AccountForm(ledger)
        ..kind = AccountKind.card
        ..name = '卡'
        ..lastFour = '0012';
      expect(form.save(), isTrue);
      final id = ledger.accounts.all.last.id;
      expect(
        (AccountForm(
          ledger,
          old: ledger.accounts.byId(id),
        )..name = '新卡').save(),
        isTrue,
      );
      final kept = ledger.accounts.byId(id)!;
      expect((kept.name, kept.lastFour), ('新卡', '0012'));
      expect((AccountForm(ledger, old: kept)..lastFour = '').save(), isTrue);
      expect(ledger.accounts.byId(id)!.lastFour, isNull);
    });
  });

  group('R43 3: a balance that is not an amount is said, not kept as none', () {
    test('a new NT\$ account: each slip is said and nothing is saved', () {
      for (final (typed, said) in const [
        ('1000.5', '小數位數比這個幣別多'),
        ('8萬', '不是有效的金額'),
        ('1.234,5', '看不出是哪個數字，請寫成 1,234.50 這樣'),
        ('1e3', '不是有效的金額'),
        ('--5', '不是有效的金額'),
      ]) {
        final ledger = book();
        final form = AccountForm(ledger)
          ..name = 'X'
          ..balance = typed;
        expect(form.balanceProblem, said, reason: typed);
        expect(form.problem, said, reason: typed);
        expect(form.save(), isFalse, reason: typed);
        expect(ledger.accounts.all.length, 2, reason: typed);
      }
    });

    test('an account being changed keeps its balance and says why', () {
      final ledger = book();
      final form = AccountForm(ledger, old: ledger.accounts.byId('bank'))
        ..balance = '500.5';
      expect(form.problem, '小數位數比這個幣別多');
      expect(form.save(), isFalse);
      expect(ledger.balanceService.balance('bank'), 5000);
    });

    test('cents on a US\$ account and an empty balance are fine', () {
      final usd = AccountForm(book())
        ..name = 'X'
        ..currency = 'USD'
        ..balance = '1000.5';
      expect(usd.balanceProblem, isNull);
      // US\$1,000.50 in cents.
      expect(usd.typedBalance, 100050);
      expect((AccountForm(book())..name = 'X').balanceProblem, isNull);
    });
  });

  group('D125: an account keeps its kind once it has records', () {
    Ledger used() => Ledger(
      today: DateTime.utc(2026, 10, 4),
      accounts: const [
        Account('bank', '銀行', AccountKind.bank, 99500),
        Account('bank2', '銀行二', AccountKind.bank, 0),
        Account('usd', '美元', AccountKind.bank, 100000, currency: 'USD'),
      ],
      categories: [],
      entries: [
        Entry(
          id: 't',
          date: DateTime.utc(2026, 10, 4),
          type: EntryType.transfer,
          amount: 500,
          account: 'bank',
          to: 'bank2',
          category: '轉帳',
        ),
      ],
      holdings: const [],
      budgets: const [],
      recurring: const [],
      dataSource: _Nowhere(),
    );

    test('with records: locked, a change is said and not saved', () {
      final ledger = used();
      final form = AccountForm(ledger, old: ledger.accounts.byId('bank'));
      expect(form.kindLocked, isTrue);
      expect(form.asksBeforeKind(AccountKind.card), isFalse);
      form.changeKind(AccountKind.card);
      expect(form.kind, AccountKind.bank);
      // Set behind the form's back, the save still refuses it.
      form.kind = AccountKind.card;
      expect(form.problem, '已有紀錄的帳戶不能改類型');
      expect(form.save(), isFalse);
      expect(ledger.account('bank').kind, AccountKind.bank);
      expect(ledger.balanceService.balance('bank'), 99000);
    });

    test('the command refuses it too', () {
      final ledger = used();
      expect(
        () => ledger.accountCommands.updateAccount(
          ledger.account('bank').copyWith(kind: AccountKind.card),
        ),
        throwsA(isA<RecordRefused>()),
      );
      expect(ledger.account('bank').kind, AccountKind.bank);
    });

    test('without records: asked, then balance and rules start over', () {
      final ledger = used();
      ledger.accountCommands.addAccount(
        const Account('spare', '備用', AccountKind.bank, 99500),
      );
      final form = AccountForm(ledger, old: ledger.accounts.byId('spare'));
      expect(form.kindLocked, isFalse);
      expect(form.asksBeforeKind(AccountKind.card), isTrue);
      expect(form.asksBeforeKind(AccountKind.bank), isFalse);
      form.changeKind(AccountKind.card);
      expect(
        (form.kind, form.balance, form.limit),
        (AccountKind.card, '0', ''),
      );
      expect(form.problem, isNull);
      expect(form.save(), isTrue);
      expect(ledger.account('spare').kind, AccountKind.card);
      expect(ledger.balanceService.balance('spare'), 0);
    });

    test('a kind set without being asked is not saved', () {
      final ledger = used();
      ledger.accountCommands.addAccount(
        const Account('spare', '備用', AccountKind.bank, 5000),
      );
      final form = AccountForm(ledger, old: ledger.accounts.byId('spare'))
        ..kind = AccountKind.card;
      expect(form.problem, '改類型會重設餘額，請從「類型」重新選擇');
      expect(form.save(), isFalse);
      expect(ledger.balanceService.balance('spare'), 5000);
    });

    test('an account in another currency is never offered a card', () {
      final ledger = used();
      final form = AccountForm(ledger, old: ledger.accounts.byId('usd'));
      expect(form.kindOffered(AccountKind.card), isFalse);
      expect(form.kindOffered(AccountKind.cash), isTrue);
      expect(form.asksBeforeKind(AccountKind.card), isFalse);
      form.changeKind(AccountKind.card);
      expect(form.kind, AccountKind.bank);
      form.changeKind(AccountKind.cash);
      expect(
        (form.kind, form.balance, form.currency),
        (AccountKind.cash, '0', 'USD'),
      );
      expect(form.save(), isTrue);
      expect(ledger.account('usd').currency, 'USD');
    });

    test('a new account changes kind freely, nothing asked', () {
      final form = AccountForm(used())..balance = '300';
      expect(form.asksBeforeKind(AccountKind.card), isFalse);
      form.changeKind(AccountKind.card);
      expect((form.kind, form.balance), (AccountKind.card, '300'));
    });
  });

  test('a new account needs a name and opens at the balance typed', () {
    final ledger = book();
    final form = AccountForm(ledger);
    expect(form.save(), isFalse);
    expect(form.problem, isNotNull);
    form
      ..name = ' 郵局 '
      ..balance = '3,000'
      ..currency = 'USD';
    expect(form.save(), isTrue);
    final made = ledger.accounts.all.last;
    expect(made.name, '郵局');
    expect(made.currency, 'USD');
    expect(ledger.balanceService.balance(made.id), 300000);
  });

  test('a card is kept in NT\$ and its balance typed as what is owed', () {
    final ledger = book();
    final form = AccountForm(ledger, old: ledger.account('card'));
    expect(form.balance, '1200');
    expect(form.foreignAllowed, isFalse);
    form
      ..balance = '800'
      ..closing = 5
      ..limit = '50000';
    expect(form.save(), isTrue);
    final card = ledger.account('card');
    expect(ledger.balanceService.balance('card'), -800);
    expect((card.closingDay, card.limit), (5, 50000));
  });

  test('an empty balance leaves the balance as it is', () {
    final ledger = book();
    final form = AccountForm(ledger, old: ledger.account('bank'))
      ..balance = ''
      ..name = '薪轉';
    expect(form.save(), isTrue);
    expect(ledger.balanceService.balance('bank'), 5000);
    expect(ledger.account('bank').name, '薪轉');
  });

  test('settling moves what is left, or pays what is owed', () {
    final ledger = book();
    final left = settle(ledger, ledger.account('bank'), 'x');
    expect((left.account, left.to, left.amount), ('bank', 'x', 5000));
    final owed = settle(ledger, ledger.account('card'), 'bank');
    expect((owed.account, owed.to, owed.amount), ('bank', 'card', 1200));
  });

  test('settling with nothing dated ahead is dated today', () {
    final ledger = book();
    final left = settle(ledger, ledger.account('bank'), 'x');
    expect(left.date, DateTime.utc(2026, 10, 4));
  });

  test('settling counts what is dated ahead, and is dated on the last '
      'entry dated ahead (D120)', () {
    final ledger = book();
    ledger.entryCommands.add(
      Entry(
        id: 'later',
        date: DateTime.utc(2026, 10, 10),
        type: EntryType.expense,
        amount: 800,
        account: 'bank',
        category: '飲食',
      ),
    );
    ledger.accountCommands.addAccount(
      const Account('cash', '現金', AccountKind.cash, 0),
    );
    final left = settle(ledger, ledger.account('bank'), 'cash');
    // 5000 - 800 once 2026-10-10 has come; planned for that day, so
    // today's balance stays 5000 rather than 5000 - 4200 = 800.
    expect((left.amount, left.date), (4200, DateTime.utc(2026, 10, 10)));
    ledger.entryCommands.add(left);
    expect(ledger.balanceService.balance('bank'), 5000);
    expect(ledger.balanceService.finalBalance('bank'), 0);
  });

  test('review 36: an entry dated beyond the year ahead is counted, and the '
      'settlement is dated on its day, which the write rules let it be as a '
      'settlement only (D121)', () {
    var today = DateTime.utc(2026, 10, 4);
    final ledger = Ledger(
      today: today,
      clock: () => today,
      accounts: const [
        Account('bank', '銀行', AccountKind.bank, 5000),
        Account('cash', '現金', AccountKind.cash, 0),
      ],
      categories: [],
      entries: const [],
      holdings: const [],
      budgets: const [],
      recurring: const [],
      dataSource: _Nowhere(),
    );
    // Written while the clock was right; then it went back a year, as
    // one set forward and corrected does.
    ledger.entryCommands.add(
      Entry(
        id: 'far',
        date: DateTime.utc(2026, 10, 9),
        type: EntryType.expense,
        amount: 800,
        account: 'bank',
        category: '飲食',
      ),
    );
    today = DateTime.utc(2025, 10, 1);
    // 2025-10-01 + 365 days = 2026-10-01, before 2026-10-09.
    final left = settle(ledger, ledger.account('bank'), 'cash');
    expect((left.amount, left.date), (4200, DateTime.utc(2026, 10, 9)));
    expect(() => ledger.entryCommands.add(left), throwsA(isA<RecordRefused>()));
    // Of another account, it is not a settlement of it.
    expect(
      () => ledger.entryCommands.addSettlement(left, 'other'),
      throwsA(isA<RecordRefused>()),
    );
    ledger.entryCommands.addSettlement(left, 'bank');
    expect(ledger.entries.byId(left.id)?.date, DateTime.utc(2026, 10, 9));
    expect(ledger.balanceService.finalBalance('bank'), 0);
  });

  test(
    'a new account comes after the placed ones; a change keeps its place',
    () {
      final ledger = book();
      ledger.accountCommands.placeAccounts(['card', 'bank']);
      expect(ledger.account('card').place, 0);
      final form = AccountForm(ledger)..name = '郵局';
      expect(form.save(), isTrue);
      expect(ledger.accounts.all.last.place, 2);
      final edit = AccountForm(ledger, old: ledger.account('bank'))
        ..name = '薪轉';
      expect(edit.save(), isTrue);
      expect(ledger.account('bank').place, 1);
    },
  );

  test(
    'a loan keeps what was borrowed, and its money can go into an account',
    () {
      final ledger = book();
      final form = AccountForm(ledger)
        ..kind = AccountKind.loan
        ..name = '車貸'
        ..principal = '350,000'
        ..balance = '300,000'
        ..fundInto = 'bank';
      expect(form.save(), isTrue);
      final loan = ledger.accounts.all.last;
      expect(loan.principal, 350000);
      expect(loan.place, isNull);
      expect(ledger.balanceService.balance(loan.id), -300000);
      expect(ledger.balanceService.balance('bank'), 305000);
      final plain = AccountForm(ledger)
        ..kind = AccountKind.loan
        ..name = '信貸'
        ..balance = '50,000';
      expect(plain.save(), isTrue);
      expect(
        ledger.balanceService.balance(ledger.accounts.all.last.id),
        -50000,
      );
      expect(ledger.accounts.all.last.principal, isNull);
      expect(ledger.balanceService.balance('bank'), 305000);
    },
  );

  group('D116: a loan rate below nothing is refused', () {
    AccountForm loan(Ledger ledger, String rate, {Account? old}) =>
        AccountForm(ledger, old: old)
          ..kind = AccountKind.loan
          ..name = '房貸'
          ..principal = '1,000,000'
          ..months = '240'
          ..rate = rate;

    test('entered, it is said and nothing is kept', () {
      final ledger = book();
      final form = loan(ledger, '-2');
      expect(form.problem, '利率不能是負數');
      expect(form.save(), isFalse);
      expect(ledger.accounts.all.map((a) => a.id), ['bank', 'card']);
    });

    test('edited, the loan keeps the rate it had', () {
      final ledger = book();
      expect(loan(ledger, '2').save(), isTrue);
      final kept = ledger.accounts.all.last;
      final form = loan(ledger, '-1.5', old: kept);
      expect(form.problem, '利率不能是負數');
      expect(form.save(), isFalse);
      expect(ledger.loanOf(ledger.accounts.all.last.id)?.rate, 200);
    });

    test('-0 is no interest, and is kept', () {
      expect(loan(book(), '-0').problem, isNull);
    });
  });

  group('D118: a loan rate that is no number, or above 100%, is refused', () {
    AccountForm loan(Ledger ledger, String rate, {Account? old}) =>
        AccountForm(ledger, old: old)
          ..kind = AccountKind.loan
          ..name = '信貸'
          ..principal = '100,000'
          ..months = '12'
          ..rate = rate;

    test('text that is no number is said so, not kept as no rate', () {
      final ledger = book();
      for (final typed in ['abc', '2,5', '.', '2%%']) {
        final form = loan(ledger, typed);
        expect(form.problem, '利率要填數字，例如 2.15', reason: typed);
        expect(form.rateProblem, '利率要填數字，例如 2.15', reason: typed);
        expect(form.save(), isFalse, reason: typed);
      }
      expect(ledger.accounts.all.map((a) => a.id), ['bank', 'card']);
    });

    test('above 100% is taken for a typo; edited, the loan keeps its rate', () {
      final ledger = book();
      final form = loan(ledger, '120');
      expect(form.problem, '利率不能超過 100%，請確認是否打錯');
      expect(form.rateProblem, isNull);
      expect(form.save(), isFalse);
      expect(ledger.accounts.all.map((a) => a.id), ['bank', 'card']);
      expect(loan(ledger, '2').save(), isTrue);
      final kept = ledger.accounts.all.last;
      final edit = loan(ledger, '100.01', old: kept);
      expect(edit.problem, '利率不能超過 100%，請確認是否打錯');
      expect(edit.save(), isFalse);
      // 2% is 200 hundredths of a percent.
      expect(ledger.loanOf(ledger.accounts.all.last.id)?.rate, 200);
    });

    test('review 33: a rate too small to keep is said, not kept as no '
        'interest; one below nothing by however little is below nothing', () {
      final ledger = book();
      final small = loan(ledger, '0.004');
      expect(small.problem, '利率最小是 0.01%');
      expect(small.rateProblem, '利率最小是 0.01%');
      expect(small.save(), isFalse);
      final below = loan(ledger, '-0.004');
      expect(below.problem, '利率不能是負數');
      expect(below.save(), isFalse);
      expect(ledger.accounts.all.map((a) => a.id), ['bank', 'card']);
    });

    test('review 33: a percent sign and full-width digits are read', () {
      final ledger = book();
      for (final typed in ['2.15%', '2.15 %', '２.１５', '２．１５％']) {
        final form = loan(ledger, typed);
        expect(form.problem, isNull, reason: typed);
        // 2.15% is 215 hundredths of a percent.
        expect(form.typedRate, 215, reason: typed);
      }
      expect(loan(ledger, '2.15%').save(), isTrue);
      expect(ledger.loanOf(ledger.accounts.all.last.id)?.rate, 215);
    });

    test('100% itself, and a rate left empty, are kept', () {
      final ledger = book();
      expect(loan(ledger, '100').problem, isNull);
      expect(loan(ledger, '  ').problem, isNull);
      expect(loan(ledger, '').rateProblem, isNull);
    });

    test('a card is not asked for a rate', () {
      final form = AccountForm(book())
        ..kind = AccountKind.card
        ..name = '卡'
        ..rate = 'abc';
      expect(form.rateProblem, isNull);
    });
  });

  test('a loan keeps its terms, and owes its amount when nothing else is '
      'typed', () {
    final ledger = book();
    final form = AccountForm(ledger)
      ..kind = AccountKind.loan
      ..name = '房貸'
      ..principal = '1,000,000'
      ..rate = '2'
      ..months = '240'
      ..repay = LoanRepay.even
      ..due = 10
      ..payFrom = 'bank';
    expect(form.plan?.first, 5059);
    expect(form.save(), isTrue);
    final loan = ledger.accounts.all.last;
    expect(ledger.balanceService.balance(loan.id), -1000000);
    expect(
      (
        ledger.loanOf(loan.id)?.rate,
        ledger.loanOf(loan.id)?.months,
        ledger.loanOf(loan.id)?.repay,
        loan.dueDay,
        ledger.loanOf(loan.id)?.payFrom,
      ),
      (200, 240, LoanRepay.even, 10, 'bank'),
    );
    final again = AccountForm(ledger, old: loan);
    expect((again.rate, again.months), ('2', '240'));
  });

  test('a picked colour is kept, and none keeps the kind\'s', () {
    final ledger = book();
    final form = AccountForm(ledger)
      ..name = '旅費'
      ..color = 0xFF8E7CC0;
    expect(form.save(), isTrue);
    expect(ledger.accounts.all.last.color, 0xFF8E7CC0);
    final edit = AccountForm(ledger, old: ledger.accounts.all.last)
      ..color = null;
    expect(edit.save(), isTrue);
    expect(ledger.accounts.all.last.color, isNull);
  });

  group('D7: an account keeps its own broker discount', () {
    AccountForm bank(String discount) =>
        AccountForm(book(), old: book().account('bank'))..discount = discount;

    test('typed as a share or in 折, kept in basis points', () {
      expect(bank('0.6').build().brokerDiscount, 6000);
      expect(bank('2.8 折').build().brokerDiscount, 2800);
      expect(bank('2.8 折').problem, isNull);
    });
    test('left empty, the phone-wide one is taken', () {
      expect(bank('').build().brokerDiscount, isNull);
      expect(bank('').problem, isNull);
    });
    test('outside the range or not a number, it is said and not saved', () {
      expect(bank('6').discountProblem, '折扣要大於 0、最多 1（不打折），例如 6 折或 0.6');
      expect(bank('0').problem, '折扣要大於 0、最多 1（不打折），例如 6 折或 0.6');
      expect(bank('六折').problem, '看不懂這個折扣，請寫成 6 折或 0.6');
      expect(bank('6').save(), isFalse);
    });
    test('0.6 折 is refused with the two ways; ６折 is 6 折 (D86)', () {
      expect(bank('0.6折').problem, '看不懂這個折扣，請寫成 6 折或 0.6');
      expect(bank('0.6折').save(), isFalse);
      expect(bank('６折').build().brokerDiscount, 6000);
      expect(bank('０．６').problem, isNull);
    });
    test('saved, and shown again as typed', () {
      final ledger = book();
      final form = AccountForm(ledger, old: ledger.account('bank'))
        ..discount = '0.28';
      expect(form.save(), isTrue);
      expect(ledger.account('bank').brokerDiscount, 2800);
      expect(AccountForm(ledger, old: ledger.account('bank')).discount, '0.28');
    });
    test('a card, a loan or a person keeps none', () {
      final card = AccountForm(book(), old: book().account('card'))
        ..discount = '0.6';
      expect(card.trades, isFalse);
      expect(card.build().brokerDiscount, isNull);
      expect(card.discountProblem, isNull);
    });
  });

  test('review 53, 2: a loan being changed is worked out on what it still '
      'owes over the months left, a new rate applying to that', () {
    final ledger = Ledger(
      today: DateTime.utc(2026, 10, 4),
      loans: {
        'car': LoanTerms(
          rate: 250,
          months: 120,
          repay: LoanRepay.even,
          start: DateTime.utc(2021, 10, 4),
        ),
      },
      accounts: [
        const Account('bank', '銀行', AccountKind.bank, 5000),
        const Account(
          'car',
          '車貸',
          AccountKind.loan,
          -600000,
          principal: 1200000,
        ),
      ],
      categories: [],
      entries: const [],
      holdings: const [],
      budgets: const [],
      recurring: const [],
      dataSource: _Nowhere(),
    );
    final form = AccountForm(ledger, old: ledger.account('car'));
    // 600,000 owed, 120 - 60 months gone = 60 left, at 2.5%: 10,648.
    expect(form.plan?.first, 10648);
    form.rate = '3';
    // The same 600,000 over the same 60 months at 3%:
    // 600,000 * 0.25% * 1.0025^60 / (1.0025^60 - 1) = 10,781.2 -> 10,781;
    // not 11,587, the original 1,200,000 over 120 again.
    expect(form.plan?.first, 10781);
  });

  test('review 76, 2: a loan keeps the day its terms last changed, and the '
      'form counts from it as the loan\'s page does', () {
    Ledger book(DateTime? changedOn) => Ledger(
      today: DateTime.utc(2026, 10, 4),
      loans: {
        'car': LoanTerms(
          rate: 250,
          months: 120,
          repay: LoanRepay.even,
          start: DateTime.utc(2021, 10, 4),
          changedOn: changedOn,
        ),
      },
      accounts: [
        const Account('bank', '銀行', AccountKind.bank, 5000),
        const Account(
          'car',
          '車貸',
          AccountKind.loan,
          -600000,
          principal: 1200000,
        ),
      ],
      categories: [],
      entries: const [],
      holdings: const [],
      budgets: const [],
      recurring: const [],
      dataSource: _Nowhere(),
    );
    final kept = DateTime.utc(2024, 1, 2);
    final form = AccountForm(book(kept), old: book(kept).account('car'));
    form.name = '車貸';
    expect(form.loanTerms?.changedOn, kept);
    form.months = '120';
    expect(form.loanTerms?.changedOn, kept);
    form.rate = '3';
    expect(form.loanTerms?.changedOn, DateTime.utc(2026, 10, 4));
    // What the form shows is what the page reads once saved.
    final saved = book(DateTime.utc(2026, 10, 4));
    expect(
      form.plan,
      LoanProgress(
        owed: 600000,
        rate: 300,
        months: 120,
        repay: LoanRepay.even,
        start: DateTime.utc(2021, 10, 4),
        today: saved.today,
        since: saved.loanOf('car')?.changedOn,
        borrowed: 1200000,
      ).plan,
    );
    // A new loan holds its terms from its start.
    expect(AccountForm(book(null)).loanTerms?.changedOn, isNull);
  });

  group('D135: a loan\'s 開始日', () {
    // 120,000 at 0% over 12 months, 本金平均攤還; one payment booked on
    // 1/5, which starts it while no day is kept.
    Ledger loanBook() => Ledger(
      today: DateTime.utc(2026, 1, 20),
      loans: const {
        'car': LoanTerms(rate: 0, months: 12, repay: LoanRepay.principal),
      },
      accounts: const [
        Account('bank', '銀行', AccountKind.bank, 500000),
        Account('car', '車貸', AccountKind.loan, -120000, principal: 120000),
      ],
      categories: [],
      entries: [
        TransferDrafts.between(
          id: 'pay1',
          date: DateTime.utc(2026, 1, 5),
          amount: 10000,
          from: 'bank',
          to: 'car',
        ),
      ],
      holdings: const [],
      budgets: const [],
      recurring: const [],
      dataSource: _Nowhere(),
    );

    test('starts at the first payment, and keeps none unchanged', () {
      final ledger = loanBook();
      final form = AccountForm(ledger, old: ledger.account('car'));
      expect(form.start, DateTime.utc(2026, 1, 5));
      expect(form.firstPaid, DateTime.utc(2026, 1, 5));
      // 110,000 over the 11 months left.
      expect(form.plan?.first, 10000);
      expect(form.loanTerms?.start, isNull);
      expect(form.startProblem, isNull);
    });

    test('an earlier day moves 每月約, the total and the repayment draft', () {
      final ledger = loanBook();
      final form = AccountForm(ledger, old: ledger.account('car'))
        ..start = DateTime.utc(2025, 12, 5);
      // December's payment was due too: 110,000 over the 10 months left.
      expect(form.plan?.first, 11000);
      expect(form.problem, isNull);
      expect(form.save(), isTrue);
      final car = ledger.account('car');
      expect(ledger.loanOf(car.id)?.start, DateTime.utc(2025, 12, 5));
      expect(ledger.balanceService.loanStart(car), DateTime.utc(2025, 12, 5));
      // The opening is untouched: the start is a term, not a balance.
      expect(ledger.balanceService.balance('car'), -110000);
    });

    test('a day after the first payment is refused and said why', () {
      final ledger = loanBook();
      final form = AccountForm(ledger, old: ledger.account('car'))
        ..start = DateTime.utc(2026, 1, 6);
      expect(form.startProblem, LoanFormWords.startAfterFirstPaid);
      expect(form.problem, LoanFormWords.startAfterFirstPaid);
      expect(form.save(), isFalse);
    });
  });

  group('D134: 期初餘額 apart from 目前餘額', () {
    // A bank with 10,000 at the start and a card owing 1,000 at the
    // start, each with one spending on 11/10; the book's first record is
    // older, on 11/1.
    Ledger book() => Ledger(
      today: DateTime.utc(2026, 12, 1),
      accounts: const [
        Account('bank', '銀行', AccountKind.bank, 10000),
        Account('cash', '現金', AccountKind.cash, 0),
        Account(
          'card',
          '卡',
          AccountKind.card,
          -1000,
          closingDay: 20,
          dueDay: 5,
        ),
      ],
      categories: [],
      entries: [
        Entry(
          id: 'old',
          date: DateTime.utc(2026, 11, 1),
          type: EntryType.expense,
          amount: 100,
          account: 'cash',
          category: '飲食',
        ),
        for (final a in ['bank', 'card'])
          Entry(
            id: 'e$a',
            date: DateTime.utc(2026, 11, 10),
            type: EntryType.expense,
            amount: 500,
            account: a,
            category: '飲食',
          ),
      ],
      holdings: const [],
      budgets: const [],
      recurring: const [],
      dataSource: _Nowhere(),
    );

    test('shown with records, and says older records move the balance', () {
      final l = book();
      expect(AccountForm(l).opensApart, isFalse);
      final form = AccountForm(l, old: l.account('bank'));
      expect(form.opensApart, isTrue);
      expect(form.opening, '10000');
      expect(form.backdatedAhead, isTrue);
      expect(AccountForm(l, old: l.account('cash')).backdatedAhead, isFalse);
    });

    test('the opening moves; no 對帳調整; net worth follows', () {
      final l = book();
      final before = l.balanceService.netWorthAt(l.today);
      final form = AccountForm(l, old: l.account('bank'))..opening = '12000';
      expect(form.adjustmentAhead, isNull);
      expect(form.save(), isTrue);
      expect(l.account('bank').opening, 12000);
      expect(l.balanceService.balance('bank'), 11500);
      expect(l.entries.all, hasLength(3), reason: 'no 對帳調整 written');
      expect(l.balanceService.netWorthAt(l.today), before + 2000);
    });

    test('a card\'s 期初欠款, and its statement follows', () {
      final l = book();
      final dueBefore = l.statementService.statementDue(l.account('card'));
      final form = AccountForm(l, old: l.account('card'));
      expect(form.opening, '1000');
      form.opening = '1500';
      expect(form.save(), isTrue);
      expect(l.account('card').opening, -1500);
      expect(l.balanceService.balance('card'), -2000);
      expect(
        l.statementService.statementDue(l.account('card')),
        dueBefore + 500,
      );
    });

    test('目前餘額 still writes the 對帳調整 (D130), the opening kept', () {
      final l = book();
      final form = AccountForm(l, old: l.account('bank'))..balance = '9000';
      expect(form.adjustmentAhead, '會在今天新增一筆對帳調整 −500');
      expect(form.save(), isTrue);
      expect(l.account('bank').opening, 10000);
      expect(l.balanceService.balance('bank'), 9000);
    });

    test('review 63, 2: a card\'s hint is signed as its field changes', () {
      final l = book();
      // Owes 1,500; typed 2,000: +500, though the entry is spending.
      final form = AccountForm(l, old: l.account('card'))..balance = '2000';
      expect(form.adjustmentAhead, '會在今天新增一筆對帳調整 +500');
    });

    test('both at once are refused, each said why', () {
      final l = book();
      final form = AccountForm(l, old: l.account('bank'))
        ..opening = '12000'
        ..balance = '1';
      expect(form.problem, OpeningWords.bothChanged);
      form.balance = '9500';
      form.opening = '1.2.3';
      expect(form.openingProblem, isNotNull);
    });
  });

  group('a new account that starts where a slip of the keys would put it '
      'is asked about first', () {
    Ledger empty() => Ledger(
      today: DateTime.utc(2026, 12, 1),
      accounts: const [],
      categories: [],
      entries: const [],
      holdings: const [],
      budgets: const [],
      recurring: const [],
      dataSource: _Nowhere(),
    );

    test('a bank account below zero', () {
      final form = AccountForm(empty())
        ..name = '銀行'
        ..balance = '-5000';
      expect(form.problem, isNull, reason: 'it can be kept');
      expect(form.saveDoubt, negativeOpeningWords);
      form.balance = '5000';
      expect(form.saveDoubt, isNull);
    });

    test('a card owing more than its limit', () {
      final form = AccountForm(empty())
        ..name = '卡'
        ..kind = AccountKind.card
        ..limit = '10000'
        ..balance = '12000';
      expect(form.saveDoubt, overLimitWords);
      form.balance = '8000';
      expect(form.saveDoubt, isNull);
      form
        ..balance = '12000'
        ..limit = '';
      expect(form.saveDoubt, isNull, reason: 'no limit, nothing past it');
    });

    test('an account being changed is not asked again', () {
      final l = empty()
        ..accountCommands.addAccount(
          const Account('bank', '銀行', AccountKind.bank, -5000),
        );
      final form = AccountForm(l, old: l.account('bank'));
      expect(form.saveDoubt, isNull);
    });
  });
}
