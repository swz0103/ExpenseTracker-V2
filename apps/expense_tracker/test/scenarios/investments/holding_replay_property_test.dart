import 'dart:math';

import 'package:expense_tracker/src/core/ledger/models/models.dart';
import 'package:expense_tracker/src/core/ledger/portfolio.dart'
    show OversoldTrade;
import 'package:expense_tracker/src/core/ledger/repositories/entry_repository.dart';
import 'package:expense_tracker/src/core/ledger/repositories/holding_repository.dart';
import 'package:flutter_test/flutter_test.dart';

/// A trade's save replays the stocks whose entries changed, not every
/// stock (`HoldingRepository.replayChanged`, review 93, R93-2). Over
/// random sequences of trades added, edited (another day, stock, kind or
/// count of shares), deleted, undone and put back, splits, stock
/// dividends and reductions among them, an old book's short sale
/// tolerated, trades dated ahead and the day moving on, the holdings are
/// exactly those of a replay of every trade: the same stocks in the same
/// order, lots, counts on every day, trades left out, and the same trade
/// refused as short, or none.
void main() {
  const codes = ['1101', '1102', '1103', '1104', '1105'];
  const start = [
    Holding('1101', '台泥', shares: 1000, price: 40, cost: 40000, change: 0),
    Holding('1103', '嘉泥', shares: 0, price: 20, cost: 0, change: 0),
  ];
  final first = DateTime.utc(2026, 1, 1);

  /// Everything a reader of the holdings sees.
  String read(HoldingRepository h) {
    final b = StringBuffer()
      ..writeln([for (final x in h.every) _said(x)].join(' | '))
      ..writeln([for (final x in h.all) _said(x)].join(' | '))
      ..writeln(h.leftOut.join(','));
    for (final code in codes) {
      b.writeln(
        '$code ${[for (final l in h.lotsOf(code)) '${l.date} ${l.units} ${l.cost}'].join(';')}'
        ' ${h.reshapedBy(code, null)} ${h.reshapedBy(code, DateTime.utc(2026, 3, 1))}'
        ' ${_costOf(() => h.saleCost(code, 7))}'
        ' ${_costOf(() => h.saleCost(code, 7, average: true))}',
      );
      for (var d = 0; d < 400; d += 9) {
        final day = first.add(Duration(days: d));
        b.write(' ${h.sharesOn(code, day)}/${h.sharesCountedOn(code, day)}');
      }
      b.writeln();
    }
    return b.toString();
  }

  for (final seed in [1, 2, 3, 4, 5, 6, 7, 8]) {
    test('seed $seed: replayed by stock as by the whole book', () {
      final r = Random(seed);
      var today = DateTime.utc(2026, 9, 1);
      var n = 0;
      Entry trade([String? id]) {
        id ??= 't${n++}';
        final code = codes[r.nextInt(codes.length)];
        final date = first.add(Duration(days: r.nextInt(300)));
        final kind = r.nextInt(12);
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
          _ => Entry(
            id: id,
            date: date,
            type: EntryType.dividend,
            amount: 0,
            account: 'bank',
            holding: code,
            shares: 10 + r.nextInt(100),
            split: true,
          ),
        };
      }

      // An old book, perhaps with a sale short of shares, read leniently.
      final opened = [
        for (var i = 0; i < 30; i++) trade(),
        // Some spending between, which names no stock.
        for (var i = 0; i < 10; i++)
          Entry(
            id: 's$i',
            date: first.add(Duration(days: i * 20)),
            type: EntryType.expense,
            amount: 100,
            account: 'bank',
          ),
      ];
      final entries = EntryRepository(opened);
      final kept = HoldingRepository(start, moveOf: (_) => null)
        ..replay(opened, today: today, lenient: true);

      /// The whole replay of every entry, from the book as opened.
      (HoldingRepository, String?) whole() {
        final h = HoldingRepository(start, moveOf: (_) => null)
          ..replay(opened, today: today, lenient: true);
        try {
          h.replay(entries.all, today: today);
          return (h, null);
        } on OversoldTrade catch (short) {
          return (h, short.entry.id);
        }
      }

      String? replayed() {
        try {
          kept.replayChanged(entries, today: today);
          return null;
        } on OversoldTrade catch (short) {
          return short.entry.id;
        }
      }

      final gone = <(int, Entry)>[];
      var refused = 0;
      for (var step = 0; step < 150; step++) {
        final op = r.nextInt(12);
        final undo = <void Function()>[];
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
          undo.add(() => entries.insert(i, e));
        } else if (op < 11 && gone.isNotEmpty) {
          // Put back, as an undo or a restore from the trash.
          final (i, e) = gone.removeLast();
          final at = min(i, entries.length);
          entries.insert(at, e);
          undo.add(() => entries.remove(e));
        } else {
          // The day moves on.
          today = today.add(Duration(days: 1 + r.nextInt(20)));
        }
        final (reference, short) = whole();
        final got = replayed();
        expect(got, short, reason: 'step $step: the trade refused');
        if (got != null) {
          refused++;
          // Undone, as the save that made it is (`replayOrUndo`).
          for (final u in undo.reversed) {
            u();
          }
          expect(replayed(), isNull, reason: 'step $step: undone');
          final (back, none) = whole();
          expect(none, isNull);
          expect(read(kept), read(back), reason: 'step $step: undone');
          continue;
        }
        expect(read(kept), read(reference), reason: 'step $step');
      }
      expect(refused, greaterThan(0), reason: 'some change refused as short');
    });
  }
}

String _said(Holding h) =>
    '${h.code} ${h.shares} ${h.price} ${h.cost} ${h.change} ${h.dividends} '
    '${h.realized}';

/// What [cost] gives, or that fewer shares are held.
String _costOf(int Function() cost) {
  try {
    return '${cost()}';
  } on StateError {
    return 'short';
  }
}
