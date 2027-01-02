import 'package:core/foundation_values.dart' show BusinessDate;
import 'package:domain/credit_cards.dart' show CardScheduleChange;
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/codec/category_refs.dart';
import 'package:expense_tracker/src/core/ledger/persistence/codec/record_json.dart';
import 'package:expense_tracker/src/core/ledger/persistence/codec/recurring_json.dart';
import 'package:expense_tracker/src/core/ledger/persistence/codec/same_values.dart';
import 'package:expense_tracker/src/core/ledger/persistence/record_version.dart';
import 'package:flutter_test/flutter_test.dart';

/// Every record the data source keeps reads back as it was written.
void main() {
  test('a budget kept without its warning share reads the stored '
      'default, today the same as a new budget\'s', () {
    expect(storedBudgetWarning, 80);
    expect(storedBudgetWarning, Budget.defaultWarning);
    final kept = budgetToJson(Budget('餐飲', 5000));
    expect(kept.containsKey('warning'), isFalse);
    expect(budgetFromJson({...kept}).warning, storedBudgetWarning);
    expect(budgetToJson(Budget('餐飲', 5000, warning: 90))['warning'], 90);
  });

  test('a deleted booking keeps the day it let go, and none when not', () {
    final entry = Entry(
      id: 'e',
      date: DateTime.utc(2026, 3, 1),
      type: EntryType.expense,
      amount: 100,
      account: 'bank',
    );
    final on = DateTime.utc(2026, 4, 2);
    final with_ = trashedFromJson(
      trashedToJson(Trashed(entry, on, letGo: DateTime.utc(2026, 3, 1))),
    );
    expect(with_.letGo, DateTime.utc(2026, 3, 1));
    final without = trashedToJson(Trashed(entry, on));
    expect(without.containsKey('letGo'), isFalse);
    expect(trashedFromJson(without).letGo, isNull);
  });

  group('entries read as the book opens', () {
    Map<String, Object?> row(String id) => {
      'id': id,
      'date': '2026-09-04',
      'type': 'expense',
      'amount': 5,
      // Made afresh for each row, as decoding each row's JSON makes them.
      'account': String.fromCharCodes('cash'.codeUnits),
      'merchant': String.fromCharCodes('全聯'.codeUnits),
      'tags': [String.fromCharCodes('家用'.codeUnits)],
      'note': String.fromCharCodes('午餐'.codeUnits),
    };

    test('share what they repeat through one SameValues', () {
      final same = SameValues();
      final a = entryFromJson(row('a'), null, same);
      final b = entryFromJson(row('b'), null, same);
      expect(identical(a.account, b.account), isTrue);
      expect(identical(a.merchant, b.merchant), isTrue);
      expect(identical(a.tags.single, b.tags.single), isTrue);
      expect(identical(a.note, b.note), isTrue);
      expect(b.note, '午餐');
      expect(identical(a.date, b.date), isTrue);
      expect(b.date, DateTime.utc(2026, 9, 4));
    });

    test('read alone, keep their own', () {
      final a = entryFromJson(row('a'));
      final b = entryFromJson(row('b'));
      expect(identical(a.account, b.account), isFalse);
      expect(a.account, b.account);
    });

    test('a tag kept twice reads once', () {
      final e = entryFromJson({
        ...row('a'),
        'tags': ['旅行', '家用', '旅行'],
      });
      expect(e.tags, ['旅行', '家用']);
    });

    test('with no tags or parts, have none', () {
      final e = entryFromJson({...row('a')}..remove('tags'));
      expect(e.tags, isEmpty);
      expect(e.parts, isEmpty);
    });
  });

  test('an account keeps its card terms and its looks', () {
    final card = Account(
      'card',
      '玉山卡',
      AccountKind.card,
      -1200,
      icon: 'star',
      closingDay: 5,
      dueDay: 20,
      limit: 80000,
      inNetWorth: false,
      closes: {DateTime.utc(2026, 10, 5): DateTime.utc(2026, 10, 7)},
      history: [
        CardScheduleChange(
          until: BusinessDate(2026, 11, 5),
          closingDay: 25,
          dueDay: 10,
        ),
      ],
    );
    final back = accountFromJson(accountToJson(card));
    expect(accountToJson(back), accountToJson(card));
    expect(back.closes, card.closes);
    expect(back.history.single.until, BusinessDate(2026, 11, 5));
    const dollars = Account(
      'usd',
      '美元',
      AccountKind.bank,
      1000,
      currency: 'USD',
      archived: true,
    );
    final usd = accountFromJson(accountToJson(dollars));
    expect((usd.currency, usd.archived, usd.inNetWorth), ('USD', true, true));
    const loan = Account(
      'loan',
      '房貸',
      AccountKind.loan,
      -1280000,
      principal: 2000000,
      place: 3,
      color: 0xFF5B8DB0,
    );
    const terms = LoanTerms(
      rate: 215,
      months: 240,
      repay: LoanRepay.principal,
      payFrom: 'bank',
    );
    final kept = accountFromJson(accountToJson(loan, terms));
    final keptTerms = loanTermsFromJson(accountToJson(loan, terms));
    expect((kept.principal, kept.place), (2000000, 3));
    expect(
      (
        kept.color,
        keptTerms?.rate,
        keptTerms?.months,
        keptTerms?.repay,
        keptTerms?.payFrom,
      ),
      (0xFF5B8DB0, 215, 240, LoanRepay.principal, 'bank'),
    );
    expect(accountToJson(usd).containsKey('place'), isFalse);
    expect(accountToJson(usd).containsKey('repay'), isFalse);
  });

  group('a day-trade sale', () {
    Map<String, Object?> row(String type) => {
      'id': 's',
      'date': '2026-10-04',
      'type': type,
      'amount': 100000,
      'account': 'bank',
      'holding': '2330',
      'shares': 1000,
      'dayTrade': true,
    };
    test('is read back as one', () {
      final sale = entryFromJson(row('sell'));
      expect(sale.dayTrade, isTrue);
      expect(entryToJson(sale)['dayTrade'], true);
    });
    test('an older book, without the field, has none', () {
      final old = entryFromJson(row('sell')..remove('dayTrade'));
      expect(old.dayTrade, isFalse);
      expect(entryToJson(old).containsKey('dayTrade'), isFalse);
    });
    test('the field left on what is no longer a sale is not one', () {
      expect(entryFromJson(row('buy')).dayTrade, isFalse);
    });
  });

  group('a price a share', () {
    Map<String, Object?> row(String type, {Object? price = 96.35}) => {
      'id': 's',
      'date': '2026-10-08',
      'type': type,
      'amount': 289,
      'account': 'bank',
      'holding': '2330',
      'shares': 3,
      'price': price,
    };
    test('is read back as written', () {
      for (final type in ['buy', 'sell']) {
        final trade = entryFromJson(row(type));
        expect(trade.price, 96.35);
        expect(entryToJson(trade)['price'], 96.35);
      }
      expect(entryFromJson(row('buy', price: 96)).sharePrice, 289 / 3);
    });
    test('an older book, without the field, has none', () {
      final old = entryFromJson(row('buy')..remove('price'));
      expect(old.price, isNull);
      expect(entryToJson(old).containsKey('price'), isFalse);
    });
    test('the field left behind by an older version is not one', () {
      // Made a spending there, or the shares changed.
      expect(entryFromJson(row('expense')).price, isNull);
      expect(entryFromJson(row('buy')..['shares'] = 4).price, isNull);
    });
    test('a field that is no number leaves the trade to be read', () {
      for (final odd in ['96.35', true, const <int>[]]) {
        final trade = entryFromJson(row('buy', price: odd));
        expect((trade.price, trade.amount), (null, 289), reason: '$odd');
      }
    });
  });

  test('a card keeps the last four of its number, and what is not four '
      'digits is read as none', () {
    const card = Account('c', '卡', AccountKind.card, 0, lastFour: '0012');
    final json = accountToJson(card);
    expect(json['lastFour'], '0012');
    expect(accountFromJson(json).lastFour, '0012');
    for (final kept in [null, '12', '12345', 'abcd', 1234]) {
      expect(
        accountFromJson({...json, 'lastFour': kept}).lastFour,
        isNull,
        reason: '$kept',
      );
    }
    expect(
      accountToJson(card.copyWith(cleared: {AccountOptional.lastFour})),
      isNot(contains('lastFour')),
    );
    // The first stays where an older version reads it.
    final both = accountToJson(card.withFours(['0012', '5678']));
    expect(
      [both['lastFour'], both['moreFours']],
      [
        '0012',
        ['5678'],
      ],
    );
    expect(accountFromJson(both).fours, ['0012', '5678']);
    expect(accountToJson(card), isNot(contains('moreFours')));
    // What was not billed of the opening, with its day.
    expect(accountToJson(card), isNot(contains('unbilledOpening')));
    final part = (owed: 900, on: DateTime.utc(2027, 1, 1));
    final opened = accountToJson(card.copyWith(unbilledOpening: part));
    expect(opened['unbilledOpening'], {'owed': 900, 'on': '2027-01-01'});
    expect(accountFromJson(opened).unbilledOpening, part);
    expect(
      accountFromJson({
        ...both,
        'moreFours': ['12', 1234, '5678'],
      }).fours,
      ['0012', '5678'],
    );
  });

  group('an account keeps its own broker discount', () {
    test('read back as written', () {
      const broker = Account(
        'b',
        '券商交割',
        AccountKind.bank,
        0,
        brokerDiscount: 2800,
      );
      expect(accountToJson(broker)['brokerDiscount'], 2800);
      expect(accountFromJson(accountToJson(broker)).brokerDiscount, 2800);
    });
    test('an account of an older book, without it, takes the default', () {
      final old = accountFromJson({
        'id': 'b',
        'name': '銀行',
        'kind': 'bank',
        'opening': 0,
      });
      expect(old.brokerDiscount, isNull);
      expect(accountToJson(old).containsKey('brokerDiscount'), isFalse);
    });
    test('one outside the range is no discount, and takes the default', () {
      Account read(int points) => accountFromJson({
        'id': 'b',
        'name': '銀行',
        'kind': 'bank',
        'opening': 0,
        'brokerDiscount': points,
      });
      expect(read(0).brokerDiscount, isNull);
      expect(read(10001).brokerDiscount, isNull);
      expect(read(10000).brokerDiscount, 10000);
    });
  });

  test('a budget\'s earlier limits read back whole; a row kept '
      'before them has its one limit in every month', () {
    final budget = Budget(
      '飲食',
      15000,
      since: DateTime.utc(2026, 3),
      earlier: [
        BudgetStep(DateTime.utc(2026, 6), 8000),
        BudgetStep(DateTime.utc(2026, 12), 10000),
      ],
    );
    final json = budgetToJson(budget);
    expect(json['earlier'], [
      {'until': '2026-06-01', 'limit': 8000},
      {'until': '2026-12-01', 'limit': 10000},
    ]);
    final back = budgetFromJson(json);
    expect(back.earlier, budget.earlier);
    expect(budgetToJson(back), json);
    // March to May 8,000, June to November 10,000, December on 15,000.
    expect(
      [
        for (final m in [3, 5, 6, 11, 12]) back.limitIn(2026, m),
      ],
      [8000, 8000, 10000, 10000, 15000],
    );
    expect(back.limitIn(2027, 1), 15000);

    final old = budgetFromJson({'category': '飲食', 'limit': 15000});
    expect(old.earlier, isEmpty);
    expect(old.limitIn(2020, 1), 15000);
    expect(budgetToJson(old).containsKey('earlier'), isFalse);
    expect(
      () => budgetFromJson({
        'category': '飲食',
        'limit': 15000,
        'earlier': [
          {'until': 3, 'limit': 1},
        ],
      }),
      throwsFormatException,
    );
  });

  test('categories, budgets and recurring items read back whole', () {
    final pet = Category(
      '寵物',
      'pet',
      0xFF123456,
      parent: '居家生活',
      archived: true,
      place: 3,
      outsideBudget: true,
    );
    final category = categoryFromJson(categoryToJson(pet));
    expect(category.outsideBudget, isTrue);
    expect(
      categoryToJson(pet.copyWith(outsideBudget: false)).keys,
      isNot(contains('outsideBudget')),
    );
    expect(category.color, pet.color);
    expect((category.parent, category.archived), ('居家生活', true));
    expect(category.place, 3);

    final budget = Budget(
      '#旅遊',
      5000,
      warning: 90,
      carry: true,
      carryTurns: [DateTime.utc(2026, 11)],
      since: DateTime.utc(2026, 10),
    );
    expect(budgetToJson(budgetFromJson(budgetToJson(budget))), {
      'category': '#旅遊',
      'limit': 5000,
      'warning': 90,
      'carry': true,
      'carryTurns': ['2026-11-01'],
      'since': '2026-10-01',
    });
    const whole = Budget(allSpending, 5000, investing: true);
    expect(budgetToJson(whole)['investing'], isTrue);
    expect(budgetFromJson(budgetToJson(whole)).investing, isTrue);

    final rent = Recurring(
      id: 'rent',
      name: '房租',
      amount: 12000,
      day: 5,
      account: 'bank',
      category: '居家生活',
      active: false,
      unit: RepeatUnit.week,
      every: 2,
      start: DateTime.utc(2026, 1, 2),
      end: DateTime.utc(2027, 1, 1),
      merchant: '房東',
    );
    final again = recurringFromJson(recurringToJson(rent));
    expect(recurringToJson(again), recurringToJson(rent));
    expect(again.datesIn(2026, 3), rent.datesIn(2026, 3));
  });

  group('a category standing for 其他支出', () {
    final renamed = Category(
      '雜項',
      'other',
      1,
      id: 'o',
      standsFor: const ['其他支出'],
    );
    final refs = CategoryRefs([renamed, Category('飲食', 'food', 1, id: 'a')]);
    Map<String, Object?> spending([Map<String, Object?> more = const {}]) => {
      'id': 'e',
      'date': '2026-09-04',
      'type': 'expense',
      'amount': 75,
      'account': 'cash',
      'category': '其他支出',
      ...more,
    };

    test('keeps the name it stands for, a field only it has', () {
      expect(categoryToJson(renamed)['standsFor'], ['其他支出']);
      expect(categoryFromJson(categoryToJson(renamed)).standsFor, ['其他支出']);
      final plain = categoryToJson(Category('飲食', 'food', 1));
      expect(plain.containsKey('standsFor'), isFalse);
      for (final odd in [
        '其他支出',
        [3],
      ]) {
        expect(
          () =>
              categoryFromJson({...categoryToJson(renamed), 'standsFor': odd}),
          throwsFormatException,
        );
      }
    });

    test('shows what was booked under that name, and is its id from the next '
        'change on', () {
      final entry = entryFromJson(spending(), refs);
      expect(entry.category, '雜項');
      expect(entryToJson(entry, refs)['categoryId'], 'o');
      final split = entryFromJson(
        spending({
          'category': '飲食',
          'parts': [
            {'name': '其他支出', 'amount': 25},
            {'categoryId': 'a', 'amount': 50},
          ],
        }),
        refs,
      );
      expect(split.parts, [('雜項', 25), ('飲食', 50)]);
      final deleted = trashedFromJson({
        'on': '2026-09-05',
        'entry': spending(),
      }, refs);
      expect(deleted.entry.category, '雜項');
      final item = recurringFromJson({
        'id': 'r',
        'name': '月費',
        'amount': 9,
        'day': 1,
        'account': 'cash',
        'category': '其他支出',
      }, refs);
      expect(item.category, '雜項');
      expect(recurringToJson(item, refs)['categoryId'], 'o');
    });

    test('has the fees with no category of their own, which are kept with '
        'none', () {
      final transfer = entryFromJson({
        ...spending(),
        'type': 'transfer',
        'to': 'bank',
        'category': '轉帳',
        'fee': 15,
      }, refs);
      expect(transfer.spendingParts, [('雜項', 15)]);
      final kept = entryToJson(transfer, refs);
      expect(kept.containsKey('feeAs'), isFalse);
      expect(kept.containsKey('feeAsId'), isFalse);
      expect(kept['category'], '轉帳');
    });

    test('has an adjustment of before its mark, still one', () {
      final entry = entryFromJson(spending({'note': '對帳調整'}), refs);
      expect((entry.category, entry.isReconciliation), ('雜項', true));
      expect(entryToJson(entry, refs)['mark'], 'reconciliation');
    });

    test('is not what the person set a budget or a subcategory under', () {
      final budget = budgetFromJson({'category': '其他支出', 'limit': 9}, refs);
      expect(budget.category, '其他支出');
      expect(budgetToJson(budget, refs)['category'], '其他支出');
      final child = categoryFromJson({
        'id': 'c',
        'name': '早餐',
        'icon': 'food',
        'color': 1,
        'parent': '其他支出',
      }, refs);
      expect(child.parent, '其他支出');
      expect(categoryToJson(child, refs)['parent'], '其他支出');
    });
  });

  test('an adjustment told by its shape is marked, any other record is as it '
      'was', () {
    final adjustment = {
      'id': 'e',
      'date': '2026-09-04',
      'type': 'expense',
      'amount': 75,
      'account': 'cash',
      'category': '其他支出',
      'note': '對帳調整',
      'mood': 'x',
    };
    final marked = {...adjustment, 'mark': 'reconciliation'};
    expect(adjustmentMarked('entry', adjustment), marked);
    expect(
      adjustmentMarked('trash', {'on': '2026-09-05', 'entry': adjustment}),
      {'on': '2026-09-05', 'entry': marked},
    );
    for (final entry in [
      {...adjustment, 'note': '午餐'},
      {...adjustment, 'mark': 'reward'},
    ]) {
      expect(adjustmentMarked('entry', entry), same(entry));
    }
    final item = {'id': 'r', 'category': '其他支出'};
    expect(adjustmentMarked('recurring', item), same(item));
  });

  test('a transfer kept with no category reads under 轉帳', () {
    final kept = <String, Object?>{
      'id': 't',
      'date': '2026-10-01',
      'type': 'transfer',
      'amount': 100,
      'account': 'bank',
      'to': 'cash',
    };
    expect(entryFromJson(upgradeRecord('entry', kept)).category, '轉帳');
    final trashed = upgradeRecord('trash', {'on': '2026-10-02', 'entry': kept});
    expect(trashedFromJson(trashed).entry.category, '轉帳');
    // Spending with no category, and a row already with one, as they are.
    final spend = {...kept, 'type': 'expense'};
    expect(identical(upgradeRecord('entry', spend), spend), isTrue);
  });

  test('a record of the wrong shape is a format error', () {
    expect(
      () => entryFromJson({'id': 'x', 'date': 'soon'}),
      throwsFormatException,
    );
    expect(
      () => accountFromJson({'id': 'x', 'name': 'y', 'kind': 'castle'}),
      throwsFormatException,
    );
    expect(
      () => categoryFromJson({'name': 'x', 'icon': 'y', 'color': 'red'}),
      throwsFormatException,
    );
  });

  test('a part of a split with no category is refused, not left blank', () {
    Map<String, Object?> entry(Object parts) => {
      'id': 'x',
      'date': '2026-10-01',
      'type': 'expense',
      'amount': 100,
      'account': 'a',
      'parts': parts,
    };
    expect(
      () => entryFromJson(
        entry([
          {'amount': 100},
        ]),
      ),
      throwsFormatException,
    );
    expect(
      () => entryFromJson(
        entry([
          {'name': '飲食'},
        ]),
      ),
      throwsFormatException,
    );
    // Either the name or the category's id will do.
    expect(
      entryFromJson(
        entry([
          {'name': '飲食', 'amount': 100},
        ]),
      ).parts,
      [('飲食', 100)],
    );
    expect(
      entryFromJson(
        entry([
          {'categoryId': 'c1', 'amount': 100},
        ]),
      ).parts,
      [('c1', 100)],
    );
  });

  group('an entry\'s mark', () {
    Map<String, Object?> row(Object? mark) => {
      'id': 'r',
      'date': '2026-10-04',
      'type': 'income',
      'amount': 40,
      'account': 'card',
      'mark': ?mark,
    };
    test('is read back as written', () {
      final reward = entryFromJson(row('reward'));
      expect(reward.mark, EntryMark.reward);
      expect(entryToJson(reward)['mark'], 'reward');
    });
    test('none is kept as no field; one this version does not know reads '
        'as none', () {
      expect(
        entryToJson(entryFromJson(row(null))).containsKey('mark'),
        isFalse,
      );
      expect(entryFromJson(row('later')).mark, isNull);
    });
  });

  test('a payback keeps the sums it was ticked against; one kept before '
      'it had none', () {
    final back = Entry(
      id: 'b',
      date: DateTime.utc(2026, 10, 3),
      type: EntryType.transfer,
      amount: 200,
      account: 'ann',
      to: 'bank',
      category: transferCategory,
      settles: const ['taxi'],
    );
    final json = entryToJson(back);
    expect(json['settles'], ['taxi']);
    expect(entryFromJson(json).settles, ['taxi']);
    final older = {...json}..remove('settles');
    expect(entryFromJson(older).settles, isEmpty);
    expect(entryToJson(entryFromJson(older)).containsKey('settles'), isFalse);
    expect(
      () => entryFromJson({
        ...json,
        'settles': [1],
      }),
      throwsA(isA<FormatException>()),
    );
  });

  test('a loan keeps the day of its first payment, and one kept before had '
      'none', () {
    final loan = Account('car', '車貸', AccountKind.loan, -120000);
    final json = accountToJson(
      loan,
      LoanTerms(rate: 0, months: 12, start: DateTime.utc(2026, 2, 15)),
    );
    expect(json['loanStart'], '2026-02-15');
    expect(loanTermsFromJson(json)?.start, DateTime.utc(2026, 2, 15));
    final older = {...json}..remove('loanStart');
    expect(loanTermsFromJson(older)?.start, isNull);
    expect(loanTermsFromJson(older)?.months, 12);
  });

  test('a loan keeps the day its terms last changed, and one kept before '
      'had none', () {
    final loan = Account('car', '車貸', AccountKind.loan, -120000);
    final json = accountToJson(
      loan,
      LoanTerms(rate: 200, changedOn: DateTime.utc(2026, 6, 1)),
    );
    expect(json['loanChangedOn'], '2026-06-01');
    expect(loanTermsFromJson(json)?.changedOn, DateTime.utc(2026, 6, 1));
    final older = {...json}..remove('loanChangedOn');
    expect(loanTermsFromJson(older)?.changedOn, isNull);
    expect(loanTermsFromJson(older)?.rate, 200);
    // Only the day kept is still a loan's terms.
    expect(
      loanTermsFromJson(
        {...json}
          ..remove('rate')
          ..remove('loanTermsSeal'),
      )?.changedOn,
      DateTime.utc(2026, 6, 1),
    );
  });
}
