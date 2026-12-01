import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/codec/record_json.dart';
import 'package:flutter_test/flutter_test.dart';

/// Review 65 #1-#3, as regression tests: the RefundBeforeSpending mirror rule against an older book
/// whose refund (9/18) is dated before its purchase (9/20).
void main() {
  Ledger older() => Ledger(
    today: DateTime.utc(2026, 10, 1),
    accounts: const [Account('bank', '銀行', AccountKind.bank, 1000)],
    categories: const [],
    entries: [
      Entry(
        id: 'buy',
        date: DateTime.utc(2026, 9, 20),
        type: EntryType.expense,
        amount: 300,
        account: 'bank',
      ),
      Entry(
        id: 'ref',
        date: DateTime.utc(2026, 9, 18),
        type: EntryType.income,
        amount: 100,
        account: 'bank',
        refundOf: 'buy',
      ),
      Entry(
        id: 'a',
        date: DateTime.utc(2026, 9, 23),
        type: EntryType.expense,
        amount: 7,
        account: 'bank',
      ),
      Entry(
        id: 'b',
        date: DateTime.utc(2026, 9, 24),
        type: EntryType.expense,
        amount: 9,
        account: 'bank',
      ),
    ],
    holdings: const [],
    budgets: const [],
    recurring: const [],
  );
  List<String> live(Ledger l) => [for (final e in l.entries.all) e.id]..sort();
  List<String> trashed(Ledger l) =>
      [for (final t in l.trash.all) t.entry.id]..sort();

  test('R65-1a: undo of deleting the old refund alone puts it back', () {
    final l = older();
    final removed = l.entryCommands.removeAll(['ref']);
    final ok = l.entryCommands.restoreAll(removed);
    expect(ok, isTrue);
    expect(trashed(l), isEmpty);
    expect(live(l), contains('ref'));
  });

  test('R65-1b: undo of a multi-delete that took the old pair along '
      'brings back the unrelated entries too', () {
    final l = older();
    final removed = l.entryCommands.removeAll(['a', 'b', 'buy']);
    final ok = l.entryCommands.restoreAll(removed);
    expect(ok, isTrue);
    expect(live(l), containsAll(['a', 'b', 'buy', 'ref']));
  });

  test('R65-1c: from 最近刪除, 復原 of an unrelated member (a) works', () {
    final l = older();
    l.entryCommands.removeAll(['a', 'b', 'buy']);
    final a = l.trash.all.firstWhere((t) => t.entry.id == 'a');
    final ok = l.entryCommands.restoreTrashed(a);
    expect(ok, isTrue);
    expect(live(l), contains('a'));
  });

  test('R65-1d: 復原 of the old refund on its own from 最近刪除', () {
    final l = older();
    l.entryCommands.removeAll(['ref']);
    final r = l.trash.all.single;
    final ok = l.entryCommands.restoreTrashed(r);
    expect(ok, isTrue);
    expect(live(l), contains('ref'));
  });

  test('R65-1e control: editing the old refund note still saves', () {
    final l = older();
    final ref = l.entries.byId('ref')!;
    final issue = l.entryValidator.validate(
      ref.withLabels(merchant: 'x'),
      replacing: ref,
    );
    expect(issue, isNull);
  });

  test('R65-3: purge one member, then undo: the loss is told', () {
    final l = older();
    final removed = l.entryCommands.removeAll(['a', 'b']);
    final b = l.trash.all.firstWhere((t) => t.entry.id == 'b');
    l.entryCommands.discardTrashed([b]);
    final ok = l.entryCommands.restoreAll(removed);
    expect(
      ok,
      isFalse,
      reason: 'b is gone for good, yet the undo says all back',
    );
    expect(l.problem.value, isA<GoneForGood>());
    expect(live(l), contains('a'));
  });

  test('R65-1f: the pair from 最近刪除, by its purchase or by its refund '
      'withOriginal', () {
    for (final byRefund in [false, true]) {
      final l = older();
      l.entryCommands.removeAll(['buy']);
      final pick = l.trash.all.firstWhere(
        (t) => t.entry.id == (byRefund ? 'ref' : 'buy'),
      );
      final ok = byRefund
          ? l.entryCommands.restoreTrashed(pick, withOriginal: true)
          : l.entryCommands.restoreTrashed(pick);
      expect(ok, isTrue, reason: 'byRefund $byRefund');
      expect(live(l), containsAll(['buy', 'ref']));
    }
  });

  test('R65-2: restored, edited, deleted again, then the old undo', () {
    final l = older();
    final removed = l.entryCommands.removeAll(['a', 'b']);
    final a = l.trash.all.firstWhere((t) => t.entry.id == 'a');
    l.entryCommands.restoreTrashed(a);
    l.entryCommands.replace(l.entries.byId('a')!.withLabels(merchant: 'NEW'));
    l.entryCommands.removeAll(['a']);
    final ok = l.entryCommands.restoreAll(removed);
    final back = l.entries.byId('a');
    expect(ok, isTrue);
    expect(back?.merchant, 'NEW', reason: 'the stale snapshot came back');
  });

  // Review 68 #1: only a refund already dated before its purchase when it
  // was deleted comes back so; one the purchase moved past while it sat
  // in the trash is refused.
  group('R68-1: a refund the purchase moved past while in the trash', () {
    Entry buy(DateTime d) => Entry(
      id: 'buy',
      date: d,
      type: EntryType.expense,
      amount: 300,
      account: 'bank',
    );
    Ledger fresh() => Ledger(
      today: DateTime.utc(2026, 10, 1),
      accounts: const [Account('bank', '銀行', AccountKind.bank, 1000)],
      categories: const [],
      entries: [
        buy(DateTime.utc(2026, 9, 20)),
        Entry(
          id: 'ref',
          date: DateTime.utc(2026, 9, 22),
          type: EntryType.income,
          amount: 100,
          account: 'bank',
          refundOf: 'buy',
        ),
      ],
      holdings: const [],
      budgets: const [],
      recurring: const [],
    );
    void refusedBeforeSpending(Ledger l) {
      final problem = l.problem.value;
      expect(problem, isA<RecordRefused>());
      expect(
        (problem! as RecordRefused).issues,
        contains(isA<RefundBeforeSpending>()),
      );
      expect(trashed(l), ['ref']);
      expect(live(l), ['buy']);
    }

    test('the trash keeps the purchase day the refund was deleted on', () {
      final l = fresh();
      l.entryCommands.removeAll(['ref']);
      final t = l.trash.all.single;
      expect(t.spentOn, DateTime.utc(2026, 9, 20));
      expect(trashedFromJson(trashedToJson(t)).spentOn, t.spentOn);
    });

    test('control: with the refund in the book, the move is refused', () {
      final l = fresh();
      expect(
        () => l.entryCommands.replace(buy(DateTime.utc(2026, 9, 25))),
        throwsA(isA<RecordRefused>()),
      );
    });

    test('from 最近刪除: 復原 is refused and the refund stays', () {
      final l = fresh();
      l.entryCommands.removeAll(['ref']);
      l.entryCommands.replace(buy(DateTime.utc(2026, 9, 25)));
      expect(l.entryCommands.restoreTrashed(l.trash.all.single), isFalse);
      refusedBeforeSpending(l);
    });

    test('by the undo of the delete: refused the same way', () {
      final l = fresh();
      final removed = l.entryCommands.removeAll(['ref']);
      l.entryCommands.replace(buy(DateTime.utc(2026, 9, 25)));
      expect(l.entryCommands.restoreAll(removed), isFalse);
      refusedBeforeSpending(l);
    });

    test('a purchase moved but still before the refund: it comes back', () {
      final l = fresh();
      l.entryCommands.removeAll(['ref']);
      l.entryCommands.replace(buy(DateTime.utc(2026, 9, 22)));
      expect(l.entryCommands.restoreTrashed(l.trash.all.single), isTrue);
      expect(live(l), ['buy', 'ref']);
    });

    test('control: a refund kept without the day (an older trash) still '
        'comes back as it was', () {
      final was = fresh();
      was.entryCommands.removeAll(['ref']);
      final t = was.trash.all.single;
      final l = Ledger(
        today: DateTime.utc(2026, 10, 1),
        accounts: const [Account('bank', '銀行', AccountKind.bank, 1000)],
        categories: const [],
        entries: [buy(DateTime.utc(2026, 9, 25))],
        trash: [Trashed(t.entry, t.on, order: t.order)],
        holdings: const [],
        budgets: const [],
        recurring: const [],
      );
      expect(l.entryCommands.restoreTrashed(l.trash.all.single), isTrue);
    });
  });
}
