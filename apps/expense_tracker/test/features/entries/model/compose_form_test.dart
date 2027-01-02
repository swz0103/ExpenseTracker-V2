import 'package:core/foundation_values.dart' show BusinessDate;
import 'package:core/fx/dated_figures.dart' show DatedFigures, MarketHistory;
import 'package:expense_tracker/src/core/ledger/persistence/ledger_data_source.dart';
import 'package:expense_tracker/src/core/ledger/persistence/codec/record_json.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/trading.dart';
import 'package:expense_tracker/src/features/entries/model/compose_form.dart';
import 'package:flutter_test/flutter_test.dart';

/// Keeps nothing.
final class _Nowhere implements LedgerDataSource {
  @override
  Future<void> keep(WriteBatch batch) async {}

  @override
  Future<Ledger> load() => throw UnimplementedError();
}

void main() {
  final day = DateTime.utc(2026, 10, 4);

  Ledger book() => Ledger(
    today: day,
    accounts: const [
      Account('bank', '銀行', AccountKind.bank, 100000),
      Account('cash', '現金', AccountKind.cash, 2000),
    ],
    categories: [
      Category('飲食', 'food', 0xFF5C9A83),
      Category('居家', 'home', 0xFF5B8DB0),
    ],
    entries: const [],
    holdings: const [],
    budgets: const [],
    recurring: const [],
    dataSource: _Nowhere(),
  );

  group('filled in from a draft', () {
    Entry draft({
      String id = 'capture-a',
      String account = 'cash',
      int amount = 75,
    }) => Entry(
      id: id,
      date: DateTime.utc(2026, 10, 3),
      type: EntryType.expense,
      amount: amount,
      account: account,
      category: '飲食',
      merchant: '早餐店',
    );
    ComposeForm formOf(Ledger ledger, Entry draft) =>
        ComposeForm(ledger, type: EntryType.expense, draft: draft);

    test('that has an id, the entry written is that one', () {
      final form = formOf(book(), draft());
      expect((form.build().id, form.build().account), ('capture-a', 'cash'));
      expect(form.build().merchant, '早餐店');
    });

    test('that has none, it gets its own', () {
      expect(formOf(book(), draft(id: '')).build().id, isNotEmpty);
    });

    test('its shop shows as an entry\'s does, but with the amount still to '
        'type the keypad stays', () {
      expect(formOf(book(), draft()).more, isTrue);
      expect(formOf(book(), draft(amount: 0)).more, isFalse);
    });

    test('with the id of an entry in the book, that one is not written '
        'over', () {
      final ledger = book()..entryCommands.add(draft());
      expect(formOf(ledger, draft()).build().id, isNot('capture-a'));
    });

    test('that names no account, the usual one stays', () {
      final ledger = book();
      final usual = ComposeForm(ledger, type: EntryType.expense).account;
      expect(formOf(ledger, draft(account: '')).build().account, usual);
    });
  });

  test('an entry carrying a tag twice loads it once', () {
    final form = ComposeForm(book(), type: EntryType.expense)
      ..load(
        Entry(
          id: 'x',
          date: DateTime.utc(2026, 9, 1),
          type: EntryType.expense,
          amount: 100,
          account: 'bank',
          category: '飲食',
          tags: const ['旅行', '家用', '旅行'],
        ),
      );
    expect(form.tags, ['旅行', '家用']);
  });

  test('a reconciliation a book kept before the mark takes it as it '
      'is edited, so a new note leaves it one', () {
    final old = Entry(
      id: 'r',
      date: DateTime.utc(2026, 9, 1),
      type: EntryType.expense,
      amount: 2000,
      account: 'cash',
      category: feeCategory,
      note: reconcileNote,
    );
    expect((old.mark, old.isReconciliation), (null, true));
    final form = ComposeForm(book(), type: EntryType.expense)..load(old);
    form.note = '錢包盤點';
    final edited = form.build();
    expect(edited.mark, EntryMark.reconciliation);
    expect((edited.isReconciliation, edited.spending), (true, 0));
    // An ordinary spending takes no mark.
    final plain = ComposeForm(book(), type: EntryType.expense)
      ..load(
        Entry(
          id: 'p',
          date: DateTime.utc(2026, 9, 1),
          type: EntryType.expense,
          amount: 100,
          account: 'bank',
          category: '飲食',
        ),
      );
    expect(plain.build().mark, isNull);
  });

  test('a new expense starts on the first account, today', () {
    final form = ComposeForm(book(), type: EntryType.expense);
    expect(form.mode, ComposeMode.expense);
    expect(form.account, 'bank');
    expect(form.to, 'cash');
    expect(form.date, day);
    expect(form.amount, 0);
    expect(form.problem, isNotNull);
    form.setAmount(180);
    expect(form.sign, '−');
    expect(form.problem, isNull);
    final entry = form.build();
    expect(entry.amount, 180);
    expect(entry.account, 'bank');
    expect(entry.type, EntryType.expense);
  });

  test(
    "a trade's amount follows shares and price, and the price the amount",
    () {
      final form = ComposeForm(book(), type: EntryType.buy)..holding = '2330';
      form
        ..setShares(1000)
        ..setPrice(600.5);
      expect(form.amount, 600500);
      form.setAmount(610000);
      expect(form.price, 610);
      final (fee, tax) = form.charges;
      expect(fee, brokerFee(610000, 1000));
      expect(tax, 0);
      expect(form.settlement, 610000 + fee);
      // A fee typed from the broker's slip is kept over the suggestion.
      form.tradeFee = 500;
      expect(form.settlement, 610500);
    },
  );

  test('a trade keeps the price typed where its amount does not tell it', () {
    final form = ComposeForm(book(), type: EntryType.buy)..holding = '2330';
    form
      ..setShares(3)
      ..setPrice(96.35);
    final kept = form.build();
    expect((kept.amount, kept.price), (289, 96.35));

    // Opened again it is the price typed, which the shares then follow.
    final again = ComposeForm(book(), type: EntryType.buy, editing: kept);
    expect(again.price, 96.35);
    expect(again.build().price, 96.35);
    again.setShares(7);
    expect((again.build().amount, again.build().price), (674, 96.35));
    // The amount typed in its place is what each share comes to.
    again.setAmount(700);
    expect((again.build().price, again.build().sharePrice), (null, 100));
  });

  test('an older trade opened and saved takes no price, until one is '
      'typed', () {
    final old = Entry(
      id: 'o',
      date: DateTime.utc(2026, 9, 1),
      type: EntryType.buy,
      amount: 289,
      account: 'bank',
      holding: '2330',
      shares: 3,
      fee: 1,
    );
    final form = ComposeForm(book(), type: EntryType.buy, editing: old);
    expect(form.build().price, isNull);
    form.setPrice(96.35);
    expect((form.build().amount, form.build().price), (289, 96.35));
  });

  test("a trade's fee is suggested at the broker's discount given", () {
    final form = ComposeForm(book(), type: EntryType.buy, brokerDiscount: 2800)
      ..holding = '2330';
    form
      ..setShares(1000)
      ..setPrice(100);
    // 100,000 x 0.001425 = 142.5; x 0.28 = 39.9 -> 39.
    expect(form.charges, (39, 0));
    // Without one, 6折: 142.5 x 0.6 = 85.5 -> 85.
    final usual = ComposeForm(book(), type: EntryType.buy)..holding = '2330';
    usual
      ..setShares(1000)
      ..setPrice(100);
    expect(usual.charges, (85, 0));
  });

  test("a trade's fee is at least the broker's minimums as set", () {
    ComposeForm at(BrokerMinimums m, int shares, int price) =>
        ComposeForm(book(), type: EntryType.buy, brokerMinimums: m)
          ..holding = '2330'
          ..setShares(shares)
          ..setPrice(price.toDouble());
    // 1,000 x 10 = 10,000; x 0.001425 x 0.6 = 8.55: below the minimum.
    expect(at(BrokerMinimums.standard, 1000, 10).charges, (20, 0));
    const set = BrokerMinimums(boardLot: 10, oddLot: 0);
    expect(at(set, 1000, 10).charges, (10, 0));
    // 10 shares at 10: 0.0855, an odd lot: NT\$1 as usual, 0 as set.
    expect(at(BrokerMinimums.standard, 10, 10).charges, (1, 0));
    expect(at(set, 10, 10).charges, (0, 0));
  });

  test("a trade's fee is suggested at its account's own discount", () {
    final ledger = book();
    ledger.accountCommands.updateAccount(
      ledger.account('bank').copyWith(brokerDiscount: 2800),
    );
    final form = ComposeForm(ledger, type: EntryType.buy)..holding = '2330';
    form
      ..setShares(1000)
      ..setPrice(100);
    // 100,000 x 0.001425 = 142.5; x 0.28 = 39.9 -> 39, not the 6折 85.
    expect(form.account, 'bank');
    expect(form.tradeDiscount, 2800);
    expect(form.charges, (39, 0));
    // Paid from cash, which keeps none: the phone-wide 6折, 85.
    form.account = 'cash';
    expect(form.tradeDiscount, 6000);
    expect(form.charges, (85, 0));
  });

  test('a day-trade sale changed keeps the flag and its tax rate', () {
    // 1000 shares sold for 100,000 the day they were bought: tax at the
    // day-trade rate 0.15% = 150, fee at 6折 = 85.
    final sold = Entry(
      id: 's',
      date: day,
      type: EntryType.sell,
      amount: 100000,
      account: 'bank',
      category: investmentCategory,
      holding: '2330',
      shares: 1000,
      fee: 85,
      tax: 150,
      dayTrade: true,
    );
    final form = ComposeForm(book(), type: EntryType.sell, editing: sold);
    expect(form.dayTrade, isTrue);
    // Kept as suggested, so read as untouched: it follows the price.
    expect(form.tradeTax, isNull);
    expect(form.charges, (85, 150));
    form.setPrice(200);
    // 200,000 x 0.15% = 300.
    expect(form.charges.$2, 300);
    expect(form.build().dayTrade, isTrue);
    // A sale that is not one is taxed at 0.3%: 100,000 x 0.3% = 300.
    final plain = ComposeForm(book(), type: EntryType.sell)
      ..holding = '2330'
      ..setShares(1000)
      ..setPrice(100);
    expect(plain.charges.$2, 300);
    expect(plain.build().dayTrade, isFalse);
  });

  test('a fee typed stays when the shares change; one untouched follows', () {
    // 1000 shares at 100 = 100,000; fee 85 as suggested at 6折, so the
    // saved entry reads as untouched.
    final bought = Entry(
      id: 'b',
      date: day,
      type: EntryType.buy,
      amount: 100000,
      account: 'bank',
      holding: '2330',
      shares: 1000,
      fee: 85,
    );
    final untouched = ComposeForm(book(), type: EntryType.buy, editing: bought)
      ..setShares(2000);
    // 200,000 x 0.000855 = 171.
    expect(untouched.build().fee, 171);
    // A fee of 50 was typed from the broker's slip: it stays.
    final slip = Entry(
      id: 'b',
      date: day,
      type: EntryType.buy,
      amount: 100000,
      account: 'bank',
      holding: '2330',
      shares: 1000,
      fee: 50,
    );
    final typed = ComposeForm(book(), type: EntryType.buy, editing: slip)
      ..setShares(2000);
    expect(typed.build().fee, 50);
    // Typed now, it stays through a change of price as well.
    untouched
      ..tradeFee = 120
      ..setPrice(110);
    expect(untouched.build().fee, 120);
  });

  test('a back-dated sale is costed from the lots of its day', () {
    Entry buy(String id, DateTime on, int amount) => Entry(
      id: id,
      date: on,
      type: EntryType.buy,
      amount: amount,
      account: 'bank',
      holding: '2330',
      shares: 1000,
    );
    final ledger = Ledger(
      today: day,
      accounts: const [Account('bank', '銀行', AccountKind.bank, 1000000)],
      categories: const [],
      entries: [
        buy('b1', DateTime.utc(2026, 1, 5), 100000),
        buy('b2', DateTime.utc(2026, 3, 5), 200000),
      ],
      holdings: const [],
      budgets: const [],
      recurring: const [],
      dataSource: _Nowhere(),
    );
    final form = ComposeForm(ledger, type: EntryType.sell)
      ..holding = '2330'
      ..average = true
      ..setShares(1000);
    // Today both lots: 300,000 for 2000 shares, 1000 of them 150,000.
    expect(form.saleCost, 150000);
    // On Feb 1 only the first lot was held: 1000 shares cost 100,000.
    form.date = DateTime.utc(2026, 2, 1);
    expect(form.saleCost, 100000);
    // 1500 shares were more than held then.
    form.setShares(1500);
    expect(form.saleCost, isNull);
  });

  test('a split must add up to the amount', () {
    final form = ComposeForm(book(), type: EntryType.expense)
      ..setAmount(300)
      ..category = '飲食'
      ..toggleSplit()
      ..setPart(0, 200)
      ..addPart('居家');
    expect(form.parts, [('飲食', 200), ('居家', 100)]);
    expect(form.problem, isNull);
    form.setPart(1, 50);
    expect(form.problem, contains('差 50'));
    form.evenly();
    expect(form.parts, [('飲食', 150), ('居家', 150)]);
    expect(form.build().parts, hasLength(2));
  });

  test('a split part of nothing is refused', () {
    // 300 + 0: everything shared out, then one more part with nothing.
    final form = ComposeForm(book(), type: EntryType.expense)
      ..setAmount(300)
      ..category = '飲食'
      ..toggleSplit()
      ..addPart('居家');
    expect(form.parts, [('飲食', 300), ('居家', 0)]);
    expect(form.problem, '拆分的每一項金額都要大於 0');
  });

  test('a split of one part must still add up to the amount', () {
    final form = ComposeForm(book(), type: EntryType.expense)
      ..setAmount(300)
      ..category = '飲食'
      ..toggleSplit()
      ..setAmount(500);
    // 500 − 300 = 200.
    expect(form.problem, '拆分的金額要等於總額（差 200）');
  });

  test('buying shares past the cash held warns, and may still be saved', () {
    final ledger = book();
    final form = ComposeForm(ledger, type: EntryType.buy)
      ..holding = '2330'
      ..account = 'cash'
      ..tradeFee = 20;
    form
      ..setShares(10)
      ..setPrice(300);
    // 2,000 − (3,000 + 20) = −1,020.
    expect(form.problem, isNull);
    expect(form.warning, '扣款後餘額為負（−1,020）');
    // Not how much while amounts are hidden.
    ledger.amounts.toggle();
    expect(form.warning, '扣款後餘額為負');
    ledger.amounts.toggle();
    ledger.entryCommands.save(form.buildAll());
    expect(ledger.balanceService.balance('cash'), -1020);
    // Within what is held, nothing to say.
    final paid = ComposeForm(ledger, type: EntryType.buy)
      ..holding = '2330'
      ..account = 'bank'
      ..tradeFee = 20;
    paid
      ..setShares(10)
      ..setPrice(300);
    expect(paid.warning, isNull);
  });

  test('lending needs someone to lend to', () {
    final form = ComposeForm(book(), type: EntryType.expense)
      ..setAmount(500)
      ..lend(back: false);
    expect(form.tab, ComposeMode.expense);
    expect(form.problem, '請選擇代墊對象');
  });

  test('moving to another tab keeps the receipt photo only', () {
    final form = ComposeForm(book(), type: EntryType.expense)
      ..setAmount(120)
      ..receipt = 'receipt.jpg';
    form.switchTo(ComposeMode.income);
    expect(form.amount, 0);
    expect(form.receipt, 'receipt.jpg');
    expect(form.type, EntryType.income);
  });

  test('an entry opened to change reads back the same', () {
    final ledger = book();
    final saved = Entry(
      id: 'lunch',
      date: DateTime.utc(2026, 10, 2),
      type: EntryType.expense,
      amount: 95,
      account: 'cash',
      category: '飲食',
      merchant: '便當店',
      note: '午餐',
    );
    ledger.entryCommands.add(saved);
    final form = ComposeForm(ledger, type: saved.type, editing: saved);
    expect(form.more, isTrue);
    final again = form.build();
    expect(again.id, 'lunch');
    expect(
      (again.amount, again.account, again.merchant, again.note),
      (95, 'cash', '便當店', '午餐'),
    );
  });

  test('while splitting, a category is added as a part or taken away', () {
    final form = ComposeForm(book(), type: EntryType.expense)
      ..setAmount(300)
      ..category = '飲食'
      ..toggleSplit();
    expect(form.parts, [('飲食', 300)]);
    form
      ..setPart(0, 200)
      ..addPart('居家');
    expect(form.parts, [('飲食', 200), ('居家', 100)]);
    form.setPart(0, 0);
    expect(form.parts, [('居家', 100)]);
  });

  test('a transfer turned round swaps its accounts', () {
    final form = ComposeForm(book(), type: EntryType.transfer)
      ..account = 'bank'
      ..to = 'cash'
      ..swapEnds();
    expect((form.account, form.to), ('cash', 'bank'));
  });

  test('transfers made alike twice lately are offered again', () {
    final ledger = book();
    Entry move(String id, int days, int amount) => Entry(
      id: id,
      date: day.subtract(Duration(days: days)),
      type: EntryType.transfer,
      amount: amount,
      account: 'bank',
      to: 'cash',
    );
    ledger
      ..entryCommands.add(move('a', 30, 3000))
      ..entryCommands.add(move('b', 2, 3000))
      ..entryCommands.add(move('c', 5, 800));
    final usual = ledger.entryQueryService.usualTransfers();
    expect([for (final e in usual) (e.id, e.amount)], [('b', 3000)]);
    final form = ComposeForm(ledger, type: EntryType.transfer)
      ..account = 'cash'
      ..to = 'bank'
      ..startTransferFrom(usual.single);
    expect((form.account, form.to, form.amount), ('bank', 'cash', 3000));
  });

  test('income recorded alike three times lately is offered again', () {
    final ledger = book();
    for (final (i, days) in const [5, 35, 65].indexed) {
      ledger.entryCommands.add(
        Entry(
          id: 'pay$i',
          date: day.subtract(Duration(days: days)),
          type: EntryType.income,
          amount: 52000,
          account: 'bank',
          category: '薪資',
        ),
      );
    }
    expect(ledger.entryQueryService.usual(), isEmpty);
    expect(
      [for (final e in ledger.entryQueryService.usual(income: true)) e.id],
      ['pay0'],
    );
  });

  Ledger withFriends() => book()
    ..accountCommands.addAccount(
      const Account('ann', '阿安', AccountKind.receivable, 0),
    )
    ..accountCommands.addAccount(
      const Account('bo', '小博', AccountKind.receivable, 0),
    );

  test('one from 通知匣 paid for others keeps its id once: on the own '
      'share, or on the first person when nothing is one\'s own', () {
    final draft = Entry(
      id: 'capture-a',
      date: DateTime.utc(2026, 10, 3),
      type: EntryType.expense,
      amount: 1800,
      account: 'cash',
      category: '飲食',
    );
    ComposeForm shared() =>
        ComposeForm(withFriends(), type: EntryType.expense, draft: draft)
          ..lendTo(['ann', 'bo']);
    List<bool> kept(ComposeForm form) => [
      for (final e in form.buildAll()) e.id == 'capture-a',
    ];
    expect(kept(shared()), [true, false, false]);
    expect(kept(shared()..lent = [('ann', 900), ('bo', 900)]), [true, false]);
  });

  test('a spending paid partly for others is written as one', () {
    final ledger = withFriends();
    final form = ComposeForm(ledger, type: EntryType.expense)
      ..category = '飲食'
      ..lendTo(['ann', 'bo'])
      ..setAmount(1800);
    expect(form.lent, [('ann', 600), ('bo', 600)]);
    expect(form.own, 600);
    expect(form.problem, isNull);
    final made = form.buildAll();
    expect(
      [for (final e in made) (e.type, e.amount, e.to)],
      [
        (EntryType.expense, 600, null),
        (EntryType.transfer, 600, 'ann'),
        (EntryType.transfer, 600, 'bo'),
      ],
    );
    expect({for (final e in made) e.group}.single, isNotNull);
    ledger.entryCommands.addAll(made);
    expect(ledger.balanceService.balance('ann'), 600);
    expect(ledger.reportService.expense(2026, 10), 600);
    // Opened again from any of them, the whole comes back.
    final again = ComposeForm(
      ledger,
      type: EntryType.transfer,
      editing: made[2],
    );
    expect(
      (again.mode, again.amount, again.own),
      (ComposeMode.expense, 1800, 600),
    );
    expect(again.lent, [('ann', 600), ('bo', 600)]);
    again.setLent(1, 300);
    ledger.entryCommands.save(again.buildAll(), replacing: again.openedIds);
    expect(ledger.balanceService.balance('bo'), 300);
    expect(ledger.reportService.expense(2026, 10), 900);
    expect(ledger.entryQueryService.groupOf(made.first), hasLength(3));
  });

  test('one\'s own share typed keeps what is paid for each other person, '
      'and the whole follows', () {
    final form = ComposeForm(withFriends(), type: EntryType.expense)
      ..category = '飲食'
      ..lendTo(['ann', 'bo'])
      ..setAmount(1800)
      ..setLent(1, 300);
    expect(form.own, 900);
    form.setOwn(500);
    expect(form.own, 500);
    expect(form.lent, [('ann', 600), ('bo', 300)]);
    expect(form.amount, 1400);
  });

  test('all of it paid for one person is a plain 代墊', () {
    final ledger = withFriends();
    final form = ComposeForm(ledger, type: EntryType.expense)
      ..lendTo(['ann'])
      ..setAmount(500)
      ..setLent(0, 500);
    expect(form.own, 0);
    final made = form.buildAll().single;
    expect((made.type, made.to, made.group), (EntryType.transfer, 'ann', null));
    expect(form.problem, isNull);
  });

  test('paying for others and splitting do not mix', () {
    final form = ComposeForm(withFriends(), type: EntryType.expense)
      ..setAmount(300)
      ..toggleSplit()
      ..lendTo(['ann']);
    expect(form.parts, isNull);
    form.toggleSplit();
    expect(form.parts, isNull);
    expect(form.lent, [('ann', 150)]);
  });

  test('more paid for others than the whole is refused', () {
    final form = ComposeForm(withFriends(), type: EntryType.expense)
      ..setAmount(300)
      ..lendTo(['ann'])
      ..setLent(0, 400);
    expect(form.problem, '代墊的金額超過總額（多 100）');
  });

  test('對方還錢 starts with all they owe, and each sum can be left out', () {
    Entry paidFor(String id, int day, int amount) => Entry(
      id: id,
      date: DateTime.utc(2026, 10, day),
      type: EntryType.transfer,
      amount: amount,
      account: 'bank',
      to: 'ann',
    );
    final ledger = Ledger(
      today: day,
      accounts: const [
        Account('bank', '銀行', AccountKind.bank, 100000),
        Account('ann', '阿安', AccountKind.receivable, 0),
      ],
      categories: const [],
      entries: [paidFor('lunch', 1, 300), paidFor('taxi', 2, 200)],
      holdings: const [],
      budgets: const [],
      recurring: const [],
      dataSource: _Nowhere(),
    );
    final form = ComposeForm(ledger, type: EntryType.income)
      ..lend(back: true)
      ..to = 'ann'
      ..payAll();
    expect(form.paying, {'lunch', 'taxi'});
    expect(form.amount, 500);

    // The taxi left owed: only the lunch is paid back.
    form.togglePaying('taxi');
    expect(form.paying, {'lunch'});
    expect(form.amount, 300);
    // Nothing ticked pays nothing, never less.
    form.togglePaying('lunch');
    expect(form.amount, 0);
    form.togglePaying('taxi');
    expect(form.amount, 200);
  });

  test('a transfer shows what each end holds once it is made', () {
    final form = ComposeForm(book(), type: EntryType.transfer)
      ..account = 'bank'
      ..to = 'cash'
      ..setAmount(500);
    expect((form.fromAfter, form.toAfter), (99500, 2500));
    // A fee comes off the end it is paid from only.
    form.fee = 15;
    expect((form.fromAfter, form.toAfter), (99485, 2500));
  });

  test('another end works out what is received again', () {
    final form = ComposeForm(book(), type: EntryType.transfer)..received = 70;
    form.setTo('bank');
    expect((form.to, form.received), ('bank', null));
    form.received = 70;
    form.setFrom('cash');
    expect((form.account, form.received), ('cash', null));
  });

  test('the row of categories keeps the one chosen in sight', () {
    final ledger = Ledger(
      today: day,
      accounts: const [Account('bank', '銀行', AccountKind.bank, 0)],
      categories: [
        for (final n in ['飲食', '交通', '居家', '娛樂', '醫療', '教育'])
          Category(n, 'other', 0xFF000000),
      ],
      entries: const [],
      holdings: const [],
      budgets: const [],
      recurring: const [],
      dataSource: _Nowhere(),
    );
    final form = ComposeForm(ledger, type: EntryType.expense);
    final first = form.categoryRow();
    expect(first.shown, hasLength(4));
    expect(first.more, isTrue);

    // One beyond the four takes the last place.
    final last = ledger.nameService.categoriesByUse(income: false).last;
    form.category = last;
    final row = form.categoryRow();
    expect(row.shown, [...first.shown.take(3), last]);
  });

  test('splitting shows each part and what is left of the amount', () {
    final form = ComposeForm(book(), type: EntryType.expense)
      ..setAmount(1000)
      ..toggleSplit();
    form.parts = [('飲食', 600), ('居家', 300)];
    expect(form.splitLeft, 100);
    expect(form.categoryRow().shown, containsAll(['飲食', '居家']));
    expect(form.categoryRow().more, isTrue);
    form.parts = [('飲食', 700), ('居家', 400)];
    expect(form.splitLeft, -100);
  });

  test('a sale costs what was paid, first in or on average', () {
    Entry buy(String id, int d, int amount) => Entry(
      id: id,
      date: DateTime.utc(2026, 9, d),
      type: EntryType.buy,
      amount: amount,
      account: 'bank',
      holding: '2330',
      shares: 10,
    );
    final ledger = Ledger(
      today: day,
      accounts: const [Account('bank', '銀行', AccountKind.bank, 100000)],
      categories: const [],
      entries: [buy('a', 1, 10000), buy('b', 2, 20000)],
      // Nothing held before: the two buys are all there is.
      holdings: const [],
      budgets: const [],
      recurring: const [],
      dataSource: _Nowhere(),
    );
    final form = ComposeForm(ledger, type: EntryType.sell)
      ..holding = '2330'
      ..shares = 10;
    expect(form.saleCost, 10000);
    form.average = true;
    expect(form.saleCost, 15000);
    // More than are held has no cost; nor has a buy, or no holding.
    form.shares = 30;
    expect(form.saleCost, isNull);
    form
      ..shares = 10
      ..trade = EntryType.buy;
    expect(form.saleCost, isNull);
    form
      ..trade = EntryType.sell
      ..holding = null;
    expect(form.saleCost, isNull);
    // Settled two exchange days on: Friday's trade on Tuesday.
    form.date = DateTime.utc(2026, 10, 2);
    expect(form.settles.value, BusinessDate(2026, 10, 6));
    // Wed 10-07: Fri 10-09 is 補假, so Mon 10-12.
    form.date = DateTime.utc(2026, 10, 7);
    expect(form.settles.value, BusinessDate(2026, 10, 12));
  });

  test('a dividend changes the shares held one way at a time', () {
    final form = ComposeForm(book(), type: EntryType.dividend);
    expect(form.shareChangeKind, ShareChange.none);
    for (final kind in ShareChange.values) {
      form
        ..shares = 50
        ..setShareChange(kind);
      expect(form.shareChangeKind, kind);
    }
    // None leaves no shares written.
    form.setShareChange(ShareChange.none);
    expect(form.shares, 0);
    form.setShareChange(ShareChange.capitalReduction);
    expect((form.reduce, form.splitShares), (true, false));
  });

  test('a merchant or tag tapped again is taken off', () {
    final form = ComposeForm(book(), type: EntryType.expense);
    form.toggleMerchant('便當店');
    expect(form.merchant, '便當店');
    expect(form.merchantChoices().first, '便當店');
    form.toggleMerchant('便當店');
    expect(form.merchant, '');

    form
      ..toggleTag('家用')
      ..toggleTag('旅行');
    expect(form.tags, ['家用', '旅行']);
    expect(form.tagChoices().take(2), ['家用', '旅行']);
    form.toggleTag('家用');
    expect(form.tags, ['旅行']);
  });

  test('what someone owes is told by sum, each by what it was for', () {
    final ledger = Ledger(
      today: day,
      accounts: const [
        Account('bank', '銀行', AccountKind.bank, 100000),
        Account('ann', '阿安', AccountKind.receivable, 0),
      ],
      categories: const [],
      entries: [
        Entry(
          id: 'noted',
          date: DateTime.utc(2026, 10, 1),
          type: EntryType.transfer,
          amount: 300,
          account: 'bank',
          to: 'ann',
          note: '午餐',
        ),
        Entry(
          id: 'bare',
          date: DateTime.utc(2026, 10, 2),
          type: EntryType.transfer,
          amount: 200,
          account: 'bank',
          to: 'ann',
        ),
      ],
      holdings: const [],
      budgets: const [],
      recurring: const [],
      dataSource: _Nowhere(),
    );
    final form = ComposeForm(ledger, type: EntryType.income)..to = '';
    expect(form.owedNow, 0);
    expect(form.owedSums, isEmpty);
    form.to = 'ann';
    expect(form.owedNow, 500);
    // The latest first.
    expect(
      [for (final (e, left) in form.owedSums) (e.id, left)],
      [('bare', 200), ('noted', 300)],
    );
    expect(
      [for (final (e, _) in form.owedSums) form.owedTitle(e)],
      ['代墊', '午餐'],
    );

    // A new person gets an account of their own for what they owe.
    expect(form.addPerson('  '), isNull);
    final bo = form.addPerson(' 小博 ')!;
    expect((bo.name, bo.kind), ('小博', AccountKind.receivable));
    expect(ledger.accounts.contains(bo.id), isTrue);
  });

  group('a refund mirrors its purchase', () {
    Ledger refunding(Entry purchase, {List<Account> accounts = const []}) =>
        Ledger(
          today: day,
          accounts: [
            const Account('bank', '銀行', AccountKind.bank, 100000),
            ...accounts,
          ],
          categories: [
            Category('飲食', 'food', 0xFF5C9A83),
            Category('交通', 'car', 0xFF5B8DB0),
          ],
          entries: [purchase],
          holdings: const [],
          budgets: const [],
          recurring: const [],
        );

    test('1,001 NT\$ of a US\$ purchase refunded in three equal parts sums '
        'to 1,001, and the month nets to nothing', () {
      final l = refunding(
        Entry(
          id: 'x',
          date: DateTime.utc(2026, 10, 1),
          type: EntryType.expense,
          amount: 300,
          account: 'usd',
          category: '飲食',
          home: 1001,
        ),
        accounts: const [
          Account('usd', '美元', AccountKind.bank, 100000, currency: 'USD'),
        ],
      );
      final homes = <int?>[];
      for (var i = 0; i < 3; i++) {
        final form = ComposeForm(
          l,
          type: EntryType.income,
          refunded: l.entries.byId('x'),
        )..setAmount(100);
        final refund = form.build();
        homes.add(refund.home);
        l.entryCommands.add(refund);
      }
      // 1001 x 100/300 = 333.67 -> 334; 667 x 100/200 = 333.5 -> 334;
      // the last takes the rest, 1001 - 668 = 333.
      expect(homes, [334, 334, 333]);
      expect(l.reportService.expense(2026, 10), 0);
    });

    test('a split purchase tagged 旅遊 refunded in full leaves no category '
        'and no tag total behind', () {
      final l = refunding(
        Entry(
          id: 'a',
          date: DateTime.utc(2026, 9, 1),
          type: EntryType.expense,
          amount: 100,
          account: 'bank',
          category: '飲食',
          parts: const [('飲食', 60), ('交通', 40)],
          tags: const ['旅遊'],
        ),
      );
      final refund = ComposeForm(
        l,
        type: EntryType.income,
        refunded: l.entries.byId('a'),
      ).build();
      expect(refund.parts, [('飲食', 60), ('交通', 40)]);
      expect(refund.tags, ['旅遊']);
      l.entryCommands.add(refund);
      final from = DateTime.utc(2026, 9, 1);
      final to = DateTime.utc(2026, 10, 31);
      expect(l.reportService.spendingBetween(from, to), {'飲食': 0, '交通': 0});
      expect(l.reportService.tagsBetween(from, to), [('旅遊', 0)]);
    });

    test('editing a refund shares again from what the others left', () {
      final l = refunding(
        Entry(
          id: 'a',
          date: DateTime.utc(2026, 9, 1),
          type: EntryType.expense,
          amount: 100,
          account: 'bank',
          category: '飲食',
          parts: const [('飲食', 60), ('交通', 40)],
        ),
      );
      final first = (ComposeForm(
        l,
        type: EntryType.income,
        refunded: l.entries.byId('a'),
      )..setAmount(50)).build();
      l.entryCommands.add(first);
      final edited = (ComposeForm(
        l,
        type: EntryType.income,
        editing: l.entries.byId(first.id),
      )..setAmount(100)).build();
      // Changed to the whole: all of each part, the refund itself left
      // out of what was given back before.
      expect(edited.parts, [('飲食', 60), ('交通', 40)]);
    });
  });

  group('a foreign entry is worth at home what its day\'s rate makes '
      'it', () {
    Ledger foreign() => Ledger(
      today: day,
      accounts: const [
        Account('usd', '美元', AccountKind.bank, 100000, currency: 'USD'),
        Account('bank', '銀行', AccountKind.bank, 100000),
      ],
      categories: [Category('飲食', 'food', 0xFF5C9A83)],
      entries: const [],
      holdings: const [],
      budgets: const [],
      recurring: const [],
      rates: const {'USD': 32.0},
      history: MarketHistory(
        buying: DatedFigures({
          'USD': {
            BusinessDate(2026, 9, 1): 30.0,
            BusinessDate(2026, 10, 4): 32.0,
          },
        }),
      ),
      dataSource: _Nowhere(),
    );

    ComposeForm on(DateTime date) =>
        ComposeForm(foreign(), type: EntryType.expense)
          ..account = 'usd'
          ..date = date
          ..setAmount(10000);

    test('a day with a board kept on or before it: that board, named', () {
      final form = on(DateTime.utc(2026, 9, 3));
      // US$100 x 30 = 3,000, at 9/1's board.
      expect(form.homeValue, 3000);
      expect(form.homeRateLine, '9/1 匯率 30');
    });

    test("today: today's board, as before", () {
      final form = on(day);
      expect(form.homeValue, 3200);
      expect(form.homeRateLine, '匯率 32');
    });

    test('before any board kept: an estimate at today\'s rate', () {
      final form = on(DateTime.utc(2026, 8, 3));
      expect(form.homeValue, 3200);
      expect(form.homeRateLine, '以今日匯率 32 估算，請改成當日金額');
    });

    test('a board more than doubtfulMoveKeptDays before the day is '
        'not taken: an estimate at today\'s rate, said why', () {
      // 10/2 is 31 days after 9/1, the nearest board before it: today's
      // 32, US\$100 x 32 = 3,200.
      final form = on(DateTime.utc(2026, 10, 2));
      expect(form.homeValue, 3200);
      expect(form.homeRateLine, '最近的匯率早於當日 30 天以上，不採用；以今日匯率 32 估算，請改成當日金額');
      // 10/1, 30 days after: still 9/1's board.
      expect(on(DateTime.utc(2026, 10, 1)).homeValue, 3000);
    });

    test('a worth typed says no rate', () {
      final form = on(DateTime.utc(2026, 9, 3))..home = 3100;
      expect(form.homeValue, 3100);
      expect(form.homeRateLine, isNull);
    });

    test('a transfer between currencies on a day gone by', () {
      final form = ComposeForm(foreign(), type: EntryType.transfer)
        ..account = 'usd'
        ..to = 'bank'
        ..date = DateTime.utc(2026, 9, 3)
        ..setAmount(10000);
      // US$100 at 9/1's 30: 3,000.
      expect(form.receivedValue, 3000);
    });

    test('paid partly for a US\$ person from a US\$ account, one\'s own '
        'share is worth its share at home', () {
      final ledger = foreign()
        ..accountCommands.addAccount(
          const Account(
            'amy',
            'Amy',
            AccountKind.receivable,
            0,
            currency: 'USD',
          ),
        );
      // 代墊 tapped first, the US\$ account picked after.
      final form = ComposeForm(ledger, type: EntryType.expense)
        ..category = '飲食'
        ..setAmount(10000)
        ..lendTo(['amy'])
        ..account = 'usd';
      final made = form.buildAll();
      final own = made.firstWhere((e) => e.type == EntryType.expense);
      // US$50.00 of US$100.00 at 32: NT$1,600, not the whole NT$3,200.
      expect((own.amount, own.home), (5000, 1600));
    });

    group('a US\$ person paying back', () {
      Ledger owing() {
        final ledger = foreign();
        ledger.accountCommands.addAccount(
          const Account(
            'amy',
            'Amy',
            AccountKind.receivable,
            0,
            currency: 'USD',
          ),
        );
        // Paid US$125.00 for Amy from the US$ account.
        ledger.entryCommands.add(
          Entry(
            id: 'dinner',
            date: day,
            type: EntryType.transfer,
            amount: 12500,
            account: 'usd',
            to: 'amy',
          ),
        );
        return ledger;
      }

      ComposeForm paidInto(Ledger ledger, String account) =>
          ComposeForm(ledger, type: EntryType.income)
            ..lend(back: true)
            ..account = account
            ..to = 'amy'
            ..payAll();

      test('into a NT\$ account: the box takes NT\$ at the day\'s rate, and '
          'the entry runs US\$125.00 from her to NT\$4,000', () {
        final ledger = owing();
        final form = paidInto(ledger, 'bank');
        // US$125.00 x 32 = NT$4,000.
        expect(form.amount, 4000);
        expect(form.paidBack, 12500);
        final e = form.build();
        expect(
          (e.account, e.amount, e.to, e.received),
          ('amy', 12500, 'bank', 4000),
        );
        ledger.entryCommands.add(e);
        expect(ledger.problem.value, isNull);
        expect(ledger.balanceService.balance('amy'), 0);

        // Opened again, it reads the same: NT$4,000 in the box.
        final again = ComposeForm(ledger, type: EntryType.income, editing: e);
        expect((again.amount, again.paidBack), (4000, 12500));
        final same = again.build();
        expect((same.amount, same.received), (12500, 4000));
      });

      test('into a US\$ account: the same US\$125.00, nothing converted', () {
        final form = paidInto(owing(), 'usd');
        expect(form.amount, 12500);
        final e = form.build();
        expect(
          (e.account, e.amount, e.to, e.received),
          ('amy', 12500, 'usd', null),
        );
      });

      test('a sum left owed is left out in her currency', () {
        final form = paidInto(owing(), 'bank')..togglePaying('dinner');
        expect((form.amount, form.paidBack), (0, 0));
        form.togglePaying('dinner');
        expect((form.amount, form.paidBack), (4000, 12500));
      });
    });
  });

  group('a 代墊 group saved unchanged keeps every member as '
      'it was', () {
    final members = [
      Entry(
        id: 'own',
        date: day,
        type: EntryType.expense,
        amount: 500,
        account: 'bank',
        category: '飲食',
        group: 'g',
        merchant: '小館',
        recurring: 'lunch',
        tags: const ['同事'],
      ),
      Entry(
        id: 't',
        date: day,
        type: EntryType.transfer,
        amount: 500,
        account: 'bank',
        to: 'ann',
        category: transferCategory,
        group: 'g',
      ),
    ];
    Ledger grouped() => Ledger(
      today: day,
      accounts: const [
        Account('bank', '銀行', AccountKind.bank, 100000),
        Account('ann', '阿安', AccountKind.receivable, 0),
      ],
      categories: [Category('飲食', 'food', 0xFF5C9A83)],
      entries: members,
      holdings: const [],
      budgets: const [],
      recurring: const [],
      receipts: const {'own': 'r.jpg'},
      dataSource: _Nowhere(),
    );

    for (final opened in ['t', 'own']) {
      test('opened from $opened', () {
        final ledger = grouped();
        final form = ComposeForm(
          ledger,
          type: EntryType.transfer,
          editing: ledger.entries.byId(opened),
        );
        final made = form.buildAll();
        // Saved as the composer saves it.
        ledger.entryCommands.save(
          made,
          replacing: form.openedIds,
          receipt: form.receipt,
          receiptOn: made.first.id,
        );
        for (final m in members) {
          expect(
            entryToJson(ledger.entries.byId(m.id)!),
            entryToJson(m),
            reason: m.id,
          );
        }
        expect(ledger.receipts.of('own'), 'r.jpg');
      });
    }
  });

  test('P2: NT\$ into US\$ is suggested at the selling rate, '
      'and the rate is said', () {
    final l = Ledger(
      today: DateTime.utc(2026, 11, 25),
      accounts: const [
        Account('bank', '銀行', AccountKind.bank, 100000),
        Account('usd', '美元', AccountKind.bank, 0, currency: 'USD'),
      ],
      categories: const [],
      entries: const [],
      holdings: const [],
      budgets: const [],
      recurring: const [],
      rates: const {'USD': 32.0},
      sellRates: const {'USD': 32.5},
    );
    final out = ComposeForm(l, type: EntryType.transfer)
      ..account = 'bank'
      ..to = 'usd';
    out.setAmount(32500);
    // 32,500 / 32.5 = US$1,000.00, 100,000 cents.
    expect(out.receivedValue, 100000);
    expect(out.receivedRateLine, '匯率 32.5');
    final back = ComposeForm(l, type: EntryType.transfer)
      ..account = 'usd'
      ..to = 'bank';
    back.setAmount(100000);
    // US$1,000 at the buying 32.0: NT$32,000.
    expect(back.receivedValue, 32000);
    expect(back.receivedRateLine, '匯率 32');
    // Typed, nothing is said of a rate.
    out.received = 99000;
    expect(out.receivedRateLine, isNull);
  });

  test('a day of a month kept as one figure names the month\'s '
      'end, not its first day', () {
    final l = Ledger(
      today: DateTime.utc(2026, 11, 25),
      accounts: const [
        Account('usd', '美元', AccountKind.bank, 0, currency: 'USD'),
      ],
      categories: [Category('飲食', 'food', 0xFF5C9A83)],
      entries: const [],
      holdings: const [],
      budgets: const [],
      recurring: const [],
      rates: const {'USD': 32.0},
      history: MarketHistory(
        buying: DatedFigures({
          'USD': {
            BusinessDate(2025, 6, 1): 30.0,
            BusinessDate(2025, 7, 1): 31.0,
          },
        }),
        foldedMonths: {BusinessDate(2025, 6, 1)},
      ),
      dataSource: _Nowhere(),
    );
    ComposeForm on(DateTime date) => ComposeForm(l, type: EntryType.expense)
      ..account = 'usd'
      ..date = date
      ..setAmount(10000);
    expect(on(DateTime.utc(2025, 6, 4)).homeRateLine, '2025/6 月底匯率 30');
    // July 1 is a day's own board, not folded: its day is named.
    expect(on(DateTime.utc(2025, 7, 4)).homeRateLine, contains('2025/7/1'));
  });

  // A card purchase of 100 split 飲食 60 / 交通 40 and its
  // refund of 80 split 48 / 32, opened in the composer.
  group('a purchase with refunds, changed in the form', () {
    Ledger refunded() => Ledger(
      today: day,
      accounts: const [
        Account('bank2', '銀行二', AccountKind.bank, 100000),
        Account('card', '卡', AccountKind.card, 0, closingDay: 5, dueDay: 20),
      ],
      categories: [
        Category('飲食', 'food', 0xFF5C9A83),
        Category('交通', 'home', 0xFF5B8DB0),
      ],
      entries: [
        Entry(
          id: 'p',
          date: day,
          type: EntryType.expense,
          amount: 100,
          account: 'card',
          category: '飲食',
          parts: const [('飲食', 60), ('交通', 40)],
        ),
        Entry(
          id: 'r',
          date: day,
          type: EntryType.income,
          amount: 80,
          account: 'card',
          category: '飲食',
          parts: const [('飲食', 48), ('交通', 32)],
          refundOf: 'p',
        ),
      ],
      holdings: const [],
      budgets: const [],
      recurring: const [],
      dataSource: _Nowhere(),
    );

    ComposeForm opened(Ledger l) =>
        ComposeForm(l, type: EntryType.expense, editing: l.entries.byId('p'));

    Map<String, int> october(Ledger l) => l.reportService.spendingBetween(
      DateTime.utc(2026, 10, 1),
      DateTime.utc(2026, 10, 31),
    );

    void save(ComposeForm f) =>
        f.ledger.entryCommands.save(f.buildAll(), replacing: f.openedIds);

    test('an amount below the refund is said before saving', () {
      final f = opened(refunded())
        ..parts = null
        ..setAmount(50);
      expect(f.problem, '這筆已有退款，金額不能少於已退的金額');
    });

    test('a split part below its refund is said before saving', () {
      final f = opened(refunded())..parts = [('飲食', 20), ('交通', 80)];
      expect(f.problem, '這筆已有退款，「飲食」的金額不能少於已退的金額');
    });

    test('the category changed: the refund follows, nothing below zero', () {
      final l = refunded();
      final f = opened(l)
        ..parts = null
        ..category = '交通';
      expect(f.problem, isNull);
      save(f);
      final r = l.entries.byId('r')!;
      expect((r.category, r.parts), ('交通', const <(String, int)>[]));
      // 100 − 80 under 交通.
      expect(october(l), {'交通': 20});
    });

    test('the account changed: the refund goes back there too', () {
      final l = refunded();
      final f = opened(l)..account = 'bank2';
      expect(f.problem, isNull);
      save(f);
      expect(l.entries.byId('r')!.account, 'bank2');
      expect(l.balanceService.balance('card'), 0);
    });
  });

  test('a split ends, under its first part, on a foreign account', () {
    final l = Ledger(
      today: day,
      accounts: const [
        Account('bank', '銀行', AccountKind.bank, 100000),
        Account('usd', '美元', AccountKind.bank, 100000, currency: 'USD'),
      ],
      categories: [
        Category('飲食', 'food', 0xFF5C9A83),
        Category('交通', 'home', 0xFF5B8DB0),
      ],
      entries: const [],
      holdings: const [],
      budgets: const [],
      recurring: const [],
      dataSource: _Nowhere(),
    );
    final form = ComposeForm(l, type: EntryType.expense)
      ..setAmount(1000)
      ..category = '交通'
      ..parts = [('飲食', 600), ('交通', 400)];
    form.account = 'bank';
    expect(form.parts, [('飲食', 600), ('交通', 400)]);
    form.account = 'usd';
    expect(form.parts, isNull);
    final built = form.build();
    expect((built.category, built.parts), ('飲食', const <(String, int)>[]));
  });
}
