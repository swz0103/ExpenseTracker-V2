import 'dart:io';
import 'dart:math';

import 'package:kernel/kernel.dart';
import 'package:storage/storage.dart';
import 'package:test/test.dart';

const card = AccountId('acct:card');
const other = AccountId('acct:bank');

/// Review 126 (WP4-F, PRF-01): the reads bounded by day equal the whole
/// reads filtered, on the SQL store (its month sums) and in memory: what
/// a card owes at a close from `sums(until)` equals the pass over its
/// postings it replaced, and `postingsOf(from)` and `daySums(from,
/// until)` hold what the whole lists hold within those days. Days at
/// `Day.beforeAll`, the first and last of a month, in two currencies,
/// with intents taken away again.
void main() {
  for (var seed = 0; seed < 12; seed++) {
    test('seed $seed', () {
      final dir = Directory.systemTemp.createTempSync('range-fuzz-');
      final db = EncryptedDatabase.open(
        File('${dir.path}/l.db'),
        StorageKey.random(),
      );
      addTearDown(() {
        db.close();
        dir.deleteSync(recursive: true);
      });
      final sql = db.journal;
      final mem = MemoryPostingStore();
      final r = Random(seed);
      final ids = <String>[];
      Day rnd() {
        // Some at beforeAll, some on month edges.
        final k = r.nextInt(20);
        if (k == 0) return Day.beforeAll;
        final y = 2025 + r.nextInt(2);
        final m = 1 + r.nextInt(12);
        final last = DateTime.utc(y, m + 1, 0).day;
        final d = k < 4 ? 1 : (k < 7 ? last : 1 + r.nextInt(last));
        return Day.stored(y * 10000 + m * 100 + d);
      }

      for (var i = 0; i < 300; i++) {
        if (ids.isNotEmpty && r.nextInt(5) == 0) {
          final id = ids.removeAt(r.nextInt(ids.length));
          sql.transaction(() => sql.remove(IntentId(id)));
          mem.transaction(() => mem.remove(IntentId(id)));
          continue;
        }
        final id = 'i$i';
        ids.add(id);
        final day = rnd();
        final cur = CurrencyCode(r.nextInt(6) == 0 ? 'USD' : 'TWD');
        final amount = r.nextInt(20000) - 10000;
        final postings = [
          Posting(
            intent: IntentId(id),
            line: 0,
            account: card,
            amount: amount,
            currency: cur,
            date: day,
            seq: i,
          ),
          Posting(
            intent: IntentId(id),
            line: 1,
            account: other,
            amount: -amount,
            currency: cur,
            date: day,
            seq: i,
          ),
        ];
        final row = IntentRow(
          id: IntentId(id),
          type: const IntentType('t'),
          date: day,
          seq: i,
          streams: const [],
        );
        sql.transaction(() => sql.put(row, postings));
        mem.transaction(() => mem.put(row, postings));
      }
      for (final store in <PostingStore>[sql, mem]) {
        for (var k = 0; k < 200; k++) {
          final closed = rnd();
          final old = [
            for (final p in store.postingsOf(card))
              if (p.date <= closed) -p.amount,
          ].fold(0, (a, b) => a + b);
          var now = 0;
          for (final MapEntry(:key, :value)
              in store.sums(until: closed).entries) {
            if (key.$1 == card) now -= value.amount;
          }
          expect(now, old, reason: 'owed at $closed (${store.runtimeType})');
          final after = Day.of(closed.date.addDays(1));
          expect(
            [for (final p in store.postingsOf(card, from: after)) p.intent],
            [
              for (final p in store.postingsOf(card))
                if (p.date >= after) p.intent,
            ],
          );
          final from = rnd();
          final until = rnd();
          expect(store.daySums(card, from: from, until: until), [
            for (final s in store.daySums(card))
              if (s.$1 >= from && s.$1 <= until) s,
          ], reason: '$from..$until');
        }
      }
    });
  }
}
