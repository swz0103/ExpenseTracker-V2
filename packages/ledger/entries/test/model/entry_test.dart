import 'package:ledger_entries/model.dart';
import 'package:test/test.dart';

final _day = DateTime.utc(2026, 10, 4);

Entry _entry(
  EntryType type, {
  int amount = 1000,
  int fee = 0,
  int tax = 0,
  int shares = 0,
  int? home,
  String? refundOf,
  List<(String, int)> parts = const [],
}) => Entry(
  id: 'e',
  date: _day,
  type: type,
  amount: amount,
  account: 'bank',
  category: '餐飲',
  fee: fee,
  tax: tax,
  shares: shares,
  home: home,
  refundOf: refundOf,
  parts: parts,
);

void main() {
  test('a visit is spending at a shop named: no refund, transfer or spending '
      'with no shop', () {
    Entry at(String shop, EntryType type, {String? refundOf}) => Entry(
      id: 'e',
      date: _day,
      type: type,
      amount: 100,
      account: 'bank',
      category: '餐飲',
      merchant: shop,
      refundOf: refundOf,
    );
    expect(at('測試早餐', EntryType.expense).isVisit, isTrue);
    expect(at('', EntryType.expense).isVisit, isFalse);
    expect(at('測試早餐', EntryType.income, refundOf: 'x').isVisit, isFalse);
    expect(at('測試早餐', EntryType.transfer).isVisit, isFalse);
  });

  group('spending', () {
    test('an expense counts its worth in NT\$', () {
      expect(_entry(EntryType.expense).spending, 1000);
      expect(_entry(EntryType.expense, home: 32).spending, 32);
    });
    test('a transfer counts only its fee, under 其他支出', () {
      final t = _entry(EntryType.transfer, fee: 15);
      expect(t.spending, 15);
      expect(t.spendingParts, [(feeCategory, 15)]);
    });
    test('a refund takes spending back', () {
      expect(_entry(EntryType.income, refundOf: 'x').spending, -1000);
      expect(_entry(EntryType.income, refundOf: 'x').earning, 0);
    });
    test('a split counts by its parts', () {
      final split = _entry(EntryType.expense, parts: [('食', 600), ('衣', 400)]);
      expect(split.spendingParts, [('食', 600), ('衣', 400)]);
      expect(split.amountParts, [('食', 600), ('衣', 400)]);
    });
    test('by category in its own currency: a foreign split goes whole', () {
      final split = _entry(
        EntryType.expense,
        home: 320,
        parts: [('食', 600), ('衣', 400)],
      );
      // The 1,000 cents go whole under the category, worth NT$320.
      expect(split.amountParts, [(split.category, 1000)]);
      expect(split.spendingParts, [(split.category, 320)]);
      expect(_entry(EntryType.expense).amountParts, [
        (_entry(EntryType.expense).category, 1000),
      ]);
    });
  });

  group('earning', () {
    test('a dividend earns what is left after the premium', () {
      // 1,000 − 21 = 979.
      expect(_entry(EntryType.dividend, tax: 21).earning, 979);
    });
    test('a reduction takes shares back and earns nothing', () {
      final r = _entry(EntryType.dividend, shares: -10);
      expect(r.isReduction, isTrue);
      expect(r.dividendNet, 0);
    });
  });

  group('changing', () {
    test('renaming a part merges it into one of the same name', () {
      // 600 + 400 = 1,000 under 食.
      final split = _entry(EntryType.expense, parts: [('食', 600), ('衣', 400)]);
      final merged = split.withCategory('食', from: '衣');
      expect(merged.parts, isEmpty);
      expect(merged.category, '食');
    });
    test('a split under another category keeps its other parts', () {
      final split = _entry(EntryType.expense, parts: [('餐飲', 600), ('衣', 400)]);
      final moved = split.withCategory('食');
      expect(moved.category, '食');
      expect(moved.parts, [('食', 600), ('衣', 400)]);
    });
    test('a group, an id and an amount of its own', () {
      final e = _entry(EntryType.expense).inGroup('g', id: 'f', amount: 1);
      expect((e.group, e.id, e.amount), ('g', 'f', 1));
      expect(e.withAccount('cash').account, 'cash');
      expect(e.withLabels(merchant: '全聯').merchant, '全聯');
      expect(e.withId('z').id, 'z');
      expect(e.title, '餐飲');
    });
    test('links and a mark replaced, the rest kept', () {
      final e = _entry(EntryType.sell).inGroup('old');
      final linked = e.withLinks(
        group: 'g',
        recurring: 'r',
        mark: EntryMark.invoice,
        dayTrade: true,
      );
      expect(
        (linked.group, linked.recurring, linked.mark, linked.dayTrade),
        ('g', 'r', EntryMark.invoice, true),
      );
      expect((linked.id, linked.type, linked.amount), (e.id, e.type, e.amount));
      final bare = linked.withLinks();
      expect(
        (bare.group, bare.recurring, bare.mark, bare.dayTrade),
        (null, null, null, false),
      );
      // What it settles stays, unless said anew.
      final back = e.withLinks(settles: const ['l1']);
      expect(back.withLinks().settles, ['l1']);
      expect(back.withLinks(settles: const []).settles, isEmpty);
    });
  });

  test('a mark is kept through a copy', () {
    final e = Entry(
      id: 'r',
      date: _day,
      type: EntryType.income,
      amount: 40,
      account: 'card',
      mark: EntryMark.reward,
    );
    expect(e.withId('s').mark, EntryMark.reward);
    expect(e.withLabels(tags: const ['獎勵']).mark, EntryMark.reward);
    expect(e.inGroup('g').mark, EntryMark.reward);
  });

  test('what arrived is what was received, else the amount ', () {
    Entry transfer({int? received}) => Entry(
      id: 't',
      date: DateTime.utc(2026, 10, 4),
      type: EntryType.transfer,
      amount: 3200,
      account: 'bank',
      to: 'usd',
      received: received,
    );
    expect(transfer(received: 100).arrived, 100);
    expect(transfer().arrived, 3200);
  });

  test('a capital reduction settles its whole amount, a dividend less the '
      'premium', () {
    Entry dividend(int shares) => Entry(
      id: 'd',
      date: DateTime.utc(2026, 10, 4),
      type: EntryType.dividend,
      amount: 5000,
      tax: 100,
      account: 'bank',
      holding: '2330',
      shares: shares,
    );
    // 5,000 back on a reduction; 5,000 - 100 on a dividend.
    expect(dividend(-1000).settlement, 5000);
    expect(dividend(0).settlement, 4900);
  });

  test('what an entry put into shares is a purchase with its fee', () {
    Entry of(EntryType type) => Entry(
      id: 'e',
      date: DateTime.utc(2026, 10, 4),
      type: type,
      amount: 9000,
      fee: 12,
      account: 'bank',
      to: type == EntryType.transfer ? 'cash' : null,
      holding: type.index >= EntryType.buy.index ? '2330' : null,
      shares: 10,
    );
    for (final type in EntryType.values) {
      expect(of(type).invested, type == EntryType.buy ? 9012 : 0);
    }
  });

  test('a part of a foreign spending is worth that part of its worth at '
      'home', () {
    final whole = Entry(
      id: 'e',
      date: DateTime.utc(2026, 10, 4),
      type: EntryType.expense,
      // US$100.00, NT$3,200 at home.
      amount: 10000,
      account: 'usd',
      category: '飲食',
      home: 3200,
    );
    // US$50.00 of US$100.00: half of 3,200.
    expect(whole.inGroup('g', amount: 5000).home, 1600);
    // US$33.33 of US$100.00: 3,200 x 3,333 / 10,000 = 1,066.56, to 1,067.
    expect(whole.inGroup('g', amount: 3333).home, 1067);
    expect(whole.inGroup('g').home, 3200, reason: 'the whole kept');
    expect(whole.inGroup('g', amount: 10000).home, 3200);
  });

  test('a loan repayment\'s interest is spending under 利息, and '
      'follows the category renamed', () {
    final pay = TransferDrafts(
      main: 'bank',
      today: DateTime.utc(2026, 10, 4),
    ).repay('house', principal: 8812, interest: 2500);
    expect(pay.spendingParts, [(interestCategory, 2500)]);
    final renamed = pay.withCategory('房貸利息', from: interestCategory);
    expect(renamed.feeAs, '房貸利息');
    expect(renamed.spendingParts, [('房貸利息', 2500)]);
    expect(renamed.category, pay.category);
    // Any other transfer's fee is 其他支出, as before.
    final plain = TransferDrafts.between(
      date: pay.date,
      from: 'bank',
      to: 'cash',
      amount: 100,
      fee: 15,
    );
    expect(plain.spendingParts, [(feeCategory, 15)]);
    expect(plain.withCategory('x', from: interestCategory).feeAs, isNull);
  });

  group('what the app books by itself', () {
    String renamed(String name) => switch (name) {
      '其他支出' => '雜項',
      '其他收入' => '外快',
      _ => name,
    };
    Entry of(
      EntryType type,
      String category, {
      int fee = 0,
      String? feeAs,
      List<(String, int)> parts = const [],
      String note = '',
    }) => Entry(
      id: 'e',
      date: DateTime.utc(2026, 9),
      type: type,
      amount: 500,
      account: 'bank',
      to: type == EntryType.transfer ? 'cash' : null,
      category: category,
      fee: fee,
      feeAs: feeAs,
      parts: parts,
      note: note,
    );

    test('goes under the category standing for its name', () {
      expect(of(EntryType.expense, '其他支出').filed(renamed).category, '雜項');
      expect(of(EntryType.income, '其他收入').filed(renamed).category, '外快');
      final split = of(
        EntryType.expense,
        '其他支出',
        parts: const [('其他支出', 200), ('飲食', 300)],
      ).filed(renamed);
      expect(split.parts, [('雜項', 200), ('飲食', 300)]);
      final interest = of(EntryType.transfer, '轉帳', fee: 9, feeAs: '其他支出');
      expect(interest.filed(renamed).feeAs, '雜項');
    });

    test('is the same entry when none stands for it, or it names another', () {
      for (final e in [
        of(EntryType.dividend, '股息收入'),
        of(EntryType.expense, '飲食'),
        of(EntryType.transfer, '轉帳'),
        of(EntryType.transfer, '轉帳', fee: 9, feeAs: '利息'),
      ]) {
        expect(e.filed(renamed), same(e));
      }
      final e = of(EntryType.transfer, '轉帳', fee: 15);
      expect(e.filed((name) => name), same(e));
    });

    test('a fee with no category of its own counts there, and is not given '
        'one', () {
      final e = of(EntryType.transfer, '轉帳', fee: 15);
      expect(e.feeUnder, '其他支出');
      expect(e.spendingParts, [('其他支出', 15)]);
      final there = e.filed(renamed);
      expect((there.feeUnder, there.feeAs), ('雜項', null));
      expect(there.spendingParts, [('雜項', 15)]);
      expect(there.filed(renamed), same(there));
      // Through a change of anything else, and back once one is so called.
      expect(there.withAccount('cash').feeUnder, '雜項');
      expect(there.withCategory('餐費', from: '飲食').feeUnder, '雜項');
      expect(there.filed((name) => name).feeUnder, '其他支出');
      final interest = of(EntryType.transfer, '轉帳', fee: 9, feeAs: '利息');
      expect(interest.feeUnder, '利息');
    });

    test('an adjustment told by its shape stays one under another name', () {
      final e = of(EntryType.expense, '其他支出', note: '對帳調整').filed(renamed);
      expect((e.category, e.mark), ('雜項', EntryMark.reconciliation));
      expect(e.spending, 0);
    });
  });

  test('a repayment keeps the period it pays through every change', () {
    final pay = TransferDrafts(
      main: 'bank',
      today: DateTime.utc(2026, 10, 4),
    ).repay('house', principal: 8812, interest: 2500, period: 8);
    expect(pay.loanPeriod, 8);
    expect(pay.withCategory('房貸利息', from: interestCategory).loanPeriod, 8);
    expect(pay.withId('y').loanPeriod, 8);
    expect(pay.inGroup('g').loanPeriod, 8);
    expect(pay.withLinks(recurring: 'r').loanPeriod, 8);
    expect(
      pay
          .withShare(
            account: 'b',
            category: 'c',
            parts: const [],
            tags: const [],
            home: null,
          )
          .loanPeriod,
      8,
    );
    expect(pay.withWorth(home: null, received: null).loanPeriod, 8);
    expect(pay.withAccount('cash').loanPeriod, 8);
    expect(
      TransferDrafts(
        main: 'bank',
        today: DateTime.utc(2026, 10, 4),
      ).repay('house', principal: 1, interest: 1).loanPeriod,
      isNull,
    );
  });

  test('withWorth sets the worth at home and what arrives, nothing else', () {
    final e = Entry(
      id: 'x',
      date: _day,
      type: EntryType.expense,
      amount: 100,
      account: 'usd',
      category: '飲食',
      note: 'n',
      home: 3200,
    );
    final kept = e.withWorth(home: null, received: 7);
    expect((kept.home, kept.received), (null, 7));
    expect(
      (kept.id, kept.amount, kept.account, kept.category, kept.note),
      ('x', 100, 'usd', '飲食', 'n'),
    );
  });

  group('a reconciliation adjustment is neither spending nor income', () {
    Entry adjustment(
      EntryType type, {
      String? category,
      String note = reconcileNote,
      String? refundOf,
      int installments = 0,
      List<(String, int)> parts = const [],
    }) => Entry(
      id: 'r',
      date: _day,
      type: type,
      amount: 2000,
      account: 'cash',
      category:
          category ??
          (type == EntryType.income ? otherIncomeCategory : feeCategory),
      note: note,
      refundOf: refundOf,
      installments: installments,
      parts: parts,
    );

    test('the shape of an adjustment, either way, as 對帳 writes it and old '
        'books hold it', () {
      for (final type in [EntryType.expense, EntryType.income]) {
        final e = adjustment(type);
        expect(e.isReconciliation, isTrue, reason: '$type');
        expect((e.spending, e.earning), (0, 0));
        expect(e.spendingParts, isEmpty);
      }
    });

    test('anything else of its note is spending or income as before', () {
      final others = [
        adjustment(EntryType.expense, note: '對帳調整了'),
        adjustment(EntryType.expense, category: '飲食'),
        adjustment(EntryType.income, category: feeCategory),
        adjustment(EntryType.expense, installments: 3),
        adjustment(
          EntryType.expense,
          parts: const [(feeCategory, 1000), ('飲食', 1000)],
        ),
        adjustment(EntryType.income, refundOf: 'x'),
        adjustment(EntryType.transfer),
      ];
      for (final e in others) {
        expect(e.isReconciliation, isFalse, reason: '$e');
      }
      expect(others[0].spending, 2000);
      expect(others[2].earning, 2000);
    });
  });

  test('one marked a reconciliation is one whatever its note or '
      'category; another mark, or a transfer, is not', () {
    Entry marked(
      EntryType type, {
      String note = '',
      String category = '飲食',
      EntryMark mark = EntryMark.reconciliation,
    }) => Entry(
      id: 'm',
      date: _day,
      type: type,
      amount: 700,
      account: 'cash',
      category: category,
      note: note,
      mark: mark,
    );
    for (final type in [EntryType.expense, EntryType.income]) {
      final e = marked(type, note: '盤點差額');
      expect(e.isReconciliation, isTrue, reason: '$type');
      expect(e.isReconciliationByShape, isFalse);
      expect((e.spending, e.earning), (0, 0));
    }
    expect(marked(EntryType.transfer).isReconciliation, isFalse);
    // That shape under another mark is that mark's.
    final reward = marked(
      EntryType.income,
      note: reconcileNote,
      category: otherIncomeCategory,
      mark: EntryMark.reward,
    );
    expect(reward.isReconciliationByShape, isTrue);
    expect(reward.isReconciliation, isFalse);
    expect(reward.earning, 700);
  });

  test('an adjustment told by its shape takes the mark as its category '
      'changes, so it stays neither spending nor income', () {
    Entry unmarked(EntryType type, String category) => Entry(
      id: 'r',
      date: _day,
      type: type,
      amount: 5000,
      account: 'cash',
      category: category,
      note: reconcileNote,
    );
    for (final e in [
      unmarked(EntryType.expense, feeCategory),
      unmarked(EntryType.income, otherIncomeCategory),
    ]) {
      expect((e.mark, e.isReconciliation), (null, true));
      for (final moved in [
        e.withCategory('雜項', from: e.category),
        e.withCategory('雜項'),
      ]) {
        expect((moved.category, moved.mark), ('雜項', EntryMark.reconciliation));
        expect((moved.spending, moved.earning), (0, 0));
      }
      // Another category renamed leaves it as it was.
      expect(e.withCategory('食', from: '餐飲').mark, isNull);
    }
    // Spending under the same note in a category of its own is spending.
    final own = unmarked(EntryType.expense, '餐飲').withCategory('食');
    expect((own.mark, own.spending), (null, 5000));
  });
}
