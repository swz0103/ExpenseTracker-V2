import 'dart:math';

import 'package:expense_tracker/src/core/ledger/models/models.dart';
import 'package:expense_tracker/src/core/ledger/portfolio.dart'
    show OversoldTrade;
import 'package:expense_tracker/src/core/ledger/repositories/entry_repository.dart';
import 'package:expense_tracker/src/core/ledger/repositories/holding_repository.dart';
import 'package:flutter_test/flutter_test.dart';

/// A trade's save replays the stocks whose entries changed, not every
/// stock (`HoldingRepository.replayChanged`, review 93, R93-2). Against a
/// shadow repository given the same calls that always replays every
/// entry, the holdings are exactly alike: the same stocks in the same
/// order, lots, totals, counts on every week, trades left out, and the
/// same trade refused as short, or none (review 102, R102-4, from its
/// probe). Over random runs of eight stocks, a third starting position
/// or not, buys, sales (first lots or average), cash and stock
/// dividends, reductions, splits and entries that name no stock:
/// - trades added, edited (another stock, kind or day), deleted, put
///   back, one to five saves between two replays;
/// - the day moving on, with a replay or without;
/// - the day turned, forward or back, one turn or several, the stocks of
///   the trades dated between the two days alone replayed
///   (`HoldingRepository.turnDay`, review 111, R111-2), against a
///   lenient replay of every entry, the next save followed stock by
///   stock;
/// - a lenient replay midway (a reload), new starting positions;
/// - a batch of more than the entries follow one by one.
void main() {
  const codes = [
    '1101',
    '1102',
    '1103',
    '1104',
    '1105',
    '2330',
    '0050',
    '9999',
  ];
  List<Holding> startOf(Random r) => [
    const Holding(
      '1101',
      '台泥',
      shares: 1000,
      price: 40,
      cost: 40000,
      change: 0,
    ),
    const Holding('1103', '嘉泥', shares: 0, price: 20, cost: 0, change: 0),
    if (r.nextBool())
      Holding(
        '2330',
        '台積',
        shares: 10 + r.nextInt(100),
        price: 600,
        cost: 50000,
        change: 0,
      ),
  ];
  final first = DateTime.utc(2026, 1, 1);

  String read(HoldingRepository h) {
    final b = StringBuffer()
      ..writeln([for (final x in h.every) _said(x)].join(' | '))
      ..writeln([for (final x in h.all) _said(x)].join(' | '))
      ..writeln(h.leftOut.join(','))
      ..writeln(
        '${h.marketValue} ${h.costBasis} ${h.realizedGain} ${h.dividends}',
      );
    for (final code in codes) {
      b.writeln(
        '$code ${[for (final l in h.lotsOf(code)) '${l.date} ${l.units} ${l.cost}'].join(';')}'
        ' ${h.reshapedBy(code, null)} ${h.reshapedBy(code, DateTime.utc(2026, 3, 1))}'
        ' ${_costOf(() => h.saleCost(code, 7))} ${_costOf(() => h.saleCost(code, 7, average: true))}',
      );
      for (var d = 0; d < 420; d += 7) {
        final day = first.add(Duration(days: d));
        b.write(
          ' ${h.sharesOn(code, day)}/${h.sharesCountedOn(code, day)}'
          '/${h.inTodaysShares(code, day, 100)}',
        );
      }
      b.writeln();
    }
    return b.toString();
  }

  for (var seed = 1; seed <= 10; seed++) {
    test('seed $seed', () {
      final r = Random(seed);
      var today = DateTime.utc(2026, 9, 1);
      var n = 0;
      Entry trade([String? id]) {
        id ??= 't${n++}';
        final code = codes[r.nextInt(codes.length)];
        final date = first.add(Duration(days: r.nextInt(320)));
        final kind = r.nextInt(14);
        return switch (kind) {
          < 5 => Entry(
            id: id,
            date: date,
            type: EntryType.buy,
            amount: 1000 + r.nextInt(9000),
            account: 'bank',
            holding: code,
            shares: 10 + r.nextInt(200),
            fee: r.nextInt(30),
          ),
          < 9 => Entry(
            id: id,
            date: date,
            type: EntryType.sell,
            amount: 1000 + r.nextInt(9000),
            account: 'bank',
            holding: code,
            shares: 1 + r.nextInt(150),
            average: r.nextInt(4) == 0,
          ),
          9 => Entry(
            id: id,
            date: date,
            type: EntryType.dividend,
            amount: r.nextInt(500),
            account: 'bank',
            holding: code,
          ),
          10 => Entry(
            id: id,
            date: date,
            type: EntryType.dividend,
            amount: 0,
            account: 'bank',
            holding: code,
            shares: r.nextBool() ? 5 + r.nextInt(50) : -(1 + r.nextInt(20)),
          ),
          11 => Entry(
            id: id,
            date: date,
            type: EntryType.dividend,
            amount: 0,
            account: 'bank',
            holding: code,
            shares: 10 + r.nextInt(100),
            split: true,
          ),
          _ => Entry(
            id: id,
            date: date,
            type: EntryType.expense,
            amount: 50,
            account: 'bank',
          ),
        };
      }

      final opened = [for (var i = 0; i < 40; i++) trade()];
      var start = startOf(r);
      final entries = EntryRepository(opened);
      final inc = HoldingRepository(start, moveOf: (_) => 0.5)
        ..replay(opened, today: today, lenient: true);
      final full = HoldingRepository(start, moveOf: (_) => 0.5)
        ..replay(opened, today: today, lenient: true);

      String? viaInc() {
        try {
          inc.replayChanged(entries, today: today);
          return null;
        } on OversoldTrade catch (s) {
          return s.entry.id;
        }
      }

      String? viaFull() {
        try {
          full.replay(entries.all, today: today);
          return null;
        } on OversoldTrade catch (s) {
          return s.entry.id;
        }
      }

      final gone = <(int, Entry)>[];
      var refused = 0;
      for (var step = 0; step < 150; step++) {
        final undo = <void Function()>[];
        final saves = r.nextInt(4) == 0 ? 2 + r.nextInt(4) : 1;
        var replayNow = true;
        for (var s = 0; s < saves; s++) {
          final op = r.nextInt(18);
          if (op < 4 || entries.isEmpty) {
            final e = trade();
            entries.add(e);
            undo.add(() => entries.remove(e));
          } else if (op < 7) {
            final i = r.nextInt(entries.length);
            final old = entries[i];
            entries[i] = trade(old.id);
            undo.add(() => entries[i] = old);
          } else if (op < 9) {
            final i = r.nextInt(entries.length);
            final e = entries.removeAt(i);
            gone.add((i, e));
            undo.add(() => entries.insert(min(i, entries.length), e));
          } else if (op < 10 && gone.isNotEmpty) {
            final (i, e) = gone.removeLast();
            entries.insert(min(i, entries.length), e);
            undo.add(() => entries.remove(e));
          } else if (op == 10) {
            today = today.add(Duration(days: 1 + r.nextInt(20)));
          } else if (op == 11) {
            // A reload: a lenient replay of both; or the day checked
            // with no new day.
            if (r.nextBool()) {
              inc.replay(entries.all, today: today, lenient: true);
            } else {
              inc.turnDay(entries, today: today);
            }
            full.replay(entries.all, today: today, lenient: true);
          } else if (op >= 16) {
            // The day turned (checkDay), forward or back, once or more.
            for (var k = r.nextInt(3); k >= 0; k--) {
              today = today.add(Duration(days: r.nextInt(40) - 8));
              inc.turnDay(entries, today: today);
              full.replay(entries.all, today: today, lenient: true);
            }
            expect(read(inc), read(full), reason: 'step $step: turned');
          } else if (op == 12) {
            start = startOf(r);
            inc.replaceStart(start);
            full.replaceStart(start);
            inc.replay(entries.all, today: today, lenient: true);
            full.replay(entries.all, today: today, lenient: true);
          } else if (op == 13) {
            final batch = [for (var i = 0; i < 70; i++) trade()];
            final count = entries.length;
            entries.addAll(batch);
            undo.add(() => entries.removeRange(count, entries.length));
          } else {
            // A day passes and nothing is replayed until the next save.
            today = today.add(const Duration(days: 1));
            replayNow = false;
          }
        }
        if (!replayNow && r.nextBool()) continue;
        final want = viaFull();
        final got = viaInc();
        expect(got, want, reason: 'step $step: refused');
        if (got != null) {
          refused++;
          for (final u in undo.reversed) {
            u();
          }
          expect(viaInc(), viaFull(), reason: 'step $step: undone');
        }
        expect(read(inc), read(full), reason: 'step $step');
      }
      expect(refused, greaterThan(0));
    }, timeout: const Timeout(Duration(minutes: 5)));
  }

  test('a short trade a buy since made whole is held short again after '
      'the day turned, as a whole replay holds it', () {
    // Review 111, R111-2: the day's turn keeps only the short trades a
    // lenient replay of every entry finds, not every one kept before.
    final d = DateTime.utc(2026, 3, 2);
    final sale = Entry(
      id: 'sale',
      date: d,
      type: EntryType.sell,
      amount: 5000,
      account: 'bank',
      holding: '1101',
      shares: 100,
    );
    final buy = Entry(
      id: 'buy',
      date: d.subtract(const Duration(days: 1)),
      type: EntryType.buy,
      amount: 9000,
      account: 'bank',
      holding: '1101',
      shares: 200,
    );
    for (final turned in [false, true]) {
      final entries = EntryRepository([sale]);
      final h = HoldingRepository(const [], moveOf: (_) => null)
        ..replay(entries.all, today: d, lenient: true)
        ..replayChanged(entries, today: d);
      entries.add(buy);
      h.replayChanged(entries, today: d);
      final next = d.add(const Duration(days: 1));
      if (turned) {
        h.turnDay(entries, today: next);
      } else {
        h.replay(entries.all, today: next, lenient: true);
      }
      entries.remove(buy);
      expect(
        () => h.replayChanged(entries, today: next),
        throwsA(isA<OversoldTrade>()),
        reason: turned ? 'turnDay' : 'whole replay',
      );
    }
  });
}

String _said(Holding h) =>
    '${h.code} ${h.shares} ${h.price} ${h.cost} ${h.change} ${h.dividends} ${h.realized}';

String _costOf(int Function() cost) {
  try {
    return '${cost()}';
  } on StateError {
    return 'short';
  }
}
