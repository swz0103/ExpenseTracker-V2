import 'dart:math';

import 'package:kernel/kernel.dart';
import 'package:test/test.dart';

import '../support/book.dart' hide book;
import '../support/book.dart' as support show book;

String snap(MemoryPostingStore s, Iterable<IntentId> ids) {
  final b = StringBuffer();
  for (final id in ids) {
    final r = s.intent(id);
    b.writeln(
      '$id ${r?.date.ymd} ${r?.seq} ${r?.streams} '
      '${[for (final p in s.postingsOfIntent(id)) p.toString()]}',
    );
  }
  b.writeln(
    'sums ${s.sums().entries.map((e) => '${e.key.$1.value}/${e.key.$2.value}=${e.value}').toList()..sort()}',
  );
  b.writeln('count ${s.intentCount} ${s.postingCount}');
  return b.toString();
}

/// The book of the journal's tests, with streams that read each other.
/// Beans spend as many dollars as the jar held before them. A move kept
/// with `in` joins those streams: in `pot` it adds a token to the
/// trading account, in `jar` and `pot` both as many beans to the jar as
/// there were tokens before it, in `jar` alone it spends as the beans do.
/// A change in `pot` changes what is posted in `jar` after it, so each
/// stream is posted again from where it was first reached, not the
/// batch's earliest change (review 145 R145-2).
IntentRegistry _registry() => IntentRegistry()
  ..register<Move>(
    IntentSpec(
      type: Move.kind,
      owner: owner,
      rule: const MoveRule(),
      amendable: true,
      touches: (i) => [i.from, i.to],
    ),
  )
  ..register<Beans>(
    const IntentSpec(type: Beans.kind, owner: owner, rule: _SpendingBeans()),
  )
  ..amend(
    Amender(
      slot: const SlotId('in'),
      owner: owner,
      order: 1,
      amend: _joined,
      streams: (touched, value, accounts) => [...value! as List<String>],
    ),
  );

BigInt _held(RuleContext context, AccountId account) =>
    context.before(account).fold(BigInt.zero, (n, p) => n + p.quantity);

/// As many dollars spent as beans in the jar before.
List<Line> _spent(RuleContext context) {
  final beans = _held(context, jar).toInt();
  return [Line(bank, -beans, twd), Line(food, beans, twd)];
}

final class _SpendingBeans implements PostingRule<Beans> {
  const _SpendingBeans();

  @override
  Iterable<String> streams(Beans intent) => const ['jar'];

  @override
  Posted post(Beans i, RuleContext context) =>
      switch (const BeansRule().post(i, context)) {
        Lines(:final lines) => Lines([...lines, ..._spent(context)]),
        final refused => refused,
      };
}

Posted _joined(Amendment a) {
  final streams = a.value as List<String>? ?? const <String>[];
  final jarred = streams.contains('jar');
  if (!streams.contains('pot')) {
    return Lines([...a.lines, if (jarred) ..._spent(a.context)]);
  }
  return Lines([
    ...a.lines,
    Line(trading, 0, twd, quantity: BigInt.one),
    if (jarred) Line(jar, 0, twd, quantity: _held(a.context, trading)),
  ]);
}

/// `Journal.putAll(intents, gone:, restreams:)` in one transaction
/// (review 144 R144-4), against a fresh posting of the book as it ends up
/// and against the old order (each taken away, the stream posted again,
/// then the rest), on fixed seeds: the regression fuzz of review 145
/// (400 seeds there; here 17, under a second: a stream reached through
/// a later intent left at its own start, or not read again from where it
/// was reached, fails on them).
void main() {
  ({
    Journal journal,
    MemoryPostingStore store,
    Map<IntentId, LedgerIntent> kept,
  })
  book() => support.book(with_: _registry());

  /// A book of [kept], posted afresh in one write; whether it posts.
  (
    ({
      Journal journal,
      MemoryPostingStore store,
      Map<IntentId, LedgerIntent> kept,
    }),
    bool,
  )
  afresh(Map<IntentId, LedgerIntent> kept) {
    final b = book();
    b.kept.addAll(kept);
    return (b, b.journal.putAll(kept.values) is Written);
  }

  test('combined putAll equals a fresh book; refusal iff the book is not '
      'one; old order never accepts what the new refuses', () {
    final problems = <String>[];
    var combined = 0, refused = 0, oldRefusedNewOk = 0, newRefusedOldOk = 0;
    for (var seed = 0; seed < _seeds; seed++) {
      final r = Random(seed);
      var env = book();
      var shadow = book(); // the old order, same history
      int pick(int lo, int hi) => lo + r.nextInt(hi - lo + 1);
      LedgerIntent make(String id, int seq, [bool? move]) {
        final d = day(6, pick(1, 6));
        return (move ?? r.nextBool())
            ? Move(
                id,
                d,
                seq,
                from: of(r, [bank, cash]),
                to: of(r, [cash, food, bank]),
                amount: pick(1, 50),
                amendments: {
                  if (r.nextInt(4) != 0)
                    'in': of(r, [
                      ['jar'],
                      ['pot'],
                      ['jar', 'pot'],
                    ]),
                },
              )
            : Beans(
                id,
                d,
                seq,
                r.nextBool() ? pick(1, 5) : -pick(1, 3),
                pick(1, 90),
              );
      }

      var n = 0;
      for (var step = 0; step < _steps; step++) {
        final ids = env.kept.keys.toList()..shuffle(r);
        final gone = <IntentId>[
          for (final id in ids.take(r.nextInt(3))) id,
          if (r.nextInt(5) == 0) const IntentId('never'),
        ];
        final puts = <LedgerIntent>[
          for (var k = r.nextInt(4); k > 0; k--) make('i${n++}', n),
          for (final id in ids.skip(gone.length).take(r.nextInt(2)))
            make(id.value, env.kept[id]!.seq, env.kept[id] is Move),
        ];
        final restream = r.nextInt(6) == 0;
        // A restream follows a change the source tells (a beans re-priced).
        final repriced = <IntentId, LedgerIntent>{};
        if (restream) {
          for (final id in ids.skip(gone.length)) {
            final i = env.kept[id]!;
            if (i is Beans && r.nextBool()) {
              repriced[id] = Beans(
                id.value,
                i.date,
                i.seq,
                i.count,
                pick(1, 90),
              );
            }
          }
        }
        final keptBefore = Map.of(env.kept);
        final before = snap(env.store, keptBefore.keys);
        // The end state of the records.
        final after = Map.of(env.kept)
          ..addAll(repriced)
          ..removeWhere((k, _) => gone.contains(k))
          ..addAll({for (final i in puts) i.id: i});
        env.kept
          ..clear()
          ..addAll(after);
        final res = env.journal.putAll(
          puts,
          gone: gone,
          restreams: restream ? const ['jar'] : const [],
        );
        combined++;
        // Oracle: the book as it ends up, posted afresh in one write.
        final (fresh, freshOk) = afresh(after);
        // Old order on the shadow: deletes, rematerialise, putAll, each
        // its own transaction; sound as the keeper had it.
        shadow.kept
          ..clear()
          ..addAll(after);
        var sound = true;
        for (final id in gone) {
          final x = shadow.journal.delete(id);
          sound &=
              (x is Written && x.report.stale.isEmpty) || x is IntentNotFound;
        }
        if (restream) {
          final x = shadow.journal.rematerialise('jar');
          sound &= x is Written && x.report.stale.isEmpty;
        }
        if (sound) sound = shadow.journal.putAll(puts) is Written;

        if (res is! Written) {
          refused++;
          if (freshOk) {
            problems.add(
              'seed $seed step $step: refused ${res.runtimeType} '
              'but the book as it ends up posts',
            );
          }
          if (snap(env.store, keptBefore.keys) != before) {
            problems.add('seed $seed step $step: refusal changed the store');
          }
          if (sound) newRefusedOldOk++;
          // Roll the records back as the keeper would (posted afresh).
          env.kept
            ..clear()
            ..addAll(keptBefore);
          // Both posted afresh from the records as they were.
          env = afresh(keptBefore).$1;
          shadow = afresh(keptBefore).$1;
          continue;
        }
        if (!sound) oldRefusedNewOk++;
        if (!freshOk) {
          problems.add(
            'seed $seed step $step: written but the book as it '
            'ends up does not post',
          );
          continue;
        }
        final ks = after.keys.toList()
          ..sort((a, b) => a.value.compareTo(b.value));
        final a = snap(env.store, [...ks, ...gone]);
        final b = snap(fresh.store, [...ks, ...gone]);
        if (a != b) {
          problems.add('seed $seed step $step: journal != fresh\n$a\n--\n$b');
        }
        // The shadow refused somewhere: posted afresh as it ends up.
        if (!sound) shadow = afresh(after).$1;
      }
    }
    expect(problems, isEmpty, reason: problems.take(3).join('\n====\n'));
    expect(newRefusedOldOk, 0, reason: 'refused what the old order took');
    // Each kind of step met: refused, and taken where the old order was not.
    expect(refused, isPositive);
    expect(oldRefusedNewOk, isPositive);
    expect(combined, _seeds * _steps);
  });
}

T of<T>(Random r, List<T> xs) => xs[r.nextInt(xs.length)];

const _seeds = 17;
const _steps = 40;
