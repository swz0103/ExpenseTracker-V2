import 'dart:math';

import 'package:kernel/kernel.dart';
import 'package:test/test.dart';

import '../support/book.dart';

Posting p(
  String intent,
  int line,
  AccountId a,
  int amount,
  Day d,
  int seq, {
  int quantity = 0,
  String sub = '',
}) => Posting(
  intent: IntentId(intent),
  line: line,
  account: a,
  amount: amount,
  currency: twd,
  date: d,
  seq: seq,
  quantity: BigInt.from(quantity),
  sub: sub,
);

IntentRow row(String id, Day d, int seq, [List<String> streams = const []]) =>
    IntentRow(
      id: IntentId(id),
      type: const IntentType('t'),
      date: d,
      seq: seq,
      streams: streams,
    );

/// The sums of [postings] in a plain pass, for comparison.
AccountSums scan(List<Posting> postings, int lo, int hi) {
  final out = <(AccountId, CurrencyCode), AccountSum>{};
  for (final x in postings) {
    if (x.date.ymd < lo || x.date.ymd > hi) continue;
    final k = (x.account, x.currency);
    out[k] = addSums(out[k] ?? noSum, (amount: x.amount, quantity: x.quantity));
  }
  return out..removeWhere((_, s) => isNoSum(s));
}

void main() {
  test('sums by month agree with a plain pass over every posting', () {
    final r = Random(7);
    final store = MemoryPostingStore();
    final all = <String, List<Posting>>{};
    for (var i = 0; i < 400; i++) {
      final d = Day.stored(
        20250000 + (1 + r.nextInt(12)) * 100 + 1 + r.nextInt(28),
      );
      final amount = r.nextInt(1000) + 1;
      final id = 'i${r.nextInt(150)}'; // some written over
      final ps = [
        p(id, 0, bank, -amount, d, i),
        p(id, 1, food, amount, d, i, quantity: r.nextInt(3)),
      ];
      store.put(row(id, d, i), ps);
      all[id] = ps;
    }
    for (var k = 0; k < 20; k++) {
      store.remove(IntentId("i${r.nextInt(150)}"));
    }
    final kept = [
      for (final MapEntry(:key, :value) in all.entries)
        if (store.intent(IntentId(key)) != null) ...value,
    ];
    for (final (lo, hi) in [
      (0, 99991231),
      (20250301, 20250331),
      (20250215, 20250710),
      (20250101, 20250101),
      (0, 20250614),
      // From a month's last day, which is all of that month it counts.
      (20250228, 20250305),
    ]) {
      expect(
        store.sums(
          from: lo == 0 ? null : Day.stored(lo),
          until: Day.stored(hi),
        ),
        scan(kept, lo, hi),
        reason: '$lo..$hi',
      );
    }
    expect(store.postingCount, kept.length);
  });

  test('a transaction that throws leaves everything as it was', () {
    final store = MemoryPostingStore();
    store.put(row('a', day(1, 1), 1), [
      p('a', 0, bank, 5, day(1, 1), 1),
      p('a', 1, food, -5, day(1, 1), 1),
    ]);
    store.keepAccounts(tree().all);
    expect(
      () => store.transaction(() {
        store.remove(const IntentId('a'));
        store.put(row('b', day(1, 2), 2), [p('b', 0, bank, 9, day(1, 2), 2)]);
        store.keepAccounts(const []);
        store.keepMark((rules: 1, revision: 2));
        throw StateError('no');
      }),
      throwsStateError,
    );
    expect(store.sums(), {
      (bank, twd): (amount: 5, quantity: BigInt.zero),
      (food, twd): (amount: -5, quantity: BigInt.zero),
    });
    expect(store.intent(const IntentId('b')), isNull);
    expect(store.accounts().length, 6);
    expect(store.mark, isNull);
    expect(
      () => store.transaction(() => store.transaction(() => 1)),
      throwsStateError,
    );
    store.keepMark((rules: 3, revision: 9));
    expect(store.mark, (rules: 3, revision: 9));
  });

  test('streams, postings in book order and before a place', () {
    final store = MemoryPostingStore();
    store.put(row('late', day(1, 3), 1, ['s']), [
      p('late', 0, jar, 3, day(1, 3), 1),
    ]);
    store.put(row('early', day(1, 1), 9, ['s']), [
      p('early', 0, jar, 1, day(1, 1), 9),
    ]);
    store.put(row('mid', day(1, 3), 0, ['s', 't']), [
      p('mid', 0, jar, 2, day(1, 3), 0),
    ]);
    expect(
      [
        for (final r in store.inStream('s', from: (date: day(1, 2), seq: 0)))
          r.id.value,
      ],
      ['mid', 'late'],
    );
    expect([for (final x in store.postingsOf(jar)) x.amount], [1, 2, 3]);
    expect(
      [
        for (final x in store.postingsOf(
          jar,
          before: (date: day(1, 3), seq: 1),
        ))
          x.amount,
      ],
      [1, 2],
    );
    expect(store.inStream('none', from: (date: day(1, 1), seq: 0)), isEmpty);
    expect(store.postingsOfIntent(const IntentId('none')), isEmpty);
    // Each end counted (TST-11): an intent standing at the place itself,
    // a posting dated the day itself.
    expect(
      [
        for (final r in store.inStream('s', from: (date: day(1, 3), seq: 0)))
          r.id.value,
      ],
      ['mid', 'late'],
    );
    expect(
      [for (final x in store.postingsOf(jar, from: day(1, 3))) x.amount],
      [2, 3],
    );
  });

  test("an account's day sums from one day to another, each end counted "
      '(TST-11)', () {
    final store = MemoryPostingStore();
    for (final (i, d) in [day(1, 2), day(1, 5), day(1, 9)].indexed) {
      store.put(row('i$i', d, i), [
        p('i$i', 0, bank, i + 1, d, i),
        p('i$i', 1, cash, -(i + 1), d, i),
      ]);
    }
    expect(store.daySums(bank, from: day(1, 2), until: day(1, 5)), [
      (day(1, 2), 1),
      (day(1, 5), 2),
    ]);
    expect(store.daySums(bank, from: day(1, 9), until: day(1, 9)), [
      (day(1, 9), 3),
    ]);
    // Sums from a month's last day: that day of the month counted.
    expect(store.sums(from: day(1, 31), until: day(2, 3)), isEmpty);
    store.put(row('end', day(1, 31), 9), [
      p('end', 0, bank, 7, day(1, 31), 9),
      p('end', 1, cash, -7, day(1, 31), 9),
    ]);
    expect(store.sums(from: day(1, 31), until: day(2, 3)), {
      (bank, twd): (amount: 7, quantity: BigInt.zero),
      (cash, twd): (amount: -7, quantity: BigInt.zero),
    });
  });

  test('sums by sub key, and clear keeps only the accounts', () {
    final store = MemoryPostingStore()..keepAccounts(tree().all);
    store.put(row('b1', day(1, 1), 1), [
      p('b1', 0, jar, 100, day(1, 1), 1, quantity: 10, sub: 'b1'),
    ]);
    store.put(row('b2', day(2, 1), 2), [
      p('b2', 0, jar, 50, day(2, 1), 2, quantity: 4, sub: 'b2'),
    ]);
    store.put(row('s', day(3, 1), 3), [
      p('s', 0, jar, -30, day(3, 1), 3, quantity: -3, sub: 'b1'),
    ]);
    expect(store.subSums(jar), {
      ('b1', twd): (amount: 70, quantity: BigInt.from(7)), // 100 - 30, 10 - 3
      ('b2', twd): (amount: 50, quantity: BigInt.from(4)),
    });
    expect(store.subSums(jar, until: day(1, 31)), {
      ('b1', twd): (amount: 100, quantity: BigInt.from(10)),
    });
    store.keepMark((rules: 1, revision: 4));
    store.clear();
    expect((store.intentCount, store.postingCount), (0, 0));
    expect(store.sums(), isEmpty);
    expect(store.accounts().length, 6);
    // Cleared and not yet posted whole: never the records' own.
    expect(store.mark, isNull);
  });

  test("an account's day sums, in day order, from the memory and the "
      'fresh store alike', () {
    final memory = MemoryPostingStore();
    final fresh = FreshPostingStore();
    for (final s in <PostingStore>[memory, fresh]) {
      s.transaction(() {
        s.put(row('a', day(1, 2), 1), [
          p('a', 0, bank, 5, day(1, 2), 1),
          p('a', 1, cash, -5, day(1, 2), 1),
        ]);
        s.put(row('b', day(1, 2), 2), [
          p('b', 0, bank, 3, day(1, 2), 2),
          p('b', 1, cash, -3, day(1, 2), 2),
        ]);
        s.put(row('c', day(1, 9), 3), [
          p('c', 0, bank, -4, day(1, 9), 3),
          p('c', 1, cash, 4, day(1, 9), 3),
        ]);
      });
      expect(s.daySums(bank), [(day(1, 2), 8), (day(1, 9), -4)]);
      expect(s.daySums(food), isEmpty);
    }
    expect(sumByDay(const []), isEmpty);
    // A posting built at run time keeps no quantity unless given one.
    final plain = Posting(
      intent: IntentId('x' * 2),
      line: 0,
      account: AccountId('b' * 2),
      amount: 1,
      currency: CurrencyCode('T' * 3),
      date: day(1, 1),
      seq: 0,
    );
    expect(
      (plain.quantity, plain.intent.value, plain.account.value),
      (BigInt.zero, 'xx', 'bb'),
    );
    expect(IntentType('t' * 2).value, 'tt');
    expect(OwnerId('o' * 2).value, 'oo');
    expect(startOfBook, (date: Day.beforeAll, seq: 0));
    expect(Day.afterAll.ymd, 99991231);
  });
}
