/// 紀錄's rows and sums (R159-1): every entry is asked of the filters,
/// the members of a group too; a group shows as one row by its spending
/// when the spending is let through, else its members that are, one by
/// one; narrowed to a person, the sums are how what they owe moved, and
/// over the whole book they agree with 代墊與借貸.
library;

import 'dart:math';

import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/debts/model/debts.dart';
import 'package:expense_tracker/src/features/entries/model/record_rows.dart';
import 'package:expense_tracker/src/features/entries/ui/entry_filter.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../baseline/baseline_ledger.dart';
import '../../../support/fuzz.dart';

void main() {
  group('R159-1: a spending written with a share paid for a friend', () {
    late Ledger ledger;
    late Account person;
    late Account bank;
    late String category;

    setUp(() {
      // Review 159's probe 1: 1,000 paid from the bank, 400 of it for
      // 代墊朋友, written as one.
      ledger = demoLedger();
      person = ledger.accounts.open.firstWhere(
        (a) => a.kind == AccountKind.receivable,
      );
      bank = ledger.accounts.open.firstWhere(
        (a) => !a.kind.isDebt && a.kind != AccountKind.receivable,
      );
      category = ledger.categories.forEntries(income: false).first.name;
      final today = ledger.today;
      ledger.entryCommands.addAll([
        Entry(
          id: 'p159-paid',
          date: today,
          type: EntryType.expense,
          amount: 600,
          account: bank.id,
          category: category,
          note: '聚餐',
          group: 'g159',
        ),
        Entry(
          id: 'p159-lent',
          date: today,
          type: EntryType.transfer,
          amount: 400,
          account: bank.id,
          to: person.id,
          category: '',
          note: '幫朋友先付',
          group: 'g159',
        ),
      ]);
    });

    RecordRows rowsOf(EntryFilter filter, {String words = ''}) => recordRows(
      recordSource(
        ledger.entries,
        ledger.searchService,
        month: (ledger.today.year, ledger.today.month),
        words: words,
      ),
      (e) => filter.shows(ledger.accounts, ledger.categories, e),
      ledger.entryQueryService,
    );

    List<(String, bool)> ours(RecordRows rows) => [
      for (final (:entry, :merge) in rows.rows)
        if (entry.id.startsWith('p159')) (entry.id, merge),
    ];

    test('by the person: the transfer, as a row of its own, and the sums '
        'are what they came to owe', () {
      final filter = EntryFilter(account: person.id);
      final rows = rowsOf(filter);
      expect(ours(rows), [('p159-lent', false)]);
      expect(
        ledger.reportService.owedBy(person.id).map((p) => p.$1.id),
        contains('p159-lent'),
        reason: '代墊與借貸 counts it',
      );
      final before = rows.sums(ledger.reportService, person.id);
      ledger.entryCommands.removeAll({'p159-paid', 'p159-lent'});
      final without = rowsOf(filter).sums(ledger.reportService, person.id);
      expect(before.income - without.income, 400);
      expect(before.expense, without.expense);
    });

    test('by 轉帳: the transfer, as a row of its own', () {
      final rows = rowsOf(const EntryFilter(kind: KindFilter.transfer));
      expect(ours(rows), [('p159-lent', false)]);
    });

    test('unfiltered, or by what the spending matches: one row, by the '
        'spending, for the whole', () {
      expect(ours(rowsOf(const EntryFilter())), [('p159-paid', true)]);
      expect(ours(rowsOf(EntryFilter(category: category))), [
        ('p159-paid', true),
      ]);
      // By the bank: both are on it; still one row, and the sums are what
      // left the bank, the share paid for the friend too.
      final byBank = rowsOf(EntryFilter(account: bank.id));
      expect(ours(byBank), [('p159-paid', true)]);
      expect(
        byBank.counted.where((e) => e.group == 'g159').map((e) => e.id),
        unorderedEquals(['p159-paid', 'p159-lent']),
      );
    });

    test('the sums with no account are still income and spending', () {
      final all = rowsOf(const EntryFilter());
      final listed = ledger.reportService.totalsOf(all.counted);
      expect(all.sums(ledger.reportService, null), listed);
      ledger.entryCommands.removeAll({'p159-paid', 'p159-lent'});
      final without = rowsOf(const EntryFilter())
          .sums(ledger.reportService, null);
      expect(listed.expense - without.expense, 600);
      expect(listed.income, without.income);
    });

    test('a search that finds only the transfer lists it', () {
      expect(ours(rowsOf(const EntryFilter(), words: '幫朋友')), [
        ('p159-lent', false),
      ]);
      expect(ours(rowsOf(const EntryFilter(), words: '聚餐')), [
        ('p159-paid', true),
      ]);
    });
  });

  group('R159-1: narrowed to a person, 紀錄 agrees with 代墊與借貸', () {
    for (var seed = 0; seed < fuzzSeeds; seed++) {
      test('seed $seed', () {
        final ledger = _randomBook(seed);
        final today = ledger.today;
        for (final person in [
          for (final a in ledger.accounts.open)
            if (a.kind == AccountKind.receivable) a,
        ]) {
          final filter = EntryFilter(account: person.id);
          bool shows(Entry e) =>
              filter.shows(ledger.accounts, ledger.categories, e);
          // Month by month, as the page is stepped through.
          var net = 0;
          for (var m = 0; m < 9; m++) {
            final month = DateTime.utc(2026, 4 + m);
            final sums = recordRows(
              recordSource(
                ledger.entries,
                ledger.searchService,
                month: (month.year, month.month),
                words: '',
              ),
              shows,
              ledger.entryQueryService,
            ).sums(ledger.reportService, person.id);
            net += sums.income - sums.expense;
          }
          // All at once, as days chosen across the whole book.
          final whole = recordRows(
            recordSource(
              ledger.entries,
              ledger.searchService,
              month: (today.year, today.month),
              words: '',
              from: DateTime.utc(2026, 4),
              to: DateTime.utc(2026, 12, 31),
            ),
            shows,
            ledger.entryQueryService,
          ).sums(ledger.reportService, person.id);
          final balance = ledger.balanceService.balance(person.id);
          final why = '${person.id}, seed $seed';
          expect(whole.income - whole.expense, net, reason: why);
          // What the list adds up to, after what they owed from the start
          // (代墊與借貸 lists it first, D97; the list has no entry for it).
          expect(net + person.opening, balance, reason: why);
          expect(
            owedFrom(ledger.balanceService, person),
            max(0, net + person.opening),
            reason: why,
          );
        }
      });
    }
  });
}

/// A book with three people paid for (one owing from the start, one who
/// paid ahead, one kept in US\$), and spending written with shares for
/// them, sums lent and paid back, and other entries, some 預定 (after
/// today); what the book refuses is left out.
Ledger _randomBook(int seed) {
  final r = Random(seed);
  final ledger = ledgerOf(
    today: DateTime.utc(2026, 10, 31),
    accounts: const [
      Account('bank', '銀行', AccountKind.bank, 200000),
      Account('cash', '現金', AccountKind.cash, 5000),
      Account('card', '信用卡', AccountKind.card, 0, closingDay: 5, dueDay: 20),
      Account('usd', '美元戶', AccountKind.bank, 500000, currency: 'USD'),
      Account('amy', '阿美', AccountKind.receivable, 1200),
      Account('bob', '阿伯', AccountKind.receivable, -300),
      Account('kim', 'Kim', AccountKind.receivable, 0, currency: 'USD'),
    ],
    categories: [
      Category('飲食', 'food', 0xFF111111),
      Category('交通', 'car', 0xFF222222),
      Category('薪水', 'salary', 0xFF555555, income: true),
    ],
    rates: const {'USD': 32.0},
  );
  int pick(int lo, int hi) => lo + r.nextInt(hi - lo + 1);
  T of<T>(List<T> xs) => xs[r.nextInt(xs.length)];
  var n = 0;
  String id() => 'r${n++}';
  void put(List<Entry> entries) {
    try {
      ledger.entryCommands.addAll(entries);
    } on Object {
      // Refused: not in the book.
    }
  }

  Entry transfer(DateTime d, String from, String to, int amount, {String? g}) =>
      Entry(
        id: id(),
        date: d,
        type: EntryType.transfer,
        amount: amount,
        account: from,
        to: to,
        category: '',
        group: g,
      );

  for (var i = 0; i < 60; i++) {
    // From April to ten days after today: a few 預定.
    final d = DateTime.utc(2026, 4, 1).add(Duration(days: r.nextInt(224)));
    switch (r.nextInt(6)) {
      case 0 || 1:
        // A spending with a share paid for one or two of them.
        final dollars = r.nextInt(4) == 0;
        final from = dollars ? 'usd' : of(['bank', 'cash']);
        final people = dollars ? ['kim'] : (['amy', 'bob']..shuffle(r));
        final g = 'g$i';
        put([
          Entry(
            id: id(),
            date: d,
            type: EntryType.expense,
            amount: pick(100, 3000),
            account: from,
            category: '飲食',
            group: g,
          ),
          for (final p in people.take(pick(1, people.length)))
            transfer(d, from, p, pick(50, 1500), g: g),
        ]);
      case 2:
        // Lent on its own.
        final p = of(['amy', 'bob', 'kim']);
        put([transfer(d, p == 'kim' ? 'usd' : 'bank', p, pick(100, 2000))]);
      case 3:
        // Paid back.
        final p = of(['amy', 'bob', 'kim']);
        put([transfer(d, p, p == 'kim' ? 'usd' : 'bank', pick(50, 1500))]);
      default:
        // Nothing to do with them.
        final income = r.nextBool();
        put([
          Entry(
            id: id(),
            date: d,
            type: income ? EntryType.income : EntryType.expense,
            amount: pick(50, 5000),
            account: of(['bank', 'cash', 'card']),
            category: income ? '薪水' : '交通',
          ),
        ]);
    }
  }
  return ledger;
}
